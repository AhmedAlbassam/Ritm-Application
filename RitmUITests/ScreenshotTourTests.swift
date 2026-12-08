import XCTest

/// Walks through every main screen and attaches a screenshot of each to the test results.
///
/// Settings come from environment variables (pass them to `xcodebuild test` with a
/// `TEST_RUNNER_` prefix, e.g. `TEST_RUNNER_RITM_LANG=ar`):
/// - RITM_LANG: "en" (default) or "ar"
/// - RITM_TEXT_SIZE: a content size category, e.g. "UICTContentSizeCategoryAccessibilityXXXL"
/// - RITM_LABEL: prefix for screenshot names, e.g. "ar-dark-large"
/// Dark mode is set on the simulator itself (`simctl ui <device> appearance dark`).
final class ScreenshotTourTests: XCTestCase {
    private var env: [String: String] { ProcessInfo.processInfo.environment }
    private var language: String { env["RITM_LANG"] ?? "en" }
    private var label: String { env["RITM_LABEL"] ?? language }

    override func setUp() {
        continueAfterFailure = true
    }

    // MARK: Helpers

    private func launch(_ extra: [String]) -> XCUIApplication {
        let app = XCUIApplication()
        var args = [
            "-AppleLanguages", "(\(language))",
            "-AppleLocale", language == "ar" ? "ar_SA" : "en_US",
        ]
        if let size = env["RITM_TEXT_SIZE"] {
            args += ["-UIPreferredContentSizeCategoryName", size]
        }
        app.launchArguments = args + extra
        app.launch()
        return app
    }

    private func snap(_ name: String, wait seconds: Double = 1.2) {
        Thread.sleep(forTimeInterval: seconds)
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = "\(label)__\(name)"
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    @discardableResult
    private func tap(_ element: XCUIElement, timeout: Double = 5) -> Bool {
        guard element.waitForExistence(timeout: timeout) else { return false }
        element.tap()
        return true
    }

    private func back(_ app: XCUIApplication) {
        let button = app.navigationBars.buttons.element(boundBy: 0)
        if button.waitForExistence(timeout: 3) { button.tap() }
    }

    private func tab(_ app: XCUIApplication, _ index: Int) {
        dismissCelebrations(app)
        let button = app.tabBars.buttons.element(boundBy: index)
        if button.waitForExistence(timeout: 5) { button.tap() }
    }

    /// The results board opens by itself the first time a finished challenge is viewed.
    private func closeResultsIfShown(_ app: XCUIApplication, name: String) {
        let close = app.buttons["closeResults"]
        if close.waitForExistence(timeout: 2.5) {
            snap(name, wait: 3)
            close.tap()
        }
    }

    /// Screenshots and closes any achievement celebration that pops up.
    private func dismissCelebrations(_ app: XCUIApplication) {
        let continueButton = app.buttons["celebrationContinue"]
        var count = 0
        while continueButton.waitForExistence(timeout: 1.5), count < 6 {
            count += 1
            snap("09-celebration-\(count)", wait: 1.5)
            continueButton.tap()
        }
    }

    // MARK: Tours

    func test1_Onboarding() {
        let app = launch(["-hasCompletedOnboarding", "NO", "-sessionMode", "none"])
        snap("01-onboarding-1", wait: 2.5)
        app.swipeLeft()
        snap("02-onboarding-2", wait: 3.5)
        app.swipeLeft()
        snap("03-onboarding-3", wait: 3.5)
        app.swipeLeft()
        snap("04-onboarding-4", wait: 1.5)
    }

    func test2_Auth() {
        let app = launch(["-hasCompletedOnboarding", "YES", "-sessionMode", "none"])
        snap("05-login", wait: 2)
        if tap(app.buttons["signUpTab"]) {
            snap("06-signup")
        }
    }

    func test3_MainTour() {
        let app = launch([
            "-hasCompletedOnboarding", "YES", "-sessionMode", "demo",
            "-resetDemoData", "YES", "-seenChallengeResults", "",
        ])

        // Today
        Thread.sleep(forTimeInterval: 2)
        dismissCelebrations(app)
        snap("10-today", wait: 1)
        app.swipeUp()
        snap("11-today-scrolled")
        app.swipeDown()

        if tap(app.buttons["addGoalButton"]) {
            snap("12-add-goal")
            app.swipeUp()
            snap("13-add-goal-scrolled")
            tap(app.buttons["cancelButton"])
        }

        if tap(app.buttons["goalCard"].firstMatch) {
            snap("14-goal-detail")
            app.swipeUp()
            snap("15-goal-detail-scrolled")
            back(app)
        }

        if tap(app.buttons["todayMenu"]), tap(app.buttons["menuSettings"]) {
            snap("16-settings")
            app.swipeUp()
            snap("17-settings-scrolled")
            if tap(app.buttons["themeRow"]) {
                snap("18-themes")
                back(app)
            }
            app.swipeDown()
            tap(app.buttons["settingsDone"])
        }

        // Challenges
        tab(app, 1)
        snap("20-challenges")
        if tap(app.buttons["challengeCard-demo-duel"]) {
            closeResultsIfShown(app, name: "21b-results-unexpected")
            snap("21-challenge-1v1")
            app.swipeUp()
            snap("22-challenge-1v1-scrolled")
            if tap(app.buttons["teamChatCard"]) {
                snap("23-chat", wait: 2)
                back(app)
            }
            back(app)
        }
        if tap(app.buttons["challengeCard-demo-group"]) {
            closeResultsIfShown(app, name: "24b-results-unexpected")
            snap("24-challenge-group")
            app.swipeUp()
            snap("25-challenge-group-scrolled")
            back(app)
        }
        app.swipeUp()
        if tap(app.buttons["challengeCard-demo-finished"]) {
            closeResultsIfShown(app, name: "26-results-board")
            snap("27-challenge-finished")
            back(app)
        }

        // Friends
        tab(app, 2)
        snap("30-friends")
        app.swipeUp()
        snap("31-friends-scrolled")
        app.swipeDown()
        if tap(app.buttons["friendRow-demo-sara"]) {
            snap("32-profile-friend", wait: 1.8)
            back(app)
        }

        // Insights
        tab(app, 3)
        snap("40-insights", wait: 2)
        app.swipeUp()
        snap("41-insights-scrolled")
        app.swipeUp()
        snap("42-insights-scrolled-more")

        // Achievements
        tab(app, 4)
        snap("50-achievements", wait: 2)
        app.swipeUp()
        snap("51-achievements-scrolled")
    }
}
