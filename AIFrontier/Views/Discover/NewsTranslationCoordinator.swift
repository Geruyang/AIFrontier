import SwiftUI
@preconcurrency import Translation

struct NewsTranslationCoordinator: View {
    @Environment(\.scenePhase) private var scenePhase
    @EnvironmentObject private var settings: AppSettings
    @EnvironmentObject private var translations: NewsTranslationStore
    let articles: [NewsArticle]
    @State private var configuration: TranslationSession.Configuration?

    private var workID: String {
        settings.language.rawValue + ":\(scenePhase == .background ? "background" : "foreground"):\(translations.retryCount):" + articles.filter { $0.languageCode.lowercased().hasPrefix("en") }.map {
            NewsTranslationStore.key(for: $0.title + "\n" + $0.summary)
        }.sorted().joined(separator: ":")
    }

    var body: some View {
        Color.clear.frame(width: 0, height: 0)
            .task(id: workID) {
                translations.retainTranslations(for: articles)
                guard scenePhase != .background, settings.language == .simplifiedChinese, !translations.requiresExplicitRetry, !translations.pending(for: articles).isEmpty else {
                    configuration = nil
                    return
                }
                // The system translation engine is unavailable in iOS simulators.
                #if targetEnvironment(simulator)
                translations.markUnavailable()
                #else
                if configuration == nil {
                    configuration = Self.makeConfiguration()
                } else { configuration?.invalidate() }
                #endif
            }
            .translationTask(configuration) { session in
                guard !translations.pending(for: articles).isEmpty else { return }
                do { try await session.prepareTranslation() }
                catch {
                    if !Task.isCancelled { translations.markUnavailable() }
                    return
                }
                guard !Task.isCancelled else { return }
                await translations.run(inputs: translations.pending(for: articles)) { batch in
                    let responses = try await Self.translate(batch, using: session)
                    return responses.compactMap { response in
                        guard let id = response.clientIdentifier else { return nil }
                        return TranslationOutput(id: id, source: response.sourceText, text: response.targetText)
                    }
                }
            }
    }

    static func makeConfiguration() -> TranslationSession.Configuration {
        let source = Locale.Language(identifier: "en")
        let target = Locale.Language(identifier: "zh-Hans")
        if #available(iOS 26.4, *) {
            // Apple chooses the traditional engine when high-fidelity models are unavailable.
            return .init(source: source, target: target, preferredStrategy: .highFidelity)
        }
        return .init(source: source, target: target)
    }

    nonisolated private static func translate(_ batch: [TranslationInput], using session: TranslationSession) async throws -> [TranslationSession.Response] {
        let requests = batch.map { TranslationSession.Request(sourceText: $0.text, clientIdentifier: $0.id) }
        return try await session.translations(from: requests)
    }
}

struct NewsTranslationStatus: View {
    @EnvironmentObject private var translations: NewsTranslationStore
    let articles: [NewsArticle]

    var body: some View {
        if !translations.pending(for: articles).isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                if translations.isTranslating {
                    ProgressView(value: Double(translations.completedInputCount), total: Double(max(1, translations.totalInputCount)))
                    Text("正在翻译 · 已完成 \(translations.completedInputCount)/\(translations.totalInputCount) 段文字")
                        .font(.footnote).foregroundStyle(.secondary)
                } else if translations.failed {
                    Text("部分内容尚未翻译，已有译文已保留。可先阅读英文原文。")
                        .font(.footnote).foregroundStyle(.secondary)
                    Button("重试未完成的翻译") { translations.retry() }
                        .font(.footnote).frame(minHeight: 44)
                        .accessibilityIdentifier("translation.retry")
                } else {
                    Label("正在准备翻译…", systemImage: "character.bubble")
                        .font(.footnote).foregroundStyle(.secondary)
                }
            }
        }
    }
}
