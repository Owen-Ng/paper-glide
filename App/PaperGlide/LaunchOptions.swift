import Foundation

/// Arguments used by the simulator screenshot tests. A normal launch ignores them.
enum LaunchOptions {
    #if DEBUG
    /// Test launches only. Release builds omit this; a shipped launch keeps the stored best and session.
    static var resetsStoredProgress: Bool {
        ProcessInfo.processInfo.arguments.contains("-paperGlideResetStore")
    }

    /// Debug launches only. After the active-session mark is saved, the process traps.
    /// The next launch reports that session as an unclean exit. Release builds omit this.
    static var forceCrash: Bool {
        ProcessInfo.processInfo.arguments.contains("-paperGlideForceCrash")
    }

    /// Shows the real queued leaderboard click counts for the UI test. Release builds omit this.
    static var analyticsReadout: Bool {
        ProcessInfo.processInfo.arguments.contains("-paperGlideAnalyticsReadout")
    }

    /// Fills the leaderboard with enough rows to scroll. Release builds omit this.
    static var leaderboardFixture: Bool {
        ProcessInfo.processInfo.arguments.contains("-paperGlideLeaderboardFixture")
    }
    #endif

    #if DEBUG
    /// When set, physics waits on the coach screen. The first tap ends the run
    /// at this score through `GameSession.endRun(withScore:)`. This is a test hook,
    /// not a simulated flight. Release builds omit it.
    static var scriptedEndScore: Int? {
        guard let raw = stringArgument("-paperGlideEndScore") else { return nil }
        return Int(raw)
    }

    /// Fixed window seed. Normal launches stay random. Release builds omit it.
    static var seed: UInt64? {
        guard let raw = stringArgument("-paperGlideSeed") else { return nil }
        return UInt64(raw)
    }

    /// When set, the free-running clock is paused. Each Glide tap applies one real
    /// flap and then advances the simulation by this many seconds. Coast advances
    /// the same simulation with no flap. Release builds omit it.
    static var guidedStride: Double? {
        guard let raw = stringArgument("-paperGlideGuidedStride"),
              let stride = Double(raw),
              stride > 0 else {
            return nil
        }
        return stride
    }

    /// Opens the death screen with a new best, the sync note, and the name prompt.
    /// The flag is compiled out of Release. UI tests pass `-paperGlideWorstCaseDeath`.
    static var forcesWorstCaseDeath: Bool {
        ProcessInfo.processInfo.arguments.contains("-paperGlideWorstCaseDeath")
    }

    /// This run's score for `forcesWorstCaseDeath`. Above zero so a reset store shows "New best!".
    static let worstCaseDeathScore = 4

    /// `success`, `failure`, or `offline`. UI tests use this instead of a network call.
    static var deleteStub: String? {
        stringArgument("-paperGlideDeleteStub")
    }

    /// UI test repro only. The share sheet still previews the card, but the shared item is the caption string.
    static var sharesCaptionInsteadOfCard: Bool {
        ProcessInfo.processInfo.arguments.contains("-paperGlideShareCaptionItem")
    }

    /// Seeds the local best after a store reset so the delete test can watch it clear.
    static var presetBest: Int? {
        guard let raw = stringArgument("-paperGlidePresetBest") else { return nil }
        return Int(raw)
    }

    private static func stringArgument(_ name: String) -> String? {
        let arguments = ProcessInfo.processInfo.arguments
        guard let flag = arguments.firstIndex(of: name) else { return nil }
        let valueIndex = arguments.index(after: flag)
        guard valueIndex < arguments.endIndex else { return nil }
        return arguments[valueIndex]
    }
    #endif
}
