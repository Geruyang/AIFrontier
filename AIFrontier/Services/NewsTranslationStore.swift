import CryptoKit
import Foundation

struct TranslationInput: Equatable, Sendable {
    let id: String
    let text: String
}

struct TranslationOutput: Sendable {
    let id: String
    let source: String
    let text: String
}

@MainActor
final class NewsTranslationStore: ObservableObject {
    private struct Entry: Codable {
        let text: String
        let created: Date
    }
    @Published private var entries: [String: Entry]
    @Published private(set) var isTranslating = false
    @Published private(set) var failed = false
    @Published private(set) var retryCount = 0
    @Published private(set) var completedInputCount = 0
    @Published private(set) var totalInputCount = 0
    @Published private(set) var requiresExplicitRetry = false
    private let defaults: UserDefaults
    // v2 refreshes old cached translations after switching to Apple's high-fidelity preference.
    private let storageKey = "news.translations.en.zh-Hans.v2"
    private var activeRunID: UUID?
    private var retainedKeys: Set<String> = []
    private var activeInputKeys: Set<String> = []

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        let decoded = defaults.data(forKey: storageKey).flatMap { try? JSONDecoder().decode([String: Entry].self, from: $0) } ?? [:]
        // Reference-aware pruning happens after the coordinator supplies saved articles.
        entries = decoded
    }

    nonisolated static func key(for text: String) -> String {
        SHA256.hash(data: Data(("en→zh-Hans:v2:" + text).utf8)).map { String(format: "%02x", $0) }.joined()
    }

    func translated(_ text: String, language: AppLanguage) -> String {
        language == .simplifiedChinese ? (entries[Self.key(for: text)]?.text ?? text) : text
    }

    func hasTranslation(for article: NewsArticle) -> Bool {
        entries[Self.key(for: article.title)] != nil && (article.summary.isEmpty || entries[Self.key(for: article.summary)] != nil)
    }

    func hasAnyTranslation(for article: NewsArticle) -> Bool {
        entries[Self.key(for: article.title)] != nil || entries[Self.key(for: article.summary)] != nil
    }

    func retainTranslations(for articles: [NewsArticle]) {
        retainedKeys = Set(articles.flatMap { [$0.title, $0.summary] }.map(Self.key(for:)))
        pruneAndSave()
    }

    func pending(for articles: [NewsArticle]) -> [TranslationInput] {
        var seen = Set<String>()
        let english = articles.filter { $0.languageCode.lowercased().hasPrefix("en") }
        // Make headlines readable first when a large feed arrives.
        return (english.map(\.title) + english.map(\.summary)).compactMap { text in
            guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }
            let id = Self.key(for: text)
            guard entries[id] == nil, seen.insert(id).inserted else { return nil }
            return .init(id: id, text: text)
        }
    }

    // Responses can arrive out of order. Validate both the client identifier and original text.
    func accept(_ outputs: [TranslationOutput], for inputs: [TranslationInput]) -> Int {
        let expected = Dictionary(inputs.map { ($0.id, $0.text) }, uniquingKeysWith: { first, _ in first })
        var accepted = Set<String>()
        for output in outputs {
            guard expected[output.id] == output.source, Self.key(for: output.source) == output.id,
                  !output.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
                  output.text.trimmingCharacters(in: .whitespacesAndNewlines) != output.source.trimmingCharacters(in: .whitespacesAndNewlines) else { continue }
            entries[output.id] = Entry(text: output.text, created: .now)
            accepted.insert(output.id)
        }
        pruneAndSave()
        return accepted.count
    }

    private func pruneAndSave() {
        let protected = retainedKeys.union(activeInputKeys)
        entries = entries.filter { protected.contains($0.key) || Date.now.timeIntervalSince($0.value.created) < 32 * 86400 }
        if entries.count > 800 {
            let recent = Set(entries.sorted { $0.value.created > $1.value.created }.prefix(800).map(\.key))
            let keep = recent.union(protected)
            entries = entries.filter { keep.contains($0.key) }
        }
        if let encoded = try? JSONEncoder().encode(entries) { defaults.set(encoded, forKey: storageKey) }
    }

    func retry() { failed = false; requiresExplicitRetry = false; retryCount += 1 }
    func markUnavailable() { failed = true; requiresExplicitRetry = true }

    func run(inputs: [TranslationInput], translate: @MainActor ([TranslationInput]) async throws -> [TranslationOutput]) async {
        guard !inputs.isEmpty else { return }
        let runID = UUID()
        activeRunID = runID
        activeInputKeys = Set(inputs.map(\.id))
        isTranslating = true
        failed = false
        requiresExplicitRetry = false
        completedInputCount = 0
        totalInputCount = inputs.count
        defer { if activeRunID == runID { isTranslating = false; activeRunID = nil; activeInputKeys = [] } }
        for start in stride(from: 0, to: inputs.count, by: 40) {
            guard !Task.isCancelled, activeRunID == runID else { return }
            let batch = Array(inputs[start..<min(start + 40, inputs.count)])
            do {
                let result = try await translate(batch)
                guard !Task.isCancelled, activeRunID == runID else { return }
                let accepted = accept(result, for: batch)
                completedInputCount += accepted
                if accepted != batch.count { failed = true }
            } catch is CancellationError {
                // A declined language preparation must not trigger repeated prompts.
                if !Task.isCancelled, activeRunID == runID { markUnavailable() }
                return
            } catch {
                guard !Task.isCancelled, activeRunID == runID else { return }
                // Keep successful batches and allow unrelated later articles to finish.
                failed = true
            }
        }
    }
}
