import Foundation
import NaturalLanguage

protocol FeedFetching: Sendable {
    func data(from url: URL) async throws -> Data
}

struct URLSessionFeedFetcher: FeedFetching {
    func data(from url: URL) async throws -> Data {
        var request = URLRequest(url: url)
        request.timeoutInterval = 15
        request.cachePolicy = .reloadIgnoringLocalCacheData
        request.setValue("AIFrontier/1.5 iOS", forHTTPHeaderField: "User-Agent")
        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode),
              data.count <= 5_000_000 else { throw URLError(.badServerResponse) }
        return data
    }
}

enum FeedError: LocalizedError {
    case noSourcesAvailable, invalidFeed
    var errorDescription: String? {
        switch self {
        case .noSourcesAvailable: "No public source was available."
        case .invalidFeed: "The source returned an unsupported feed."
        }
    }
}

/// Local, transparent significance signals; these are not editorial verification.
enum NewsSelection {
    static func monthStart(relativeTo now: Date) -> Date {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        return calendar.date(byAdding: .month, value: -1, to: now)!
    }

    static func importance(of article: NewsArticle) -> Int {
        let title = article.title.lowercased()
        let context = (title + " " + article.summary + " " + article.categories.joined(separator: " ")).lowercased()
        let ai = #"((?<![a-z])ai(?![a-z])|artificial intelligence|generative|language model|(?<![a-z])llm(?![a-z])|(?<![a-z])gpt[- ]|chatgpt|gemini|deepmind|neural|robotics|\bgpu\b|blackwell|rubin|machine learning|claude|anthropic|llama|mistral|qwen|deepseek|copilot|人工智能|大模型|语言模型|生成式|机器学习|深度学习|神经网络|智能体|具身|机器人|通义|千问|文心|混元|智谱|昇腾)"#
        guard context.range(of: ai, options: .regularExpression) != nil else { return 0 }
        let exclude = #"(how to|how-to|tutorial|beginner|podcast|webinar|event recap|meet the team|course|tips for|教程|入门指南|如何训练|课程|活动回顾)"#
        guard title.range(of: exclude, options: .regularExpression) == nil else { return 0 }
        var score = 0
        for (pattern, weight) in [
            (#"(introduc|launch|releas|unveil|announc|now available|open.source|发布|推出|上线|开源|宣布|亮相)"#, 3),
            (#"(breakthrough|benchmark|research|reasoning|frontier|new model|new chip|new gpu|突破|研究|推理|登顶|刷新|首个|首次|新模型|新芯片)"#, 2),
            (#"(safety|security|regulat|governance|privacy|policy|partnership|acqui|funding|invest|安全|监管|治理|隐私|政策|合作|收购|融资|投资)"#, 2),
            (#"(model|agent|robot|chip|infrastructure|supercomput|multimodal|video generation|模型|智能体|机器人|芯片|算力|多模态|视频生成)"#, 1)
        ] where title.range(of: pattern, options: .regularExpression) != nil {
            score += weight
        }
        if score < 2, context.range(of: #"(launch|release|announc|introduc|new model|safety|partnership|发布|推出|开源|突破|研究|安全|合作)"#, options: .regularExpression) != nil {
            score = 2
        }
        return score
    }

    static func canonicalURL(_ url: URL) -> URL {
        guard var components = URLComponents(url: url, resolvingAgainstBaseURL: false) else { return url }
        components.fragment = nil
        components.queryItems = components.queryItems?.filter {
            let name = $0.name.lowercased()
            return !name.hasPrefix("utm_") && !["fbclid", "gclid"].contains(name)
        }
        if components.queryItems?.isEmpty == true { components.queryItems = nil }
        components.host = components.host?.lowercased()
        if components.path.count > 1, components.path.hasSuffix("/") { components.path.removeLast() }
        return components.url ?? url
    }

    /// Conservative headline-based coverage; incidental mentions in global summaries do not satisfy the quota.
    static func isChinaAI(_ article: NewsArticle) -> Bool {
        // The lead names the subject; a subtitle comparing a foreign release with Qwen is not a China release.
        let context = String(article.title.split(maxSplits: 1, whereSeparator: { $0 == ":" || $0 == "：" }).first ?? Substring(article.title)).lowercased()
        let subjects = #"(\bchina\b|\bchinese\b|deepseek|qwen|alibaba|baidu|tencent|bytedance|huawei|moonshot|minimax|zhipu|tsinghua|peking university|中国|国产|国内|本土|阿里|通义|千问|百度|文心|腾讯|混元|字节|豆包|华为|昇腾|智谱|月之暗面|阶跃星辰|商汤|科大讯飞|快手|可灵|小米|清华|北京大学|北大|中科院|中国科学院|上海交大|复旦|浙江大学|浙大)"#
        return context.range(of: subjects, options: .regularExpression) != nil
    }

    static func select(_ input: [NewsArticle], now: Date, balancingChinaCoverage: Bool = true) -> [NewsArticle] {
        let cutoff = monthStart(relativeTo: now)
        var unique: [String: NewsArticle] = [:]
        // Deterministic order also makes duplicate handling independent of network completion order.
        for article in input.sorted(by: {
            $0.publishedAt == $1.publishedAt ? $0.sourceName < $1.sourceName : $0.publishedAt > $1.publishedAt
        }) {
            guard !article.isReviewed, article.publishedAt >= cutoff, article.publishedAt <= now,
                  ["https", "http"].contains(article.url.scheme?.lowercased() ?? ""),
                  article.url.host != nil, importance(of: article) >= 2 else { continue }
            let url = canonicalURL(article.url)
            let id = url.absoluteString
            if unique[id] == nil {
                unique[id] = .init(id: id, title: article.title, summary: article.summary, url: url,
                                  sourceName: article.sourceName, publishedAt: article.publishedAt,
                                  languageCode: article.languageCode, categories: article.categories, isReviewed: false)
            }
        }
        let latest = unique.values.sorted {
            $0.publishedAt == $1.publishedAt ? $0.id < $1.id : $0.publishedAt > $1.publishedAt
        }
        guard balancingChinaCoverage else { return Array(latest.prefix(200)) }
        let china = latest.filter(isChinaAI)
        // When China sources are unavailable, show real available news; the UI explains the shortfall.
        guard !china.isEmpty else { return Array(latest.prefix(200)) }
        let count = min(200, latest.count, china.count * 3)
        let reserved = Array(china.prefix((count + 2) / 3))
        let reservedIDs = Set(reserved.map(\.id))
        let remaining = latest.filter { !reservedIDs.contains($0.id) }.prefix(count - reserved.count)
        // Quotas choose membership only. "Latest" always preserves chronological order.
        return (reserved + remaining).sorted {
            $0.publishedAt == $1.publishedAt ? $0.id < $1.id : $0.publishedAt > $1.publishedAt
        }
    }
}

/// A foreground cadence and an earliest background request, never a guaranteed iOS wake-up time.
enum NewsRefreshPolicy {
    static let interval: TimeInterval = 5 * 60

    static func delay(lastAttempt: Date?, now: Date) -> TimeInterval {
        guard let lastAttempt else { return 0 }
        let elapsed = now.timeIntervalSince(lastAttempt)
        // Device clock changes must not suspend refreshing for hours.
        guard elapsed >= 0 else { return 0 }
        return max(0, interval - elapsed)
    }

    static func needsBackgroundRequest(hasPending: Bool, earliestDate: Date?, now: Date) -> Bool {
        guard hasPending else { return true }
        // nil means the existing request can run immediately.
        guard let earliestDate else { return false }
        return earliestDate > now.addingTimeInterval(interval)
    }
}

@MainActor
final class NewsService: ObservableObject {
    enum State: Equatable { case idle, loading, loaded, failed(String) }
    @Published private(set) var articles: [NewsArticle] = []
    @Published private(set) var state: State = .idle
    @Published private(set) var sourceFailures: [String] = []
    @Published private(set) var lastRefresh: Date?
    private let fetcher: any FeedFetching
    private let sources: [NewsSource]
    private let store: LocalStore
    private let clock: @Sendable () -> Date
    private var lastAttempt: Date?
    private var refreshWaiters: [UUID: CheckedContinuation<Void, Never>] = [:]

    init(fetcher: any FeedFetching = URLSessionFeedFetcher(), sources: [NewsSource] = NewsSource.defaults,
         store: LocalStore, clock: @escaping @Sendable () -> Date = { .now }) {
        self.fetcher = fetcher
        self.sources = sources
        self.store = store
        self.clock = clock
        let names = Set(sources.map(\.name))
        articles = NewsSelection.select(store.data.cachedArticles.filter { names.contains($0.sourceName) }, now: clock())
        lastRefresh = store.data.lastNewsRefresh
    }

    func refreshIfNeeded() async {
        // A previous scene may still be unwinding its cancelled request. Its attempt
        // timestamp is provisional until cleanup completes, so never sleep against it.
        while state == .loading, !Task.isCancelled { await waitForCurrentRefresh() }
        guard !Task.isCancelled else { return }
        guard NewsRefreshPolicy.delay(lastAttempt: lastAttempt ?? lastRefresh, now: clock()) == 0 else { return }
        await refresh()
    }

    /// SwiftUI cancels this structured task when the scene leaves the foreground.
    func refreshWhileActive() async {
        while !Task.isCancelled {
            await refreshIfNeeded()
            let delay = max(1, NewsRefreshPolicy.delay(lastAttempt: lastAttempt ?? lastRefresh, now: clock()))
            do { try await Task.sleep(for: .seconds(delay)) }
            catch { return }
        }
    }

    private func waitForCurrentRefresh() async {
        let id = UUID()
        await withTaskCancellationHandler {
            await withCheckedContinuation { continuation in
                guard state == .loading, !Task.isCancelled else {
                    continuation.resume()
                    return
                }
                refreshWaiters[id] = continuation
            }
        } onCancel: {
            Task { @MainActor [weak self] in
                self?.refreshWaiters.removeValue(forKey: id)?.resume()
            }
        }
    }

    func refresh() async {
        guard !Task.isCancelled, state != .loading else { return }
        defer {
            let waiting = refreshWaiters.values
            refreshWaiters.removeAll()
            for continuation in waiting { continuation.resume() }
        }
        let previousState = state
        let previousFailures = sourceFailures
        let previousAttempt = lastAttempt
        lastAttempt = clock()
        // Expire cache even if this attempt subsequently fails.
        articles = NewsSelection.select(articles, now: clock())
        state = .loading
        sourceFailures = []
        var fetched: [NewsArticle] = []
        var successfulSources = 0
        let clock = self.clock
        await withTaskGroup(of: (String, Result<[NewsArticle], Error>).self) { group in
            // A rolling pool bounds sockets and parser work for the expanded catalog.
            let initialCount = min(6, sources.count)
            var nextIndex = initialCount
            for source in sources.prefix(initialCount) {
                group.addTask { [fetcher] in await Self.fetch(source, using: fetcher, clock: clock) }
            }
            for await (name, result) in group {
                switch result {
                case .success(let items): successfulSources += 1; fetched.append(contentsOf: items)
                case .failure: sourceFailures.append(name)
                }
                if !Task.isCancelled, nextIndex < sources.count {
                    let source = sources[nextIndex]
                    nextIndex += 1
                    group.addTask { [fetcher] in await Self.fetch(source, using: fetcher, clock: clock) }
                }
            }
        }
        guard !Task.isCancelled else {
            state = previousState
            sourceFailures = previousFailures
            lastAttempt = previousAttempt
            return
        }
        sourceFailures.sort()
        let now = clock()
        if successfulSources == 0 {
            articles = NewsSelection.select(articles, now: now)
            state = .failed(FeedError.noSourcesAvailable.localizedDescription)
        } else {
            // Feeds may only retain a few days: retain still-current announcements already seen.
            articles = NewsSelection.select(fetched + articles, now: now)
            store.updateArticles(articles, refreshedAt: now)
            lastRefresh = now
            state = .loaded
        }
    }

    nonisolated private static func fetch(_ source: NewsSource, using fetcher: any FeedFetching,
                                          clock: @Sendable () -> Date) async -> (String, Result<[NewsArticle], Error>) {
        do {
            try Task.checkCancellation()
            let data = try await fetcher.data(from: source.feedURL)
            try Task.checkCancellation()
            let parsed = try FeedParser.parse(data: data, source: source)
            // Discard old/non-AI entries off the main actor before merging the catalog.
            // Apply the coverage quota after merging every source, not within individual feeds.
            return (source.name, .success(NewsSelection.select(parsed, now: clock(), balancingChinaCoverage: false)))
        } catch { return (source.name, .failure(error)) }
    }

}

enum FeedParser {
    static func parse(data: Data, source: NewsSource) throws -> [NewsArticle] {
        guard data.count <= 5_000_000 else { throw FeedError.invalidFeed }
        let delegate = FeedXMLDelegate(source: source)
        let parser = XMLParser(data: data)
        parser.shouldResolveExternalEntities = false
        parser.delegate = delegate
        guard parser.parse(), delegate.recognizedRoot else { throw FeedError.invalidFeed }
        return delegate.articles
    }
}

private final class FeedXMLDelegate: NSObject, XMLParserDelegate {
    private let source: NewsSource
    private var item: [String: String] = [:]
    private var categories: [String] = []
    private var buffers: [String] = []
    private var insideItem = false
    private var itemDepth = 0
    private var atomLink: String?
    fileprivate var recognizedRoot = false
    fileprivate var articles: [NewsArticle] = []

    init(source: NewsSource) { self.source = source }

    func parser(_ parser: XMLParser, didStartElement elementName: String, namespaceURI: String?,
                qualifiedName qName: String?, attributes attributeDict: [String: String] = [:]) {
        let element = elementName.lowercased()
        if buffers.isEmpty { recognizedRoot = ["rss", "feed", "rdf:rdf"].contains(element) }
        buffers.append("")
        if !insideItem, element == "item" || element == "entry" {
            insideItem = true
            itemDepth = buffers.count
            item = [:]; categories = []; atomLink = nil
        }
        guard insideItem, buffers.count == itemDepth + 1 else { return }
        if element == "link", let href = attributeDict["href"],
           attributeDict["rel"] == nil || attributeDict["rel"] == "alternate" {
            atomLink = href
        }
        if element == "category", let term = attributeDict["term"] { categories.append(term) }
    }

    func parser(_ parser: XMLParser, foundCharacters string: String) {
        if !buffers.isEmpty { buffers[buffers.count - 1] += string }
    }
    func parser(_ parser: XMLParser, foundCDATA data: Data) {
        if let string = String(data: data, encoding: .utf8) { self.parser(parser, foundCharacters: string) }
    }
    func parser(_ parser: XMLParser, didEndElement elementName: String, namespaceURI: String?, qualifiedName qName: String?) {
        let text = buffers.popLast() ?? ""
        if !buffers.isEmpty { buffers[buffers.count - 1] += text + " " }
        guard insideItem else { return }
        let element = elementName.lowercased()
        if buffers.count == itemDepth - 1, element == "item" || element == "entry" {
            finishItem(); insideItem = false
            return
        }
        guard buffers.count == itemDepth else { return }
        let value = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if element == "category", !value.isEmpty { categories.append(value) }
        if ["title", "description", "summary", "content", "content:encoded", "link", "guid", "id", "pubdate", "published", "updated", "dc:date"].contains(element), !value.isEmpty {
            item[element] = value
        }
    }

    private func finishItem() {
        let title = clean(item["title"] ?? "")
        let summary = excerpt(clean(item["summary"] ?? item["description"] ?? item["content"] ?? item["content:encoded"] ?? ""))
        let link = atomLink ?? item["link"] ?? item["guid"] ?? item["id"] ?? ""
        guard !title.isEmpty, let url = URL(string: link.trimmingCharacters(in: .whitespacesAndNewlines)),
              ["http", "https"].contains(url.scheme?.lowercased() ?? ""), url.host != nil,
              let date = ["published", "pubdate", "dc:date", "updated"].lazy.compactMap({ self.item[$0].flatMap(Self.parseDate) }).first else { return }
        articles.append(.init(id: item["guid"] ?? item["id"] ?? url.absoluteString, title: title,
                             summary: summary, url: url, sourceName: source.name, publishedAt: date,
                             languageCode: Self.languageCode(for: title + " " + summary),
                             categories: categories, isReviewed: false))
    }

    private static func languageCode(for text: String) -> String {
        let recognizer = NLLanguageRecognizer()
        recognizer.processString(text)
        if [.simplifiedChinese, .traditionalChinese].contains(recognizer.dominantLanguage) { return "zh-Hans" }
        // Short mixed headlines can be misidentified (e.g. "DeepSeek新版本上线").
        // A quoted Chinese term in otherwise English prose must still be translated.
        let han = text.unicodeScalars.filter { (0x3400...0x4DBF).contains($0.value) || (0x4E00...0x9FFF).contains($0.value) }.count
        let latin = text.unicodeScalars.filter { (65...90).contains($0.value) || (97...122).contains($0.value) }.count
        return han > 0 && han * 4 >= latin ? "zh-Hans" : "en"
    }

    private func excerpt(_ text: String) -> String {
        guard text.count > 600 else { return text }
        let prefix = String(text.prefix(600))
        // Complete sentences give the translation engine better context than arbitrary character cuts.
        if let boundary = prefix.range(of: #"[.!?。！？](?=\s|$)"#, options: [.regularExpression, .backwards]) {
            return String(prefix[..<boundary.upperBound])
        }
        let shortened = String(prefix.prefix(599))
        let boundary = shortened.lastIndex(of: " ") ?? shortened.endIndex
        return String(shortened[..<boundary]) + "…"
    }

    private func clean(_ value: String) -> String {
        // Only recognized HTML tags are markup. XMLParser has already decoded
        // entities, so a broad <...> regex would erase mathematical comparisons.
        let tags = #"(?i)</?(?:a|abbr|address|article|aside|b|bdi|bdo|blockquote|br|caption|center|cite|code|col|colgroup|dd|del|details|dfn|div|dl|dt|em|figcaption|figure|font|footer|h[1-6]|header|hr|i|img|ins|kbd|li|main|mark|nav|ol|p|pre|q|rp|rt|ruby|s|samp|section|small|span|strike|strong|sub|summary|sup|table|tbody|td|th|thead|time|tr|tt|u|ul|var|wbr)(?=[\s/>])(?:[^<>\"']|\"[^\"]*\"|'[^']*')*>"#
        let withoutComments = value.replacingOccurrences(of: #"(?s)<!--.*?-->"#, with: " ", options: .regularExpression)
        let stripped = withoutComments.replacingOccurrences(of: tags, with: " ", options: .regularExpression)
        var decoded = stripped.replacingOccurrences(of: "&amp;", with: "&")
            .replacingOccurrences(of: "&quot;", with: "\"").replacingOccurrences(of: "&#39;", with: "'")
            .replacingOccurrences(of: "&nbsp;", with: " ")
            .replacingOccurrences(of: "&lt;", with: "<").replacingOccurrences(of: "&gt;", with: ">")
        for (entity, character) in ["&ldquo;": "“", "&rdquo;": "”", "&lsquo;": "‘", "&rsquo;": "’",
                                    "&mdash;": "—", "&ndash;": "–", "&hellip;": "…", "&apos;": "'",
                                    "&copy;": "©", "&reg;": "®", "&trade;": "™", "&bull;": "•"] {
            decoded = decoded.replacingOccurrences(of: entity, with: character)
        }
        // RSS CDATA may still contain decimal/hex HTML entities after XMLParser runs.
        let numeric = try! NSRegularExpression(pattern: #"&#(?:[xX]([0-9a-fA-F]+)|([0-9]+));"#)
        let matches = numeric.matches(in: decoded, range: NSRange(decoded.startIndex..., in: decoded))
        for match in matches.reversed() {
            let hexadecimal = match.range(at: 1).location != NSNotFound
            guard let digits = Range(match.range(at: hexadecimal ? 1 : 2), in: decoded),
                  let value = UInt32(decoded[digits], radix: hexadecimal ? 16 : 10),
                  let scalar = UnicodeScalar(value), let range = Range(match.range, in: decoded) else { continue }
            decoded.replaceSubrange(range, with: String(scalar))
        }
        return decoded.replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func parseDate(_ value: String) -> Date? {
        let iso = ISO8601DateFormatter()
        if let date = iso.date(from: value) { return date }
        iso.formatOptions.insert(.withFractionalSeconds)
        if let date = iso.date(from: value) { return date }
        for format in ["EEE, dd MMM yyyy HH:mm:ss Z", "EEE, d MMM yyyy HH:mm:ss Z", "EEE, dd MMM yyyy HH:mm:ss zzz", "yyyy-MM-dd'T'HH:mm:ssZ", "yyyy-MM-dd HH:mm:ss Z"] {
            let formatter = DateFormatter()
            formatter.locale = Locale(identifier: "en_US_POSIX")
            formatter.isLenient = false
            formatter.dateFormat = format
            if let date = formatter.date(from: value) { return date }
        }
        return nil
    }
}
