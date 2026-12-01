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
private struct CopiedShare: @unchecked Sendable {
    var text: String?
    var pixelWidth = 0
    var pixelHeight = 0
    var byteCount = 0
}

private final class PasteBox: @unchecked Sendable {
    private let lock = NSLock()
    private var stored = CopiedShare()
    private var finished = false

    func finish(_ value: CopiedShare) {
        lock.lock()
        stored = value
        finished = true
        lock.unlock()
    }

    var isFinished: Bool {
        lock.lock()
        defer { lock.unlock() }
        return finished
    }

    var value: CopiedShare {
        lock.lock()
        defer { lock.unlock() }
        return stored
    }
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
        let pasted = copiedSharePayload(app, copy: copy!)
        let expected = expectedShareText(app)
        // Copy now places the PNG card on the pasteboard. The caption is the
        // share message, not that pasteboard string.
        XCTAssertGreaterThan(pasted.byteCount, 8_000, "Copy did not place the score card image")
        XCTAssertEqual(pasted.pixelWidth, 1080, "copied card width")
        XCTAssertEqual(pasted.pixelHeight, 1350, "copied card height")
        if let text = pasted.text, !text.isEmpty {
            XCTAssertEqual(text, expected)
            XCTAssertFalse(text.contains("http"))
            XCTAssertFalse(text.contains("#"))
            XCTAssertFalse(text.lowercased().contains("rank"))
            XCTAssertFalse(text.lowercased().contains("flappy"))
        }
        dismissShareSheet(app)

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

        for step in 0..<220 {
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
            let control = (savedClear || before.advice != "tap") ? coast : glide
            try advance(control, from: before, in: app)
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

    /// Waits until the guided step changes the plane, the score, or the run ends.
    /// A tap that does not land is sent again, so a missed hit cannot coast the plane into the ground.
    private func advance(
        _ control: XCUIElement,
        from before: (advice: String, y: Double, target: Double, score: Int),
        in app: XCUIApplication
    ) throws {
        for _ in 0..<3 {
            if control.isHittable {
                control.tap()
            } else if control.exists {
                control.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
            }
            let deadline = Date().addingTimeInterval(4)
            while Date() < deadline {
                if app.staticTexts["deathScore"].exists { return }
                let after = try flightState(app)
                if after.score != before.score || abs(after.y - before.y) > 0.05 {
                    return
                }
                RunLoop.current.run(until: Date().addingTimeInterval(0.05))
            }
        }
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

    /// This hooked run never claims a name, so the share text is the score on the death screen.
    private func expectedShareText(_ app: XCUIApplication) -> String {
        let label = app.staticTexts["deathScore"].label
        let score = Int(label.split(separator: " ").last.map(String.init) ?? "") ?? -1
        return "I scored \(score) in Paper Glide"
    }

    /// The runner reads the pasteboard after Copy.
    /// That read can block on the paste prompt, so it runs off the test thread while this thread taps Allow Paste.
    private func copiedSharePayload(_ app: XCUIApplication, copy: XCUIElement) -> CopiedShare {
        UIPasteboard.general.items = []
        let monitor = addUIInterruptionMonitor(withDescription: "Allow Paste") { alert in
            let buttons = alert.buttons.allElementsBoundByIndex
            print("paste prompt: \(alert.label) buttons=\(buttons.map(\.label))")
            for button in buttons {
                let label = button.label.lowercased()
                if label.contains("paste") || label == "allow" {
                    button.tap()
                    return true
                }
            }
            return false
        }
        defer { removeUIInterruptionMonitor(monitor) }
        if copy.isHittable {
            copy.tap()
        } else {
            copy.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        }
        let box = PasteBox()
        DispatchQueue.global(qos: .userInitiated).async {
            let deadline = Date().addingTimeInterval(15)
            var payload = CopiedShare()
            while Date() < deadline {
                payload = Self.readSharePasteboard()
                if payload.byteCount > 8_000 { break }
                Thread.sleep(forTimeInterval: 0.3)
            }
            box.finish(payload)
        }
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        let deadline = Date().addingTimeInterval(15)
        while Date() < deadline {
            if box.isFinished, box.value.byteCount > 8_000 { break }
            for host in [springboard, app] {
                for name in ["Allow Paste", "Paste"] where host.buttons[name].exists {
                    print("tapping \(name)")
                    host.buttons[name].tap()
                }
            }
            RunLoop.current.run(until: Date().addingTimeInterval(0.2))
        }
        return box.value
    }

    /// Copy can land as a PNG, a UIImage, or a file URL. The first read is often
    /// empty until the paste prompt is accepted, so the caller polls.
    private static func readSharePasteboard() -> CopiedShare {
        let board = UIPasteboard.general
        var payload = CopiedShare(text: board.string)
        if let image = board.image {
            payload.pixelWidth = Int(image.size.width * image.scale)
            payload.pixelHeight = Int(image.size.height * image.scale)
            payload.byteCount = image.pngData()?.count ?? payload.byteCount
        }
        let types = ["public.png", "public.jpeg", "public.image", "Apple PNG pasteboard type"]
        for type in types {
            guard let data = board.data(forPasteboardType: type), data.count > payload.byteCount else { continue }
            payload.byteCount = data.count
            if let image = UIImage(data: data) {
                payload.pixelWidth = Int(image.size.width * image.scale)
                payload.pixelHeight = Int(image.size.height * image.scale)
            }
        }
        let urls = board.urls ?? (board.url.map { [$0] } ?? [])
        for url in urls where url.isFileURL {
            guard let data = try? Data(contentsOf: url), data.count > payload.byteCount else { continue }
            payload.byteCount = data.count
            if let image = UIImage(data: data) {
                payload.pixelWidth = Int(image.size.width * image.scale)
                payload.pixelHeight = Int(image.size.height * image.scale)
            }
        }
        return payload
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
        let hint = NSPredicate(format: "label CONTAINS 'Glide' OR label CONTAINS 'score' OR label CONTAINS 'Share' OR label CONTAINS 'Image'")
        var nearby: [String] = []
        for host in shareHosts(app) {
            let matches = host.descendants(matching: .any).matching(hint).allElementsBoundByIndex
            for element in matches.prefix(8) {
                nearby.append(element.label)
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
        let screenshot = XCUIScreen.main.screenshot()
        let attachment = XCTAttachment(screenshot: screenshot)
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
