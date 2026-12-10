import XCTest

final class PhotoCleanerUITests: XCTestCase {
    private var app: XCUIApplication!
    private var springboard: XCUIApplication!

    override func setUpWithError() throws {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launchArguments += ["-appLanguage", "id", "-testProtectRecentDays", "0"]
        springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
    }

    private func element(label: String, in targetApp: XCUIApplication) -> XCUIElement {
        targetApp.descendants(matching: .any).matching(NSPredicate(format: "label == %@", label)).firstMatch
    }

    private func elementContaining(_ text: String, in targetApp: XCUIApplication) -> XCUIElement {
        targetApp.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", text)).firstMatch
    }

    private func scrollUntilHittable(_ target: XCUIElement, labelForRefetch: String, maxAttempts: Int = 15) {
        var current = target
        var attempts = 0
        while (!current.exists || !current.isHittable) && attempts < maxAttempts {
            if current.exists {
                current.swipeUp()
            } else {
                app.swipeUp()
            }
            attempts += 1
            current = elementContaining(labelForRefetch, in: app)
        }
        _ = current
    }

    private func hittableElementContaining(_ text: String, timeout: TimeInterval = 15) -> XCUIElement {
        var current = elementContaining(text, in: app)
        _ = current.waitForExistence(timeout: timeout)
        var attempts = 0
        while (!current.exists || !current.isHittable) && attempts < 15 {
            if current.exists {
                current.swipeUp()
            } else {
                app.swipeUp()
            }
            attempts += 1
            current = elementContaining(text, in: app)
        }
        return current
    }

    /// Scrolls the whole screen until an element becomes hittable. For elements far below
    /// the fold whose own frame is empty until they scroll into view.
    private func hittableByScrolling(_ text: String, maxAttempts: Int = 20) -> XCUIElement {
        var current = elementContaining(text, in: app)
        _ = current.waitForExistence(timeout: 10)
        var attempts = 0
        while (!current.exists || !current.isHittable) && attempts < maxAttempts {
            app.swipeUp()
            attempts += 1
            current = elementContaining(text, in: app)
        }
        return current
    }

    private func tapAnyLabel(_ labels: [String], in targetApp: XCUIApplication, timeout: TimeInterval = 15) -> Bool {
        for label in labels {
            let candidate = element(label: label, in: targetApp)
            let deadline = Date().addingTimeInterval(timeout)
            while Date() < deadline {
                if candidate.exists && candidate.isHittable {
                    candidate.tap()
                    return true
                }
                _ = candidate.waitForExistence(timeout: 2)
            }
            if candidate.exists {
                candidate.tap()
                return true
            }
        }
        return false
    }

