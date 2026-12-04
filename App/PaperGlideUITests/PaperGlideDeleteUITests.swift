import XCTest

/// Confirm and cancel for Delete my data. The app has no Supabase project in CI,
/// so an unstubbed confirm is offline. `-paperGlideDeleteStub` stands in for the RPC.
final class PaperGlideDeleteUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    func testCancelLeavesTheDeviceAlone() {
        let app = launch()
        dismissName(app)
        let alert = openDelete(app)
        let body = alert.staticTexts.matching(
            NSPredicate(format: "label CONTAINS %@", "This removes your name")
        ).firstMatch
        XCTAssertTrue(body.exists, "alert did not show the delete body")
        XCTAssertTrue(alert.buttons["Cancel"].isEnabled)
        XCTAssertTrue(alert.buttons["Delete"].isEnabled)
        save(app, "delete-confirm-dialog")
        alert.buttons["Cancel"].tap()
        XCTAssertFalse(app.alerts["Delete your data?"].waitForExistence(timeout: 2))
        XCTAssertFalse(app.staticTexts["nameHelper"].exists)
        XCTAssertEqual(app.staticTexts["startBestScore"].label, "Best score 9")
        XCTAssertTrue(app.buttons["deleteDataButton"].exists)
        XCTAssertFalse(app.staticTexts["deleteToast"].exists)
    }

    func testConfirmOfflineDeletesNothing() {
        let app = launch()
        dismissName(app)
        let alert = openDelete(app)
        alert.buttons["Delete"].tap()
        let toast = app.staticTexts["deleteToast"]
        XCTAssertTrue(toast.waitForExistence(timeout: 5))
        XCTAssertEqual(toast.label, "You're offline. Connect and try again.")
        XCTAssertFalse(app.staticTexts["nameHelper"].exists)
        XCTAssertEqual(app.staticTexts["startBestScore"].label, "Best score 9")
    }

    func testConfirmSuccessResetsAndFailureLeavesData() {
        let success = XCUIApplication()
        success.launchArguments = [
            "-paperGlideResetStore",
            "-paperGlidePresetBest", "9",
            "-paperGlideDeleteStub", "success"
        ]
        success.launch()
        dismissName(success)
        let alert = openDelete(success)
        alert.buttons["Delete"].tap()
        let progress = success.staticTexts.matching(NSPredicate(format: "label == %@", "Deleting...")).firstMatch
        XCTAssertTrue(progress.waitForExistence(timeout: 6))
        XCTAssertEqual(progress.label, "Deleting...")
        let cancel = success.buttons["Cancel"]
        let confirm = success.buttons["Delete"]
        XCTAssertTrue(cancel.exists)
        XCTAssertFalse(cancel.isEnabled)
        XCTAssertFalse(confirm.isEnabled)
        save(success, "delete-deleting")
        let done = success.staticTexts["deleteToast"]
        XCTAssertTrue(done.waitForExistence(timeout: 5))
        XCTAssertEqual(done.label, "Your data is deleted.")
        save(success, "delete-success-toast")
        XCTAssertTrue(success.staticTexts["nameHelper"].waitForExistence(timeout: 5))
        XCTAssertEqual(success.staticTexts["startBestScore"].label, "Best score 0")

        success.terminate()
        let failure = XCUIApplication()
        failure.launchArguments = [
            "-paperGlideResetStore",
            "-paperGlidePresetBest", "9",
            "-paperGlideDeleteStub", "failure"
        ]
        failure.launch()
        dismissName(failure)
        let failedAlert = openDelete(failure)
        failedAlert.buttons["Delete"].tap()
        let failed = failure.staticTexts.matching(NSPredicate(format: "label == %@", "Deleting...")).firstMatch
        XCTAssertTrue(failed.waitForExistence(timeout: 6))
        let toast = failure.staticTexts["deleteToast"]
        XCTAssertTrue(toast.waitForExistence(timeout: 5))
        XCTAssertEqual(toast.label, "Something went wrong. Nothing was deleted. Try again.")
        XCTAssertFalse(failure.staticTexts["nameHelper"].exists)
        XCTAssertEqual(failure.staticTexts["startBestScore"].label, "Best score 9")
    }

    private func launch() -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-paperGlideResetStore", "-paperGlidePresetBest", "9"]
        app.launch()
        return app
    }

    private func dismissName(_ app: XCUIApplication) {
        let later = app.buttons["nameLaterButton"]
        XCTAssertTrue(later.waitForExistence(timeout: 15))
        later.tap()
    }

    private let deleteBody = "This removes your name, scores and reports from Paper Glide's servers and resets this device. Your name becomes free for anyone to take. This can't be undone."

    private func openDelete(_ app: XCUIApplication) -> XCUIElement {
        let link = app.buttons["deleteDataButton"]
        XCTAssertTrue(link.waitForExistence(timeout: 5))
        XCTAssertEqual(link.label, "Delete my data")
        if !link.isHittable {
            app.swipeUp()
        }
        link.tap()
        let alert = app.alerts["Delete your data?"]
        XCTAssertTrue(alert.waitForExistence(timeout: 5))
        return alert
    }

    private func save(_ app: XCUIApplication, _ name: String) {
        RunLoop.current.run(until: Date().addingTimeInterval(0.3))
        let screenshot = XCUIScreen.main.screenshot()
        let attachment = XCTAttachment(screenshot: screenshot)
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
        _ = app
    }
}
