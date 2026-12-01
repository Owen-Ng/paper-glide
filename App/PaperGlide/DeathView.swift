import PaperGlideCore
import SwiftUI
#if DEBUG
import UIKit
import UniformTypeIdentifiers
#endif

struct DeathView: View {
    @ObservedObject var model: AppModel
    @ObservedObject var cloud: CloudModel
    @State private var draft = ""
    @State private var cardCache = ShareCardCache()
    #if DEBUG
    @State private var copiedCard = ""
    @State private var clearedPasteboard = false
    #endif

    /// Rebuilt whenever the run score or the claimed name changes, so a name
    /// saved on this screen is what the card and its caption use.
    private var shareCopy: ShareCardCopy {
        ShareCard.copy(score: model.score, username: cloud.snapshot.username)
    }

    var body: some View {
        GeometryReader { geo in
            let tight = geo.size.height < 700
            shareCardProbe(ZStack {
                LinearGradient(
                    stops: [
                        .init(color: AppTheme.paper.opacity(0.22), location: 0),
                        .init(color: AppTheme.paper.opacity(0.34), location: 0.22),
                        .init(color: AppTheme.paper.opacity(0.90), location: 0.42),
                        .init(color: AppTheme.paper.opacity(1), location: 1)
                    ],
                    startPoint: .top,
                    endPoint: .bottom
                )
                .ignoresSafeArea()

                VStack(spacing: tight ? 10 : 16) {
                    scoreBlock(tight: tight)
                        .fixedSize(horizontal: false, vertical: true)
                    actionCluster(tight: tight)
                        .fixedSize(horizontal: false, vertical: true)
                    ScrollView {
                        VStack(spacing: tight ? 10 : 16) {
                            if let note = cloud.deathNote {
                                Text(note)
                                    .font(.system(.footnote, design: .rounded))
                                    .foregroundStyle(AppTheme.ink.opacity(0.7))
                                    .multilineTextAlignment(.center)
                                    .frame(maxWidth: .infinity)
                                    .accessibilityIdentifier("deathSyncNote")
                            }
                            if cloud.snapshot.deathPromptVisible {
                                NamePromptCard(
                                    draft: $draft,
                                    error: cloud.snapshot.nameError,
                                    showsLater: true,
                                    onSave: { Task { await cloud.claim(draft) } },
                                    onLater: cloud.dismissDeath
                                )
                                .padding(.horizontal, 32)
                            }
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.bottom, 8)
                    }
                    .frame(maxHeight: .infinity)
                }
                .padding(.horizontal, 16)
                .padding(.vertical, tight ? 8 : 16)
                .frame(width: geo.size.width, height: geo.size.height, alignment: .top)
            })
        }
    }

    private func shareCardProbe<Content: View>(_ content: Content) -> some View {
        #if DEBUG
        content
            .overlay(alignment: .topLeading) {
                copiedCardReader
            }
            .onAppear {
                if !clearedPasteboard {
                    UIPasteboard.general.items = []
                    clearedPasteboard = true
                }
            }
        #else
        content
        #endif
    }

    #if DEBUG
    /// Reads the card the share sheet's Copy action placed. The UI test cannot
    /// see that pasteboard from its own process.
    private var copiedCardReader: some View {
        ZStack(alignment: .topLeading) {
            Button("Read copied card") {
                Task { await readCopiedCard() }
            }
            .font(.system(size: 1))
            .frame(width: 44, height: 44)
            .opacity(0.02)
            .accessibilityIdentifier("readCopiedCard")
            Text(copiedCard)
                .font(.system(size: 1))
                .frame(width: 4, height: 4)
                .opacity(0.01)
                .accessibilityIdentifier("copiedCardResult")
                .accessibilityLabel(copiedCard)
                .allowsHitTesting(false)
        }
    }

    @MainActor
    private func readCopiedCard() async {
        let deadline = Date().addingTimeInterval(8)
        while Date() < deadline {
            if let payload = await CopiedCardRead.current() {
                copiedCard = payload
                return
            }
            try? await Task.sleep(nanoseconds: 300_000_000)
        }
        copiedCard = "bytes=0;w=0;h=0;text="
    }
    #endif

