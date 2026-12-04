import Foundation
import PaperGlideCore

@main
struct GenerateGoldenFixtures {
    static func main() throws {
        let argument = CommandLine.arguments.dropFirst().first ?? "fixtures/golden"
        let directory = URL(fileURLWithPath: argument, isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let files = [
            GoldenFixture.capture(name: "no-tap-fall", seed: 1, tapSteps: [], maxSteps: 400),
            GoldenFixture.capture(
                name: "fixed-taps",
                seed: 3,
                tapSteps: [12, 30, 48, 70, 96, 120, 150, 180, 210, 240],
                maxSteps: 360
            ),
            GoldenFixture.capturePilot(name: "pilot-ramp", seed: 11, stopScore: 6, maxSteps: 2400),
            rampCap()
        ]
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        for file in files {
            let url = directory.appendingPathComponent("\(file.name).json")
            let data = try encoder.encode(file)
            try data.write(to: url, options: .atomic)
            let score = file.steps.map(\.score).max() ?? 0
            let phase = file.steps.last?.phase ?? "?"
            print("\(file.name).json steps=\(file.steps.count) taps=\(file.tapSteps.count) maxScore=\(score) end=\(phase)")
        }
    }
}

/// Taps early enough that one flap's coast peaks near the next opening.
/// `GlidePilot` taps on every step below the opening and dies before the cap.
private func rampCap() -> GoldenFile {
    let config = GameConfig.standard
    let seed: UInt64 = 11
    let stopScore = 60
    let maxSteps = 20000
    let session = GameSession(config: config, storage: InMemoryGameStorage(), seed: seed)
    var taps: [Int] = []
    var index = 0
    while session.snapshot.phase == .playing, index < maxSteps, session.snapshot.score < stopScore {
        index += 1
        if shouldTap(session.snapshot, config: config) {
            taps.append(index)
            session.tap()
        }
        session.step(dt: config.physicsStep)
    }
    if session.snapshot.phase != .playing {
        let snap = session.snapshot
        let windows = snap.obstacles.map { obstacle in
            "id=\(obstacle.id) left=\(Int(obstacle.left)) gap=\(Int(obstacle.gapCenterY)) h=\(Int(obstacle.gapHeight))"
        }.joined(separator: " ")
        print("death y=\(Int(snap.plane.y)) vy=\(Int(snap.plane.velocityY)) \(windows)")
    }
    let reached = session.snapshot.score
    let phase = session.snapshot.phase
    print("ramp policy score=\(reached) phase=\(phase) taps=\(taps.count) steps=\(index)")
    guard reached >= stopScore else {
        fatalError("ramp-cap stopped at score \(reached), phase \(phase)")
    }
    return GoldenFixture.capture(
        name: "ramp-cap",
        seed: seed,
        tapSteps: taps,
        maxSteps: index
    )
}

/// Between windows, flap until one coast would peak on the next opening.
/// Inside a window, flap only while falling so the plane does not climb into the frame.
private func shouldTap(_ snap: GameSnapshot, config: GameConfig) -> Bool {
    let plane = snap.plane
    guard let window = snap.obstacles.first(where: { $0.trailingX > plane.trailingX - 5 }) else {
        return plane.velocityY < 0 && plane.y < config.planeStartY - 24
    }
    let scroll = max(snap.scrollSpeed, 1)
    let secondsToFrame = (window.left - plane.leadingX) / scroll
    let inFrame = plane.leadingX >= window.left - 4
    let coast = (config.flapVelocity * config.flapVelocity) / (2 * config.gravity)
    if inFrame || secondsToFrame < 0.28 {
        return plane.velocityY < 0 && plane.y < window.gapCenterY - min(coast - 16, 64)
    }
    return plane.y < window.gapCenterY - coast
}
