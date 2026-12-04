import XCTest

/// Simulator screenshots.
///
/// `hook-*` uses `-paperGlideEndScore`. That is a test hook: physics does not run,
/// and the first tap calls `endRun(withScore:)`.
///
/// `sim-*` uses seed 1 and a 0.1s guided stride. Each Glide tap is one real flap
/// plus 0.1s of the real simulation. Coast is the same simulation with no flap.
/// The test taps when the plane is below the next opening, the same rule
/// as GlidePilot. After one real clear it only coasts into a collision.
/// Nothing in that test forces the score.
private struct CopiedShare {
    var text: String?
    var last = ""
    var itemCount = 0
    var pixelWidth = 0
    var pixelHeight = 0
    var byteCount = 0
}

final class PaperGlideScreenshotTests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    func testCaptureHookedScreens() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-paperGlideResetStore", "-paperGlideEndScore", "1"]
        app.launch()

        let play = app.buttons["playButton"]
        XCTAssertTrue(play.waitForExistence(timeout: 15))
        let report = app.buttons["reportButton"]
        XCTAssertTrue(report.exists)
        XCTAssertTrue(report.isEnabled)
        XCTAssertEqual(report.label, "Report a problem")
        save("hook-01-start")

        play.tap()
        let coach = app.staticTexts["coachLabel"]
        XCTAssertTrue(coach.waitForExistence(timeout: 10))
        XCTAssertEqual(coach.label, "tap to glide")
        save("hook-02-first-run-coach")

        let glide = app.buttons["glideTapArea"]
        XCTAssertTrue(glide.waitForExistence(timeout: 5))
        glide.tap()

        let newBest = app.staticTexts["newBestLabel"]
        XCTAssertTrue(newBest.waitForExistence(timeout: 10))
        XCTAssertEqual(newBest.label, "New best!")
        let bestBeforeShare = app.staticTexts["bestScoreLabel"].label
        XCTAssertEqual(bestBeforeShare, "Best score 1")
        save("hook-03-death-new-best-HOOK")

        tapShare(app)
        var copy = copyControl(app, timeout: 15)
        if copy == nil, !shareSheetVisible(app) {
            XCTContext.runActivity(named: "share retry") { _ in
                print("share retry")
            }
            tapShare(app)
            copy = copyControl(app, timeout: 15)
        }
        if copy == nil, shareSheetVisible(app) {
            copy = copyControl(app, timeout: 8)
        }
        XCTAssertTrue(shareSheetVisible(app) || copy != nil, "Share sheet did not open. Nearby labels: \(nearbyShareLabels(app))")
        XCTAssertNotNil(copy, "Copy was not in the share sheet. Nearby labels: \(nearbyShareLabels(app))")
        let saveImage = labeledControl(app, name: "Save Image", timeout: 8)
        XCTAssertNotNil(saveImage, "Save Image was not in the share sheet. Nearby labels: \(nearbyShareLabels(app))")
        XCTAssertTrue(cardPreviewVisible(app), "Share preview did not show the card. Nearby labels: \(nearbyShareLabels(app))")
        save("hook-04-share-sheet")
        let beforeCopy = settledItemExports(app)
        if copy!.isHittable {
            copy!.tap()
        } else {
            copy!.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        }
        let transferred = itemExportAfterCopy(app, above: beforeCopy)
        dismissShareSheet(app)
        XCTAssertGreaterThan(
            transferred.itemCount,
            beforeCopy,
            "Copy did not export the share item. before=\(beforeCopy) readout=\(transferLabel(app))"
        )
        XCTAssertEqual(transferred.last, "item", "Copy exported \(transferred.last), not the share item")
        XCTAssertGreaterThan(transferred.byteCount, 8_000, "share item PNG")
        XCTAssertEqual(transferred.pixelWidth, 1080, "share item width")
        XCTAssertEqual(transferred.pixelHeight, 1350, "share item height")

        let deathScore = app.staticTexts["deathScore"]
        XCTAssertTrue(deathScore.waitForExistence(timeout: 5))
        XCTAssertEqual(deathScore.label, "Score 1")
        XCTAssertEqual(app.staticTexts["newBestLabel"].label, "New best!")
        let home = app.buttons["homeButton"]
        XCTAssertTrue(home.waitForExistence(timeout: 5))
        let hittableDeadline = Date().addingTimeInterval(8)
        while Date() < hittableDeadline && !home.isHittable {
            dismissShareSheet(app)
        }
        XCTAssertTrue(home.isHittable)
        let best = app.staticTexts["bestScoreLabel"]
        XCTAssertTrue(best.exists)
        XCTAssertEqual(best.label, bestBeforeShare)
        let retry = app.buttons["retryButton"]
        XCTAssertTrue(retry.exists)
        XCTAssertTrue(retry.isHittable)
        home.tap()
        let startBest = app.staticTexts["startBestScore"]
        XCTAssertTrue(startBest.waitForExistence(timeout: 10))
        XCTAssertEqual(startBest.label, "Best score 1")
        XCTAssertTrue(app.buttons["playButton"].exists)
        XCTAssertFalse(app.staticTexts["newBestLabel"].exists)
        save("hook-05-home-best-score")
    }

    /// Repro: delete the Copy tap. The item-export assert must fail.
    func testRemovingTheCopyTapFailsTheShareAssert() {
        continueAfterFailure = true
        let app = launchDeathShare()
        let before = settledItemExports(app)
        let after = pollItemExports(app, above: before)
        XCTExpectFailure("Deleting the Copy tap must fail the share-item assert") {
            XCTAssertGreaterThan(
                after,
                before,
                "before=\(before) readout=\(self.transferLabel(app))"
            )
        }
    }

    /// Repro: the shared item is the caption string, and the preview is still the card.
    func testCaptionItemFailsTheShareAssert() {
        continueAfterFailure = true
        let app = launchDeathShare(
            extraArguments: ["-paperGlideShareCaptionItem"],
            requireSaveImage: false,
            requirePreview: false
        )
        let copy = copyControl(app, timeout: 5)
        XCTAssertNotNil(copy, "Copy was not in the caption share sheet. Nearby labels: \(nearbyShareLabels(app))")
        let before = settledItemExports(app)
        if copy!.isHittable {
            copy!.tap()
        } else {
            copy!.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        }
        let after = pollItemExports(app, above: before)
        XCTExpectFailure("Sharing the caption, with the card only as the preview, must fail the share-item assert") {
            XCTAssertGreaterThan(
                after,
                before,
                "before=\(before) readout=\(self.transferLabel(app))"
            )
        }
    }

    func testRealSimulationClearsAGapThenCollides() throws {
        let app = XCUIApplication()
        app.launchArguments = [
            "-paperGlideResetStore",
            "-paperGlideSeed", "1",
            "-paperGlideGuidedStride", "0.1"
        ]
        app.launch()

        XCTAssertTrue(app.buttons["playButton"].waitForExistence(timeout: 15))
        app.buttons["playButton"].tap()
        XCTAssertTrue(app.staticTexts["coachLabel"].waitForExistence(timeout: 10))
        save("sim-01-coach")

        let glide = app.buttons["glideTapArea"]
        let coast = app.buttons["coastButton"]
        XCTAssertTrue(glide.waitForExistence(timeout: 5))
        XCTAssertTrue(coast.waitForExistence(timeout: 5))

        var rose = false
        var fell = false
        var savedImpulse = false
        var savedDrop = false
        var savedClear = false
        var frameIndex = 0

        for step in 0..<160 {
            if app.staticTexts["deathScore"].exists {
                break
            }
            let before = try flightState(app)
            if !savedClear, before.score >= 1 {
                save("sim-04-gap-cleared")
                savedClear = true
            }
            if step % 4 == 0 {
                save(String(format: "sim-frame-%02d", frameIndex))
                frameIndex += 1
            }
            if savedClear || before.advice != "tap" {
                coast.tap()
            } else {
                glide.tap()
            }
            if app.staticTexts["deathScore"].exists {
                break
            }
            let after = try flightState(app)
            if before.advice == "tap", after.y > before.y + 0.5 {
                rose = true
                if !savedImpulse {
                    save("sim-02-after-impulse")
                    savedImpulse = true
                }
            }
            if before.advice == "coast", after.y < before.y - 0.5 {
                fell = true
                if !savedDrop {
                    save("sim-03-gravity-drop")
                    savedDrop = true
                }
            }
        }

        let deathScore = app.staticTexts["deathScore"]
        XCTAssertTrue(deathScore.waitForExistence(timeout: 2), "Guided flight did not end in a collision")
        XCTAssertTrue(rose, "No Glide tap moved the plane upward")
        XCTAssertTrue(fell, "No Coast step let gravity pull the plane down")
        XCTAssertTrue(savedClear, "The plane never cleared a real window")
        let scoreLabel = deathScore.label
        let score = scoreValue(from: scoreLabel)
        XCTAssertGreaterThanOrEqual(score, 1)
        XCTAssertTrue(app.staticTexts["newBestLabel"].exists)
        save("sim-05-collision-death")

        tap(app.buttons["homeButton"], in: app)
        let startBest = app.staticTexts["startBestScore"]
        XCTAssertTrue(startBest.waitForExistence(timeout: 10))
        XCTAssertEqual(startBest.label, "Best score \(score)")
        XCTAssertTrue(app.buttons["playButton"].exists)
        save("sim-06-home-after-real-run")
    }

    private func flightState(_ app: XCUIApplication) throws -> (advice: String, y: Double, target: Double, score: Int) {
        let element = app.staticTexts["flightState"]
        XCTAssertTrue(element.waitForExistence(timeout: 5))
        let raw = element.label
        var fields: [String: String] = [:]
        for part in raw.split(separator: ";") {
            let pieces = part.split(separator: "=", maxSplits: 1).map(String.init)
            if pieces.count == 2 {
                fields[pieces[0]] = pieces[1]
            }
        }
        guard let advice = fields["advice"],
              let y = fields["y"].flatMap(Double.init),
              let target = fields["target"].flatMap(Double.init),
              let score = fields["score"].flatMap(Int.init) else {
            XCTFail("Unreadable flight state: \(raw)")
            return ("coast", 0, 0, 0)
        }
        return (advice, y, target, score)
    }

    private func scoreValue(from label: String) -> Int {
        Int(label.split(separator: " ").last.map(String.init) ?? "") ?? -1
    }

    private func launchDeathShare(
        extraArguments: [String] = [],
        requireSaveImage: Bool = true,
        requirePreview: Bool = true
    ) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-paperGlideResetStore", "-paperGlideEndScore", "1"] + extraArguments
        app.launch()
        let play = app.buttons["playButton"]
        XCTAssertTrue(play.waitForExistence(timeout: 15))
        play.tap()
        let glide = app.buttons["glideTapArea"]
        XCTAssertTrue(glide.waitForExistence(timeout: 10))
        glide.tap()
        XCTAssertTrue(app.staticTexts["newBestLabel"].waitForExistence(timeout: 10))
        tapShare(app)
        let copy = copyControl(app, timeout: 15)
        XCTAssertNotNil(copy, "Copy was not in the share sheet. Nearby labels: \(nearbyShareLabels(app))")
        if requireSaveImage {
            XCTAssertNotNil(labeledControl(app, name: "Save Image", timeout: 8), "Save Image was not in the share sheet")
        }
        if requirePreview {
            XCTAssertTrue(cardPreviewVisible(app), "Share preview did not show the card. Nearby labels: \(nearbyShareLabels(app))")
        }
        return app
    }

    /// Watches for a new item export and returns the count. It does not fail on timeout.
    private func pollItemExports(_ app: XCUIApplication, above baseline: Int) -> Int {
        let deadline = Date().addingTimeInterval(8)
        var label = transferLabel(app)
        while Date() < deadline {
            label = transferLabel(app)
            let count = itemExports(label)
            if count > baseline {
                return count
            }
            RunLoop.current.run(until: Date().addingTimeInterval(0.2))
        }
        return itemExports(label)
    }

    /// Item-export count once the open sheet has stopped asking for more PNGs.
    /// Preview exports do not count.
    private func settledItemExports(_ app: XCUIApplication) -> Int {
        let deadline = Date().addingTimeInterval(3)
        var last = transferLabel(app)
        var stableSince = Date()
        while Date() < deadline {
            RunLoop.current.run(until: Date().addingTimeInterval(0.2))
            let label = transferLabel(app)
            if label != last {
                last = label
                stableSince = Date()
            } else if Date().timeIntervalSince(stableSince) >= 0.8 {
                break
            }
        }
        return itemExports(last)
    }

    /// Fails when Copy does not cause a new export of the share item.
    /// A timeout is a failure. The preview's PNG is not a success.
    private func itemExportAfterCopy(_ app: XCUIApplication, above baseline: Int) -> CopiedShare {
        let deadline = Date().addingTimeInterval(8)
        var label = transferLabel(app)
        while Date() < deadline {
            label = transferLabel(app)
            if itemExports(label) > baseline {
                return copiedShare(label)
            }
            RunLoop.current.run(until: Date().addingTimeInterval(0.2))
        }
        XCTFail("Copy did not export the share item within 8s. before=\(baseline) readout=\(label)")
        return copiedShare(label)
    }

    private func copiedShare(_ label: String) -> CopiedShare {
        CopiedShare(
            text: nil,
            last: payloadField(label, "last") ?? "",
            itemCount: itemExports(label),
            pixelWidth: Int(payloadField(label, "w") ?? "") ?? 0,
            pixelHeight: Int(payloadField(label, "h") ?? "") ?? 0,
            byteCount: payloadBytes(label)
        )
    }

    private func transferLabel(_ app: XCUIApplication) -> String {
        let readout = app.staticTexts["shareTransfer"]
        return readout.exists ? readout.label : ""
    }

    private func itemExports(_ label: String) -> Int {
        Int(payloadField(label, "item") ?? "") ?? 0
    }

    private func payloadBytes(_ label: String) -> Int {
        Int(payloadField(label, "bytes") ?? "") ?? 0
    }

    private func payloadField(_ label: String, _ name: String) -> String? {
        for part in label.split(separator: ";") {
            let pieces = part.split(separator: "=", maxSplits: 1).map(String.init)
            if pieces.count == 2, pieces[0] == name {
                return pieces[1]
            }
        }
        return nil
    }

    private func shareSheetVisible(_ app: XCUIApplication) -> Bool {
        let markers = ["LP.CaptionBar.BottomCaption", "Copy", "Save to Files", "Reminders"]
        for host in shareHosts(app) {
            if host.otherElements["LP.CaptionBar.BottomCaption"].exists { return true }
            for name in markers where host.buttons[name].exists || host.staticTexts[name].exists {
                return true
            }
        }
        return false
    }

    private func copyControl(_ app: XCUIApplication, timeout: TimeInterval) -> XCUIElement? {
        labeledControl(app, name: "Copy", timeout: timeout)
    }

    private func labeledControl(_ app: XCUIApplication, name: String, timeout: TimeInterval) -> XCUIElement? {
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            for host in shareHosts(app) {
                let button = host.buttons[name]
                if button.exists { return button }
                let text = host.staticTexts[name]
                if text.exists { return text }
                let cell = host.cells[name]
                if cell.exists { return cell }
            }
            RunLoop.current.run(until: Date().addingTimeInterval(0.25))
        }
        return nil
    }

    private func cardPreviewVisible(_ app: XCUIApplication) -> Bool {
        let preview = NSPredicate(format: "label CONTAINS[c] 'PNG' OR label == 'Paper Glide' OR label CONTAINS[c] 'Image'")
        for host in shareHosts(app) {
            if host.staticTexts.matching(preview).firstMatch.exists { return true }
            if host.buttons.matching(preview).firstMatch.exists { return true }
            if host.images.matching(preview).firstMatch.exists { return true }
        }
        return false
    }

    private func nearbyShareLabels(_ app: XCUIApplication) -> [String] {
        let names = ["Copy", "Save Image", "Paper Glide", "Save to Files"]
        var nearby: [String] = []
        for host in shareHosts(app) {
            for name in names {
                if host.buttons[name].exists { nearby.append("button \(name)") }
                if host.staticTexts[name].exists { nearby.append("text \(name)") }
            }
        }
        return nearby
    }

    private func shareHosts(_ app: XCUIApplication) -> [XCUIApplication] {
        [
            app,
            XCUIApplication(bundleIdentifier: "com.apple.springboard")
        ]
    }

    private func dismissShareSheet(_ app: XCUIApplication) {
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        let labels = ["Close", "Cancel", "Done", "Dismiss"]
        for host in [app, springboard] {
            for label in labels where host.buttons[label].exists {
                host.buttons[label].tap()
                return
            }
        }
        let caption = app.otherElements["LP.CaptionBar.BottomCaption"]
        if caption.exists {
            let start = caption.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.2))
            let end = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.95))
            start.press(forDuration: 0.05, thenDragTo: end)
            return
        }
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.12)).tap()
    }

    private func tapShare(_ app: XCUIApplication) {
        let share = app.buttons["shareButton"]
        let deadline = Date().addingTimeInterval(5)
        while Date() < deadline && !share.isHittable {
            RunLoop.current.run(until: Date().addingTimeInterval(0.2))
        }
        if share.isHittable {
            share.tap()
        } else if share.exists {
            XCTContext.runActivity(named: "tapShare coordinate fallback") { _ in
                print("tapShare coordinate fallback")
            }
            share.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        }
    }

    private func tap(_ element: XCUIElement, in app: XCUIApplication) {
        XCTAssertTrue(element.waitForExistence(timeout: 10))
        var swipes = 0
        while !element.isHittable && swipes < 3 {
            app.swipeUp()
            swipes += 1
        }
        element.tap()
    }

    private func save(_ name: String) {
        RunLoop.current.run(until: Date().addingTimeInterval(0.4))
        let screenshot = XCUIScreen.main.screenshot()
        let attachment = XCTAttachment(screenshot: screenshot)
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