    private func scoreBlock(tight: Bool) -> some View {
        VStack(spacing: tight ? 8 : 16) {
            Text("The glide is over")
                .font(.system(tight ? .title : .largeTitle, design: .rounded).weight(.semibold))
                .foregroundStyle(AppTheme.ink)
                .multilineTextAlignment(.center)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            Text("\(model.score)")
                .font(.system(size: tight ? 52 : 64, weight: .semibold, design: .rounded))
                .foregroundStyle(AppTheme.ink)
                .accessibilityIdentifier("deathScore")
                .accessibilityLabel("Score \(model.score)")
            if model.isNewBest {
                Text("New best!")
                    .font(.system(.title2, design: .rounded).weight(.bold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 16)
                    .padding(.vertical, tight ? 4 : 6)
                    .background(AppTheme.coral, in: Capsule())
                    .accessibilityIdentifier("newBestLabel")
            }
            Text("Best \(model.bestScore)")
                .font(.system(.title3, design: .rounded))
                .foregroundStyle(AppTheme.ink.opacity(0.8))
                .accessibilityIdentifier("bestScoreLabel")
                .accessibilityLabel("Best score \(model.bestScore)")
        }
    }

    private func actionCluster(tight: Bool) -> some View {
        VStack(spacing: 12) {
            Button(action: model.startRun) {
                Text("Retry")
                    .font(.system(.title3, design: .rounded).weight(.semibold))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, tight ? 2 : 6)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            .accessibilityIdentifier("retryButton")

            shareControl(tight: tight)

            Button(action: model.showHome) {
                Text("Home")
                    .font(.system(.title3, design: .rounded).weight(.semibold))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, tight ? 2 : 6)
            }
            .buttonStyle(.bordered)
            .controlSize(.large)
            .accessibilityIdentifier("homeButton")

            Button("Leaderboard", action: model.showLeaderboard)
                .buttonStyle(.bordered)
                .font(.system(.body, design: .rounded))
                .accessibilityIdentifier("deathLeaderboardButton")
        }
        .padding(.horizontal, tight ? 24 : 48)
    }

    private func shareLabel(tight: Bool) -> some View {
        Text("Share")
            .font(.system(.title3, design: .rounded).weight(.semibold))
            .frame(maxWidth: .infinity)
            .padding(.vertical, tight ? 2 : 6)
    }

    @ViewBuilder
    private func shareControl(tight: Bool) -> some View {
        let copy = shareCopy
        let rendered = cardCache.card(for: copy)
        let offer = ShareCard.offer(
            score: model.score,
            username: cloud.snapshot.username,
            renderedPNG: rendered?.png
        )
        if case .card(let png, let caption) = offer {
            let card = ScoreCardPNG(png: png)
            ShareLink(
                item: card,
                subject: Text(copy.subject),
                message: Text(caption),
                preview: SharePreview(copy.subject, image: card)
            ) {
                shareLabel(tight: tight)
            }
            .buttonStyle(.bordered)
            .controlSize(.large)
            .accessibilityIdentifier("shareButton")
            .id(caption)
        } else {
            let caption = copy.caption
            ShareLink(item: caption, subject: Text(copy.subject)) {
                shareLabel(tight: tight)
            }
            .buttonStyle(.bordered)
            .controlSize(.large)
            .accessibilityIdentifier("shareButton")
            .id(caption)
        }
    }
}

#if DEBUG
private enum CopiedCardRead {
    static func current() async -> String? {
        let board = UIPasteboard.general
        if let png = immediatePNG(board), let line = describe(png, text: board.string) {
            return line
        }
        for provider in board.itemProviders {
            if let png = await loadPNG(provider), let line = describe(png, text: board.string) {
                return line
            }
        }
        return nil
    }

    private static func immediatePNG(_ board: UIPasteboard) -> Data? {
        if let data = board.data(forPasteboardType: UTType.png.identifier), !data.isEmpty {
            return data
        }
        if let data = board.data(forPasteboardType: "public.png"), !data.isEmpty {
            return data
        }
        return board.image?.pngData()
    }

    private static func loadPNG(_ provider: NSItemProvider) async -> Data? {
        let type = UTType.png.identifier
        if provider.hasItemConformingToTypeIdentifier(type) {
            return await withCheckedContinuation { continuation in
                provider.loadDataRepresentation(forTypeIdentifier: type) { data, _ in
                    continuation.resume(returning: data)
                }
            }
        }
        if provider.canLoadObject(ofClass: UIImage.self) {
            return await withCheckedContinuation { continuation in
                provider.loadObject(ofClass: UIImage.self) { object, _ in
                    continuation.resume(returning: (object as? UIImage)?.pngData())
                }
            }
        }
        return nil
    }

    private static func describe(_ png: Data, text: String?) -> String? {
        guard png.count > 8_000, let image = UIImage(data: png) else { return nil }
        let width = Int(image.size.width * image.scale)
        let height = Int(image.size.height * image.scale)
        let caption = (text ?? "").replacingOccurrences(of: ";", with: " ")
        return "bytes=\(png.count);w=\(width);h=\(height);text=\(caption)"
    }
}
#endif

/// Holds the last card so the death screen does not redraw it on every frame.
private final class ShareCardCache {
    private var key: String?
    private var rendered: RenderedShareCard?

    func card(for copy: ShareCardCopy) -> RenderedShareCard? {
        let key = "\(copy.scoreText)\u{1f}\(copy.scoredLine)"
        if self.key == key { return rendered }
        rendered = ShareCardRenderer.render(copy)
        self.key = key
        return rendered
    }
}