    func testDeleteOneDummyPhotoViaFullUserFlow() throws {
        app.launch()

        // Permission welcome first, then the iOS system Photos alert when access is not granted yet.
        let allowButton = element(label: "Izinkan Akses Foto", in: app)
        if allowButton.waitForExistence(timeout: 8) {
            allowButton.tap()
            let granted = tapAnyLabel(
                ["Allow Access to All Photos", "Allow All Photos", "Allow Full Access"],
                in: springboard,
                timeout: 15
            )
            XCTAssertTrue(granted, "System Photos permission button not found")
        }

        let homeSummary = elementContaining("Library kamu sekarang", in: app)
        XCTAssertTrue(homeSummary.waitForExistence(timeout: 30), "New home summary did not appear")

        // Recent-day protection is seeded off through a launch argument in setUp,
        // because driving the settings picker menu in XCUI proved too flaky.
        // ProtectionSettings logic itself is covered by the unit tests.
        let browseDaysCard = hittableByScrolling("Jelajahi per hari")
        XCTAssertTrue(browseDaysCard.isHittable, "Jelajahi per hari card not hittable")
        browseDaysCard.tap()

        // Open the first day row and quick-select every safe item in it.
        // Tapping one row is brittle because the first row can be a protected favorite.
        let firstDayRow = hittableElementContaining("bisa dibersihkan")
        XCTAssertTrue(firstDayRow.isHittable, "First day row not hittable")
        firstDayRow.tap()

        let quickSelect = hittableElementContaining("Pilih semua yang aman di hari ini")
        XCTAssertTrue(quickSelect.isHittable, "Quick select button not hittable in day detail")
        quickSelect.tap()

        // Review tab is the proof of selection in the new navigation.
        let reviewTab = app.tabBars.buttons["Terpilih"].firstMatch
        XCTAssertTrue(reviewTab.waitForExistence(timeout: 10), "Terpilih tab not found")
        reviewTab.tap()

        let reviewSummary = elementContaining("Cek sebelum hapus", in: app)
        XCTAssertTrue(reviewSummary.waitForExistence(timeout: 15), "Review screen did not show selection")

        // Delete from review, confirm in app, then confirm in the system dialog.
        let deleteButton = app.descendants(matching: .button)
            .matching(NSPredicate(format: "label BEGINSWITH %@", "Hapus"))
            .firstMatch
        XCTAssertTrue(deleteButton.waitForExistence(timeout: 10), "Review delete button not found")
        deleteButton.tap()

        XCTAssertTrue(
            tapAnyLabel(["Hapus"], in: app, timeout: 10),
            "App delete confirmation button not found"
        )
        XCTAssertTrue(
            tapAnyLabel(["Delete", "Hapus"], in: springboard, timeout: 15),
            "System delete confirmation button not found"
        )

        let emptyReview = elementContaining("Belum ada yang dipilih", in: app)
        XCTAssertTrue(emptyReview.waitForExistence(timeout: 20), "Review did not become empty after confirmed deletion")
    }

