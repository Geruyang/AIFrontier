import XCTest
import UIKit

@MainActor
final class AIFrontierUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    func testNewsOpensWithLatestFirstAndImportantRemainsAvailable() {
        let app = launchApp()
        tapTab("tab.discover", label: "Discover", in: app)
        let segments = app.segmentedControls.firstMatch.buttons
        XCTAssertTrue(segments.element(boundBy: 0).waitForExistence(timeout: 5))
        XCTAssertEqual(segments.element(boundBy: 0).label, "Latest")
        XCTAssertTrue(segments["Latest"].isSelected)
        XCTAssertTrue(app.staticTexts["Latest AI news · past month"].exists)
        segments["Important"].tap()
        XCTAssertTrue(segments["Important"].isSelected)
        XCTAssertTrue(app.staticTexts["Important AI news · past month"].exists)
    }

    func testCompletesFirstLessonQuiz() {
        let app = launchApp()
        XCTAssertTrue(app.navigationBars["Learn"].waitForExistence(timeout: 5))
        reveal(app.buttons["lesson.course-explorer-what-ai"], in: app)
        app.buttons["lesson.course-explorer-what-ai"].tap()
        let startQuiz = app.buttons["lesson.startQuiz"]
        for _ in 0..<5 where !startQuiz.exists { app.swipeUp() }
        XCTAssertTrue(startQuiz.waitForExistence(timeout: 3))
        startQuiz.tap()
        for question in 0..<6 {
            let choice = app.buttons["quiz.choice.\(question % 3)"]
            XCTAssertTrue(choice.waitForExistence(timeout: 3))
            XCTAssertTrue(app.staticTexts["Example for this question"].exists)
            reveal(choice, in: app)
            choice.tap()
            app.buttons["quiz.next"].tap()
            XCTAssertTrue(app.staticTexts["Correct"].waitForExistence(timeout: 3))
            app.buttons["quiz.next"].tap()
        }
        XCTAssertTrue(app.staticTexts["You scored 6 of 6"].waitForExistence(timeout: 3))
        app.buttons["quiz.done"].tap()
    }

    func testLessonAndQuizAdaptToWideDisplays() throws {
        let device = XCUIDevice.shared
        device.orientation = .portrait
        defer { device.orientation = .portrait }
        let app = launchApp()
        try XCTSkipUnless(app.frame.width >= 750, "Run this check on a wide iPad simulator.")

        let lesson = app.buttons["lesson.course-explorer-what-ai"]
        reveal(lesson, in: app)
        lesson.tap()
        XCTAssertTrue(app.buttons["lesson.startQuiz"].waitForExistence(timeout: 5))
        device.orientation = .landscapeLeft
        let landscape = XCTNSPredicateExpectation(
            predicate: NSPredicate { _, _ in app.frame.width > app.frame.height },
            object: nil
        )
        wait(for: [landscape], timeout: 10)

        let inlineQuiz = app.buttons.matching(
            NSPredicate(format: "label == %@ AND identifier != %@", "Start knowledge check", "lesson.startQuiz")
        ).firstMatch
        reveal(inlineQuiz, in: app)
        XCTAssertLessThanOrEqual(inlineQuiz.frame.width, 720)
        inlineQuiz.tap()

        let choice = app.buttons["quiz.choice.0"]
        reveal(choice, in: app)
        XCTAssertLessThanOrEqual(choice.frame.width, 720)
        choice.tap()
        XCTAssertTrue(app.buttons["quiz.next"].isEnabled)

        device.orientation = .portrait
        XCTAssertTrue(app.buttons["quiz.next"].isEnabled)
        app.buttons["quiz.next"].tap()
        XCTAssertTrue(app.staticTexts["Correct"].waitForExistence(timeout: 3))
    }

    func testLearningLevelsExplainContentAndPurpose() {
        let app = launchApp()
        let levels = [
            ("Beginner", "What AI is, everyday recognition and recommendation, and safe use through simple examples.", "Recognize where AI helps, explain it in your own words, and know when to ask a person."),
            ("Fundamentals", "How data trains models, how results are evaluated, and how prompts and generative AI work.", "Understand why AI succeeds or makes mistakes, and choose and use tools more effectively."),
            ("Advanced", "Task design, model selection, evaluation, retrieval, deployment, and responsible application.", "Apply AI to practical problems, compare solutions, and identify improvements and risks.")
        ]
        app.buttons["What you'll learn"].firstMatch.tap()
        for (label, core, purpose) in levels {
            app.buttons[label].tap()
            XCTAssertTrue(app.staticTexts[core].waitForExistence(timeout: 5))
            XCTAssertTrue(app.staticTexts[purpose].exists)
        }
        XCTAssertFalse(app.buttons["Elementary"].exists)
        XCTAssertFalse(app.buttons["Secondary"].exists)
        XCTAssertFalse(app.buttons["University"].exists)
        attachScreenshot(app, name: "Advanced level content and purpose")
    }

    func testChinesePagesShowContentWithoutOperationalClutter() {
        let app = launchApp(arguments: ["-ui-testing", "-chinese-news-ui-testing"])
        XCTAssertTrue(app.staticTexts["探索 AI，拓展你的可能。"].waitForExistence(timeout: 5))
        attachScreenshot(app, name: "Chinese learning home")
        app.buttons["学习目标"].firstMatch.tap()
        app.buttons["进阶"].tap()
        XCTAssertTrue(app.staticTexts["学习任务设计、模型选型、效果评估、检索增强、部署与负责任应用。"].exists)
        tapTab("tab.discover", label: "资讯", in: app)
        XCTAssertTrue(app.staticTexts["下一步，正在发生。"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "语言包")).firstMatch.exists)
        XCTAssertFalse(app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "上次成功检查")).firstMatch.exists)
        attachScreenshot(app, name: "Chinese editorial news")
        tapTab("tab.trends", label: "趋势", in: app)
        XCTAssertTrue(app.staticTexts["从动态中，发现方向。"].waitForExistence(timeout: 5))
        attachScreenshot(app, name: "Chinese trends")
        tapTab("tab.library", label: "资料库", in: app)
        XCTAssertTrue(app.staticTexts["让每次收获，都有迹可循。"].waitForExistence(timeout: 5))
        attachScreenshot(app, name: "Chinese library")
        app.buttons["library.settings"].tap()
        app.staticTexts["隐私摘要"].tap()
        XCTAssertTrue(app.staticTexts["保存在本机"].waitForExistence(timeout: 5))
    }

    func testNewsSourcesAreAvailableOnDemand() {
        let app = launchApp()
        tapTab("tab.discover", label: "Discover", in: app)
        XCTAssertFalse(app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "Last successful check")).firstMatch.exists)
        app.buttons["discover.sources"].tap()
        XCTAssertTrue(app.navigationBars["News sources"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["OpenAI News"].exists)
        let source = app.staticTexts["Hugging Face"]
        reveal(source, in: app)
        XCTAssertTrue(source.exists)
        app.buttons["Done"].tap()
        XCTAssertTrue(app.staticTexts["New AI model release"].waitForExistence(timeout: 5))
    }

    func testFindsSourcesByNameAndShowsTheirType() {
        let app = launchApp()
        tapTab("tab.discover", label: "Discover", in: app)
        app.buttons["discover.sources"].tap()
        let search = app.searchFields["Find a source"]
        XCTAssertTrue(search.waitForExistence(timeout: 5))
        search.tap()
        search.typeText("Hugging Face")
        XCTAssertTrue(app.staticTexts["Hugging Face"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "Research & community")).firstMatch.exists)
        XCTAssertFalse(app.staticTexts["Google AI"].exists)
        attachScreenshot(app, name: "Search expanded news sources")
    }

    func testLargeTextNewsKeepsReadingActionsReachable() {
        let normal = launchApp(arguments: ["-ui-testing", "-chinese-news-ui-testing"])
        let normalTitle = normal.staticTexts["探索 AI，拓展你的可能。"]
        XCTAssertTrue(normalTitle.waitForExistence(timeout: 5))
        let normalHeight = normalTitle.frame.height
        let app = launchApp(arguments: ["-ui-testing", "-chinese-news-ui-testing", "-UIPreferredContentSizeCategoryName", UIContentSizeCategory.accessibilityExtraExtraExtraLarge.rawValue])
        let largeTitle = app.staticTexts["探索 AI，拓展你的可能。"]
        XCTAssertTrue(largeTitle.waitForExistence(timeout: 5))
        XCTAssertGreaterThan(largeTitle.frame.height, normalHeight, "Accessibility font must actually be larger than the default")
        attachScreenshot(app, name: "Learning at accessibility text size")
        tapTab("tab.discover", label: "资讯", in: app)
        let title = app.staticTexts["新 AI 模型发布"]
        reveal(title, in: app)
        title.tap()
        let original = app.buttons["打开原文"]
        reveal(original, in: app)
        XCTAssertTrue(original.isHittable)
        let save = app.buttons["收藏"]
        reveal(save, in: app)
        save.tap()
        XCTAssertTrue(app.buttons["已收藏"].exists)
        attachScreenshot(app, name: "News actions at accessibility text size")
    }

    func testTrendTopicOpensRelatedArticle() {
        let app = launchApp()
        tapTab("tab.trends", label: "Trends", in: app)
        let topic = app.buttons["trend.open-source"]
        reveal(topic, in: app)
        topic.tap()
        XCTAssertTrue(app.staticTexts["New AI model release"].waitForExistence(timeout: 5))
        app.staticTexts["New AI model release"].tap()
        XCTAssertTrue(app.buttons["Open original"].waitForExistence(timeout: 5))
    }

    func testReadsCurrentNewsAndEvidenceBoundary() {
        let app = launchApp()
        tapTab("tab.discover", label: "Discover", in: app)
        XCTAssertTrue(app.navigationBars["Discover"].waitForExistence(timeout: 3))
        XCTAssertTrue(app.staticTexts["Latest AI news · past month"].exists)
        app.staticTexts["New AI model release"].tap()
        XCTAssertTrue(app.buttons["Open original"].waitForExistence(timeout: 3))
        XCTAssertTrue(app.buttons["Evidence note"].exists)
    }

    func testWrongAnswerShowsExplanationWithoutChangingScore() {
        let app = launchApp()
        reveal(app.buttons["lesson.course-explorer-what-ai"], in: app)
        app.buttons["lesson.course-explorer-what-ai"].tap()
        app.buttons["lesson.startQuiz"].tap()
        reveal(app.buttons["quiz.choice.1"], in: app)
        app.buttons["quiz.choice.1"].tap()
        app.buttons["quiz.next"].tap()
        XCTAssertTrue(app.staticTexts["Let's review"].waitForExistence(timeout: 3))
        XCTAssertTrue(app.staticTexts["Answer: Suggesting a flower name from a photo"].exists)
        XCTAssertFalse(app.buttons["quiz.choice.0"].isEnabled)
        app.buttons["quiz.next"].tap()
        XCTAssertTrue(app.staticTexts["Question 2 of 6"].waitForExistence(timeout: 3))
    }

    func testRealDeviceTranslationAndSavedCacheAfterRelaunch() throws {
        #if targetEnvironment(simulator)
        throw XCTSkip("Requires the real Apple Translation engine on a physical device")
        #else
        let monitor = addUIInterruptionMonitor(withDescription: "Translation language resource download") { dialog in
            for label in ["Download", "Download Languages", "下载", "下载语言"] {
                let button = dialog.buttons[label]
                if button.exists { button.tap(); return true }
            }
            return false
        }
        defer { removeUIInterruptionMonitor(monitor) }
        let app = launchApp(arguments: ["-ui-testing", "-chinese-news-ui-testing", "-live-translation-ui-testing"])
        tapTab("tab.discover", label: "资讯", in: app)
        let story = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "article.https://example.com/ai-release")).firstMatch
        XCTAssertTrue(story.waitForExistence(timeout: 10))
        story.tap()
        let translated = app.staticTexts["译文 · 技术细节请以原文为准。"]
        let deadline = Date().addingTimeInterval(150)
        while !translated.exists && Date() < deadline {
            for label in ["Download", "Download Languages", "下载", "下载语言"] {
                let button = app.buttons[label]
                if button.exists && button.isHittable { button.tap() }
            }
            if translated.waitForExistence(timeout: 2) { break }
        }
        XCTAssertTrue(translated.exists, "Both fields must be translated by the real engine, without preseeded translations")
        XCTAssertFalse(app.staticTexts["New AI model release"].exists)
        XCTAssertFalse(app.staticTexts["A simulated open-source announcement used only by automated interface tests."].exists)
        attachScreenshot(app, name: "Physical device real Apple Translation output")
        let original = app.buttons["查看英文标题与摘要"]
        reveal(original, in: app)
        original.tap()
        XCTAssertTrue(app.staticTexts["New AI model release"].exists)
        let save = app.buttons["收藏"]
        reveal(save, in: app)
        save.tap()
        XCTAssertTrue(app.buttons["已收藏"].exists)
        app.terminate()
        app.launchArguments.append("-preserve-ui-testing-data")
        app.launch()
        tapTab("tab.library", label: "资料库", in: app)
        XCTAssertTrue(app.staticTexts["译文"].waitForExistence(timeout: 10))
        XCTAssertFalse(app.staticTexts["New AI model release"].exists)
        attachScreenshot(app, name: "Physical device translated bookmark after relaunch")
        #endif
    }

    func testRealDeviceLiveNewsHasChinaCoverageAndLatestDefault() throws {
        #if targetEnvironment(simulator)
        throw XCTSkip("Live production news verification runs on the connected physical device")
        #else
        // Normal launch uses real sources and preserves the user's data. No test feed or translation seeds.
        let app = XCUIApplication()
        app.launchArguments = []
        app.launch()
        if app.buttons["Skip"].waitForExistence(timeout: 3) { app.buttons["Skip"].tap() }
        else if app.buttons["跳过"].exists { app.buttons["跳过"].tap() }
        let chinese = app.tabBars.buttons["资讯"].exists
        tapTab("tab.discover", label: chinese ? "资讯" : "Discover", in: app)
        let segments = app.segmentedControls.firstMatch.buttons
        XCTAssertTrue(segments.element(boundBy: 0).waitForExistence(timeout: 10))
        XCTAssertEqual(segments.element(boundBy: 0).label, chinese ? "最新" : "Latest")
        XCTAssertTrue(segments.element(boundBy: 0).isSelected)
        app.swipeDown() // Pull to refresh the real catalog instead of relying on the foreground cadence.
        app.swipeDown() // The first gesture can reveal the collapsed search field.
        app.buttons["discover.sources"].tap()
        let coverage = app.staticTexts["discover.chinaCoverage"]
        XCTAssertTrue(coverage.waitForExistence(timeout: 10))
        let deadline = Date().addingTimeInterval(90)
        var counts: [Int] = []
        repeat {
            // LabeledContent combines its label and value in the accessibility hierarchy.
            let label = coverage.label
            if let range = label.range(of: #"[0-9]+/[0-9]+"#, options: .regularExpression) {
                counts = label[range].split(separator: "/").compactMap { Int($0) }
            }
            if counts.count == 2, counts[0] > 0, counts[0] * 3 >= counts[1] { break }
            Thread.sleep(forTimeInterval: 1)
        } while Date() < deadline
        XCTAssertEqual(counts.count, 2)
        XCTAssertGreaterThan(counts.first ?? 0, 0, "Must fetch real China AI reports")
        XCTAssertGreaterThanOrEqual((counts.first ?? 0) * 3, counts.last ?? 1)
        XCTAssertTrue(app.staticTexts["量子位"].exists)
        XCTAssertTrue(app.staticTexts["雷峰网"].exists)
        attachScreenshot(app, name: "Physical device live sources and China coverage")
        app.buttons[chinese ? "完成" : "Done"].tap()
        attachScreenshot(app, name: "Physical device live latest news")
        #endif
    }

    func testPartialTranslationKeepsOriginalAndRetryReachable() {
        let app = launchApp(arguments: ["-ui-testing", "-chinese-news-ui-testing", "-partial-translation-ui-testing"])
        tapTab("tab.discover", label: "资讯", in: app)
        XCTAssertTrue(app.buttons["translation.retry"].waitForExistence(timeout: 5))
        app.staticTexts["新 AI 模型发布"].tap()
        XCTAssertTrue(app.staticTexts["部分译文 · 技术细节请以原文为准。"].waitForExistence(timeout: 5))
        let original = app.buttons["查看英文标题与摘要"]
        reveal(original, in: app)
        original.tap()
        XCTAssertTrue(app.staticTexts["New AI model release"].exists)
        let retry = app.buttons["translation.retry"]
        reveal(retry, in: app)
        retry.tap()
        XCTAssertTrue(app.staticTexts["新 AI 模型发布"].exists)
        XCTAssertTrue(app.staticTexts["New AI model release"].exists)
        attachScreenshot(app, name: "Partial translation keeps local English and retry")
    }

    func testChineseNewsDisplaysTranslationAndEnglishOriginal() {
        let app = launchApp(arguments: ["-ui-testing", "-chinese-news-ui-testing"])
        tapTab("tab.discover", label: "资讯", in: app)
        let title = app.staticTexts["新 AI 模型发布"]
        XCTAssertTrue(title.waitForExistence(timeout: 5))
        title.tap()
        let original = app.buttons["查看英文标题与摘要"]
        reveal(original, in: app)
        original.tap()
        XCTAssertTrue(app.staticTexts["New AI model release"].exists)
        attachScreenshot(app, name: "Chinese translated news and original")
        let save = app.buttons["收藏"]
        reveal(save, in: app)
        save.tap()
        app.navigationBars.buttons.element(boundBy: 0).tap()
        tapTab("tab.library", label: "资料库", in: app)
        XCTAssertTrue(app.staticTexts["新 AI 模型发布"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.staticTexts["New AI model release"].exists)
        attachScreenshot(app, name: "Chinese saved news")
    }

    func testSearchOpensNewUniversityLessonAndShowsExplicitQuizContext() {
        let app = launchApp()
        let search = app.searchFields.firstMatch
        XCTAssertTrue(search.waitForExistence(timeout: 5))
        search.tap()
        search.typeText("Guidance strength")
        let lesson = app.buttons["lesson.course-expanded-university-guidance-strength"]
        XCTAssertTrue(lesson.waitForExistence(timeout: 5))
        lesson.tap()
        XCTAssertTrue(app.buttons["lesson.startQuiz"].waitForExistence(timeout: 3))
        app.buttons["lesson.startQuiz"].tap()
        XCTAssertTrue(app.staticTexts["Example for this question"].waitForExistence(timeout: 3))
        XCTAssertTrue(app.staticTexts["An image helper increases emphasis on the user's garden-robot description."].exists)
        attachScreenshot(app, name: "New lesson explicit quiz example")
    }

    private func reveal(_ element: XCUIElement, in app: XCUIApplication) {
        for _ in 0..<8 where !element.isHittable { app.swipeUp() }
        XCTAssertTrue(element.isHittable)
    }

    func testBrowseMoreRevealsAdditionalUniversityKnowledge() {
        let app = launchApp()
        app.buttons["Advanced"].tap()
        let lesson = app.buttons["lesson.course-expanded-university-constraint-propagation"]
        XCTAssertFalse(lesson.exists)
        let more = app.buttons["learn.more.foundations"]
        reveal(more, in: app)
        more.tap()
        // Short drags keep a newly inserted row from being skipped by a full-screen swipe.
        let scroll = app.scrollViews.firstMatch
        for _ in 0..<12 where !lesson.isHittable {
            scroll.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.72))
                .press(forDuration: 0.05, thenDragTo: scroll.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)))
        }
        XCTAssertTrue(lesson.isHittable)
        lesson.tap()
        XCTAssertTrue(app.buttons["lesson.startQuiz"].waitForExistence(timeout: 5))
    }

    func testLessonShowsExamplesIllustrationsAndSources() {
        let app = launchApp()
        XCTAssertTrue(app.buttons["Beginner"].exists)
        XCTAssertTrue(app.buttons["Fundamentals"].exists)
        XCTAssertTrue(app.buttons["Advanced"].exists)
        XCTAssertFalse(app.buttons["Research"].exists)
        reveal(app.buttons["lesson.course-explorer-what-ai"], in: app)
        app.buttons["lesson.course-explorer-what-ai"].tap()
        app.swipeUp()
        XCTAssertTrue(app.staticTexts["A vivid example"].firstMatch.exists)
        XCTAssertTrue(app.staticTexts["Suggest: daisy"].exists)
        attachScreenshot(app, name: "Lesson example")
        let sources = app.staticTexts["Sources & further reading"]
        for _ in 0..<6 where !sources.isHittable { app.swipeUp() }
        XCTAssertTrue(sources.isHittable)
        XCTAssertTrue(app.staticTexts["Artificial Intelligence: Foundations of Computational Agents, 3rd ed."].firstMatch.exists)
        attachScreenshot(app, name: "Lesson sources")
    }

    private func attachScreenshot(_ app: XCUIApplication, name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    func testOpensSettingsAndPrivacySummary() {
        let app = launchApp()
        tapTab("tab.library", label: "Library", in: app)
        XCTAssertTrue(app.navigationBars["Library"].waitForExistence(timeout: 3))
        app.buttons["library.settings"].tap()
        XCTAssertTrue(app.navigationBars["Settings"].waitForExistence(timeout: 3))
        app.staticTexts["Privacy summary"].tap()
        XCTAssertTrue(app.navigationBars["Privacy summary"].waitForExistence(timeout: 3))
        XCTAssertTrue(app.staticTexts["Stored on device"].exists)
        let fullPolicy = app.descendants(matching: .any).matching(NSPredicate(format: "label == %@", "Read full privacy policy")).firstMatch
        XCTAssertTrue(fullPolicy.waitForExistence(timeout: 3))
        attachScreenshot(app, name: "Full privacy policy entry")
    }

    func testOnboardingSupportsChineseAndLargeText() {
        let app = launchApp(arguments: [
            "-onboarding-ui-testing",
            "-UIPreferredContentSizeCategoryName",
            UIContentSizeCategory.accessibilityExtraExtraExtraLarge.rawValue
        ])
        XCTAssertTrue(app.staticTexts["Learn AI clearly"].waitForExistence(timeout: 5))
        let chinese = app.buttons["简体中文"]
        XCTAssertTrue(chinese.waitForExistence(timeout: 3))
        chinese.tap()
        XCTAssertTrue(app.staticTexts["清晰学习 AI"].waitForExistence(timeout: 3))

        for _ in 0..<2 {
            let next = app.buttons["onboarding.continue"]
            XCTAssertTrue(next.waitForExistence(timeout: 3))
            next.tap()
        }
        XCTAssertTrue(app.buttons["开始学习"].waitForExistence(timeout: 3))
        app.buttons["开始学习"].tap()
        XCTAssertTrue(app.navigationBars["学习"].waitForExistence(timeout: 5))
    }

    func testAllFilterSurvivesReturningFromLesson() {
        let app = launchApp()
        tapTab("tab.library", label: "Library", in: app)
        app.buttons["library.settings"].tap()
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Preferred level,")).firstMatch.tap()
        app.buttons["Beginner"].tap()
        app.navigationBars.buttons.element(boundBy: 0).tap()
        tapTab("tab.learn", label: "Learn", in: app)
        app.buttons["All"].tap()
        reveal(app.buttons["lesson.course-explorer-what-ai"], in: app)
        app.buttons["lesson.course-explorer-what-ai"].tap()
        app.navigationBars.buttons.element(boundBy: 0).tap()
        let otherLevel = app.buttons["lesson.course-secondary-search"]
        reveal(otherLevel, in: app)
        XCTAssertTrue(otherLevel.exists)

    }

    func testSearchEmptyStateCanClearFilters() {
        let app = launchApp()
        let search = app.searchFields.firstMatch
        search.tap()
        search.typeText("zzzz-no-such-concept")
        XCTAssertTrue(app.staticTexts["No lessons found"].waitForExistence(timeout: 5))
        app.buttons["learn.clearFilters"].tap()
        XCTAssertFalse(app.staticTexts["No lessons found"].exists)
        XCTAssertFalse((search.value as? String ?? "").contains("zzzz-no-such-concept"))
        // Verify restored results while the search keyboard remains open.
        XCTAssertTrue(app.buttons["lesson.course-explorer-what-ai"].waitForExistence(timeout: 5))
    }

    func testFailedQuizAppearsInReviewAndCanResume() {
        let app = launchApp()
        reveal(app.buttons["lesson.course-explorer-what-ai"], in: app)
        app.buttons["lesson.course-explorer-what-ai"].tap()
        app.buttons["lesson.startQuiz"].tap()
        for question in 0..<6 {
            let choice = app.buttons["quiz.choice.\((question + 1) % 3)"]
            reveal(choice, in: app)
            choice.tap()
            app.buttons["quiz.next"].tap()
            app.buttons["quiz.next"].tap()
        }
        XCTAssertTrue(app.staticTexts["You scored 0 of 6"].waitForExistence(timeout: 3))
        app.buttons["quiz.done"].tap()
        app.navigationBars.buttons.element(boundBy: 0).tap()
        XCTAssertTrue(app.buttons["learn.continue"].waitForExistence(timeout: 3))
        app.buttons["learn.continue"].tap()
        XCTAssertTrue(app.buttons["lesson.startQuiz"].waitForExistence(timeout: 3))
        app.navigationBars.buttons.element(boundBy: 0).tap()
        tapTab("tab.library", label: "Library", in: app)
        XCTAssertTrue(app.staticTexts["0 / 600"].waitForExistence(timeout: 3))
        let review = app.buttons["review.course-explorer-what-ai"]
        XCTAssertTrue(review.exists)
        review.tap()
        XCTAssertTrue(app.buttons["lesson.startQuiz"].waitForExistence(timeout: 3))
    }

    func testClosingStartedQuizRequiresConfirmation() {
        let app = launchApp()
        reveal(app.buttons["lesson.course-explorer-what-ai"], in: app)
        app.buttons["lesson.course-explorer-what-ai"].tap()
        app.buttons["lesson.startQuiz"].tap()
        let choice = app.buttons["quiz.choice.0"]
        reveal(choice, in: app)
        choice.tap()
        app.buttons["Close"].tap()
        XCTAssertTrue(app.alerts["Leave this quiz?"].waitForExistence(timeout: 3))
        app.alerts.buttons["Keep learning"].tap()
        XCTAssertTrue(app.buttons["quiz.next"].isEnabled)
        app.buttons["Close"].tap()
        app.alerts.buttons["Leave quiz"].tap()
        XCTAssertTrue(app.buttons["lesson.startQuiz"].waitForExistence(timeout: 3))
    }

    func testAllContentIsFreeAndHistoricalSubscriptionsCanBeManaged() {
        let app = launchApp()
        XCTAssertFalse(app.buttons["learn.pro"].exists)
        tapTab("tab.library", label: "Library", in: app)
        app.buttons["library.settings"].tap()
        XCTAssertTrue(app.staticTexts["All content is free"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["Restore purchases"].exists)
        XCTAssertTrue(app.descendants(matching: .any).matching(NSPredicate(format: "label == %@", "Manage previous subscriptions")).firstMatch.exists)
        app.buttons["Terms of use"].tap()
        XCTAssertTrue(app.staticTexts["Free access"].waitForExistence(timeout: 5))
    }

    func testPreviouslyPaidLessonRemainsAccessibleAfterRelaunch() {
        let app = launchApp()
        let search = app.searchFields.firstMatch
        search.tap()
        search.typeText("Guidance strength")
        app.buttons["lesson.course-expanded-university-guidance-strength"].tap()
        XCTAssertTrue(app.buttons["lesson.startQuiz"].waitForExistence(timeout: 5))
        app.terminate()
        let resumed = launchApp(arguments: ["-ui-testing", "-preserve-ui-testing-data"])
        let next = resumed.buttons["learn.continue"]
        XCTAssertTrue(next.waitForExistence(timeout: 5))
        next.tap()
        XCTAssertTrue(resumed.buttons["lesson.startQuiz"].waitForExistence(timeout: 5))
    }

    func testCaptureAppStoreEnglishScreenshots() {
        captureAppStoreScreenshots(chinese: false)
    }

    func testCaptureAppStoreChineseScreenshots() {
        captureAppStoreScreenshots(chinese: true)
    }

    private func captureAppStoreScreenshots(chinese: Bool) {
        let app = launchApp(arguments: chinese ? ["-ui-testing", "-chinese-news-ui-testing"] : ["-ui-testing"])
        let locale = chinese ? "zh-Hans" : "en-US"
        XCTAssertTrue(XCUIApplication(bundleIdentifier: "com.apple.springboard").alerts.firstMatch.waitForNonExistence(timeout: 30), "Dismiss system alerts before capturing store screenshots")
        XCTAssertTrue(app.staticTexts[chinese ? "探索 AI，拓展你的可能。" : "Make AI your next skill."].waitForExistence(timeout: 5))
        attachScreenshot(app, name: "AppStore-\(locale)-01-Learn")
        let lesson = app.buttons["lesson.course-explorer-what-ai"]
        reveal(lesson, in: app)
        lesson.tap()
        XCTAssertTrue(app.buttons["lesson.startQuiz"].waitForExistence(timeout: 5))
        attachScreenshot(app, name: "AppStore-\(locale)-02-Lesson")
        app.buttons["lesson.startQuiz"].tap()
        XCTAssertTrue(app.buttons["quiz.choice.0"].waitForExistence(timeout: 5))
        attachScreenshot(app, name: "AppStore-\(locale)-03-Quiz")
    }

    private func launchApp(arguments: [String] = ["-ui-testing"]) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = arguments
        app.launch()
        return app
    }

    private func tapTab(_ identifier: String, label: String, in app: XCUIApplication) {
        let tab = app.descendants(matching: .any).matching(identifier: identifier).firstMatch
        if tab.waitForExistence(timeout: 1) {
            tab.tap()
        } else {
            let phoneTab = app.tabBars.buttons[label]
            XCTAssertTrue(phoneTab.waitForExistence(timeout: 5), "Missing tab \(identifier)")
            phoneTab.tap()
        }
    }
}
