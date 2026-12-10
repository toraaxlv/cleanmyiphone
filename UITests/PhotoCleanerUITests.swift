import XCTest

final class PhotoCleanerUITests: XCTestCase {
    private var app: XCUIApplication!
    private var springboard: XCUIApplication!

    override func setUpWithError() throws {
        continueAfterFailure = false
        app = XCUIApplication()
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

        // Open Aturan Aman from Beranda and turn off the 30 day protection.
        let protectionCard = hittableElementContaining("Aturan Aman aktif")
        XCTAssertTrue(protectionCard.isHittable, "Protection card not hittable on Beranda")
        protectionCard.tap()

        var recentPickerValue = element(label: "30 hari terakhir", in: app)
        _ = recentPickerValue.waitForExistence(timeout: 10)
        var pickerAttempts = 0
        while (!recentPickerValue.exists || !recentPickerValue.isHittable) && pickerAttempts < 15 {
            if recentPickerValue.exists {
                recentPickerValue.swipeUp()
            } else {
                app.swipeUp()
            }
            pickerAttempts += 1
            recentPickerValue = element(label: "30 hari terakhir", in: app)
        }
        XCTAssertTrue(recentPickerValue.isHittable, "Recent protection picker not hittable")
        recentPickerValue.tap()
        XCTAssertTrue(tapAnyLabel(["Tidak ada"], in: app, timeout: 10), "Option Tidak ada not found")

        // Back to Beranda, then into the Hari tab.
        let backButton = app.navigationBars.buttons.firstMatch
        XCTAssertTrue(backButton.waitForExistence(timeout: 10), "Back button not found in settings")
        backButton.tap()

        let daysTab = app.tabBars.buttons["Hari"].firstMatch
        XCTAssertTrue(daysTab.waitForExistence(timeout: 10), "Hari tab not found")
        daysTab.tap()

        // Open the first day row and select its first item.
        let firstDayRow = hittableElementContaining("bisa dibersihkan")
        XCTAssertTrue(firstDayRow.isHittable, "First day row not hittable")
        firstDayRow.tap()

        let firstItemDetail = hittableElementContaining("piksel")
        XCTAssertTrue(firstItemDetail.isHittable, "First item row not hittable in day detail")
        firstItemDetail.tap()

        // Review tab is the proof of selection in the new navigation.
        let reviewTab = app.tabBars.buttons["Terpilih"].firstMatch
        XCTAssertTrue(reviewTab.waitForExistence(timeout: 10), "Terpilih tab not found")
        reviewTab.tap()

        var reviewSummary = elementContaining("Cek sebelum hapus", in: app)
        if !reviewSummary.waitForExistence(timeout: 5) {
            // Fallback to the day quick select button, then come back to review.
            let daysTabAgain = app.tabBars.buttons["Hari"].firstMatch
            daysTabAgain.tap()
            let quickSelect = hittableElementContaining("Pilih semua yang aman di hari ini")
            XCTAssertTrue(quickSelect.isHittable, "Quick select button not hittable in day detail")
            quickSelect.tap()
            reviewTab.tap()
            reviewSummary = elementContaining("Cek sebelum hapus", in: app)
        }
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
        app.launch()

        let allowButton = element(label: "Izinkan Akses Foto", in: app)
        if allowButton.waitForExistence(timeout: 8) {
            allowButton.tap()
            _ = tapAnyLabel(
                ["Allow Access to All Photos", "Allow All Photos", "Allow Full Access"],
                in: springboard,
                timeout: 15
            )
        }

        let homeSummary = elementContaining("Library kamu sekarang", in: app)
        XCTAssertTrue(homeSummary.waitForExistence(timeout: 30), "Home summary did not appear for screenshots")
        attachScreenshot("01-home")

        let dismissWelcome = element(label: "Mengerti, mulai jelajah", in: app)
        if dismissWelcome.exists && dismissWelcome.isHittable {
            dismissWelcome.tap()
        }

        let daysTab = app.tabBars.buttons["Hari"].firstMatch
        if daysTab.waitForExistence(timeout: 10) {
            daysTab.tap()
            _ = elementContaining("Paling boros", in: app).waitForExistence(timeout: 10)
            attachScreenshot("02-days")

            let firstDayRow = hittableElementContaining("bisa dibersihkan")
            if firstDayRow.isHittable {
                firstDayRow.tap()
                _ = elementContaining("piksel", in: app).waitForExistence(timeout: 10)
                attachScreenshot("03-day-detail")
                let backButton = app.navigationBars.buttons.firstMatch
                if backButton.waitForExistence(timeout: 5) {
                    backButton.tap()
                }
            }
        }

        let reviewTab = app.tabBars.buttons["Terpilih"].firstMatch
        if reviewTab.waitForExistence(timeout: 10) {
            reviewTab.tap()
            _ = elementContaining("Belum ada yang dipilih", in: app).waitForExistence(timeout: 5)
            attachScreenshot("04-review")
        }

        let homeTab = app.tabBars.buttons["Beranda"].firstMatch
        if homeTab.waitForExistence(timeout: 10) {
            homeTab.tap()
            let protectionCard = hittableElementContaining("Aturan Aman aktif")
            if protectionCard.isHittable {
                protectionCard.tap()
                _ = elementContaining("Rentang waktu aman", in: app).waitForExistence(timeout: 10)
                attachScreenshot("05-settings")
                let backButton = app.navigationBars.buttons.firstMatch
                if backButton.waitForExistence(timeout: 5) {
                    backButton.tap()
                }
            }
        }

        let similarTab = app.tabBars.buttons["Mirip"].firstMatch
        if similarTab.waitForExistence(timeout: 10) {
            similarTab.tap()
            attachScreenshot("06-similar")
        }
    }
}