    private func attachScreenshot(_ name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    /// Captures the main screens for the README. Best effort navigation, home is the only hard assertion.
    func testCaptureScreenshots() throws {
        app.launchArguments = ["-appLanguage", "en", "-testProtectRecentDays", "0"]
        app.launch()

        let allowButton = element(label: "Allow Photo Access", in: app)
        if allowButton.waitForExistence(timeout: 8) {
            allowButton.tap()
            _ = tapAnyLabel(
                ["Allow Access to All Photos", "Allow All Photos", "Allow Full Access"],
                in: springboard,
                timeout: 15
            )
        }

        let homeSummary = elementContaining("Your library now", in: app)
        XCTAssertTrue(homeSummary.waitForExistence(timeout: 30), "Home summary did not appear for screenshots")
        attachScreenshot("01-home")

        let dismissWelcome = element(label: "Got it, start browsing", in: app)
        if dismissWelcome.exists && dismissWelcome.isHittable {
            dismissWelcome.tap()
        }

        let browseDaysCard = hittableByScrolling("Browse by day")
        if browseDaysCard.isHittable {
            browseDaysCard.tap()
            _ = elementContaining("Heaviest", in: app).waitForExistence(timeout: 10)
            attachScreenshot("02-days")

            let firstDayRow = hittableElementContaining("cleanable")
            if firstDayRow.isHittable {
                firstDayRow.tap()
                _ = elementContaining("pixels", in: app).waitForExistence(timeout: 10)
                Thread.sleep(forTimeInterval: 5)
                attachScreenshot("03-day-detail")
                let backButton = app.navigationBars.buttons.firstMatch
                if backButton.waitForExistence(timeout: 5) {
                    backButton.tap()
                }
                let backToHome = app.navigationBars.buttons.firstMatch
                if backToHome.waitForExistence(timeout: 5) {
                    backToHome.tap()
                }
            }
        }

        let reviewTab = app.tabBars.buttons["Selected"].firstMatch
        if reviewTab.waitForExistence(timeout: 10) {
            reviewTab.tap()
            _ = elementContaining("Nothing selected yet", in: app).waitForExistence(timeout: 5)
            attachScreenshot("04-review")
        }

        let triageTab = app.tabBars.buttons["Review"].firstMatch
        if triageTab.waitForExistence(timeout: 10) {
            triageTab.tap()
            _ = elementContaining("Mark for deletion", in: app).waitForExistence(timeout: 10)
            _ = app.images.firstMatch.waitForExistence(timeout: 20)
            attachScreenshot("05-triage")
        }

        let similarTab = app.tabBars.buttons["Similar"].firstMatch
        if similarTab.waitForExistence(timeout: 10) {
            similarTab.tap()
            attachScreenshot("06-similar")
        }
    }

    /// Day detail must support timestamp and size sorting, and long press must open the big preview.
    func testDayDetailSortAndLongPressPreview() throws {
        app.launchArguments = ["-appLanguage", "en", "-testProtectRecentDays", "0"]
        app.launch()

        let allowButton = element(label: "Allow Photo Access", in: app)
        if allowButton.waitForExistence(timeout: 8) {
            allowButton.tap()
            _ = tapAnyLabel(
                ["Allow Access to All Photos", "Allow All Photos", "Allow Full Access"],
                in: springboard,
                timeout: 15
            )
        }

        let browseDaysCard = hittableByScrolling("Browse by day")
        XCTAssertTrue(browseDaysCard.isHittable, "Browse by day card not hittable")
        browseDaysCard.tap()

        let firstDayRow = hittableElementContaining("cleanable")
        XCTAssertTrue(firstDayRow.isHittable, "First day row not hittable")
        firstDayRow.tap()

        let firstRow = hittableElementContaining("pixels")
        XCTAssertTrue(firstRow.isHittable, "First item row not hittable in day detail")
        firstRow.press(forDuration: 0.9)

        let closeButton = app.buttons["Close"].firstMatch
        XCTAssertTrue(closeButton.waitForExistence(timeout: 10), "Long press preview did not open")
        attachScreenshot("07-long-press-preview")

        app.swipeLeft()
        XCTAssertTrue(closeButton.waitForExistence(timeout: 5), "Preview pager closed after swipe left")
        app.swipeRight()
        XCTAssertTrue(closeButton.waitForExistence(timeout: 5), "Preview pager closed after swipe right")

        closeButton.tap()

        XCTAssertTrue(
            elementContaining("pixels", in: app).waitForExistence(timeout: 10),
            "Day detail did not remain after closing preview"
        )

        XCTAssertTrue(
            tapAnyLabel(["Oldest"], in: app, timeout: 10),
            "Sort option Oldest not found in day detail"
        )
        XCTAssertTrue(
            elementContaining("pixels", in: app).waitForExistence(timeout: 10),
            "Day detail rows missing after sorting Oldest"
        )

        XCTAssertTrue(
            tapAnyLabel(["Largest"], in: app, timeout: 10),
            "Sort option Largest not found in day detail"
        )
        XCTAssertTrue(
            elementContaining("pixels", in: app).waitForExistence(timeout: 10),
            "Day detail rows missing after sorting Largest"
        )

        // Triage tab must let the user mark the current item and see it land in review.
        let triageTab = app.tabBars.buttons["Review"].firstMatch
        XCTAssertTrue(triageTab.waitForExistence(timeout: 10), "Review tab not found")
        triageTab.tap()

        let markDeleteButton = app.buttons["Mark for deletion"].firstMatch
        XCTAssertTrue(markDeleteButton.waitForExistence(timeout: 15), "Triage mark delete button not found")
        markDeleteButton.tap()

        let reviewTabAfterTriage = app.tabBars.buttons["Selected"].firstMatch
        XCTAssertTrue(reviewTabAfterTriage.waitForExistence(timeout: 10), "Selected tab not found after triage")
        reviewTabAfterTriage.tap()
        XCTAssertTrue(
            elementContaining("Review before deleting", in: app).waitForExistence(timeout: 10),
            "Triage selection did not reach review"
        )
    }
}
