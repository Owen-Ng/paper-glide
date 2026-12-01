import PaperGlideCore
import SwiftUI

struct DeathView: View {
    @ObservedObject var model: AppModel
    @ObservedObject var cloud: CloudModel
    @State private var draft = ""
    @State private var cardCache = ShareCardCache()
    #if DEBUG
    @State private var copiedCard = ""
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
        #else
        content
        #endif
    }

    #if DEBUG
    /// Publishes the PNG handed to the share sheet. The system pasteboard does
    /// not return that image to the test process, or back to the app, on current iOS.
    private var copiedCardReader: some View {
        ZStack(alignment: .topLeading) {
            Button("Read copied card") {
                readCopiedCard()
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

    private func readCopiedCard() {
        copiedCard = ShareCardOfferLog.payload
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
/// The PNG and caption passed into the system share sheet.
enum ShareCardOfferLog {
    private static var png = Data()
    private static var caption = ""

    static func remember(png: Data, caption: String) {
        self.png = png
        self.caption = caption
        guard let folder = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first else { return }
        let url = folder.appendingPathComponent("paper-glide-share-card.txt")
        try? payload.write(to: url, atomically: true, encoding: .utf8)
    }

    static var payload: String {
        let size = pngSize(png)
        let text = caption.replacingOccurrences(of: ";", with: " ")
        return "bytes=\(png.count);w=\(size?.0 ?? 0);h=\(size?.1 ?? 0);text=\(text)"
    }

    /// IHDR width and height. A rendered card is 1080 by 1350.
    private static func pngSize(_ data: Data) -> (Int, Int)? {
        guard data.count >= 24 else { return nil }
        let bytes = [UInt8](data)
        func word(_ offset: Int) -> Int {
            (Int(bytes[offset]) << 24) | (Int(bytes[offset + 1]) << 16) | (Int(bytes[offset + 2]) << 8) | Int(bytes[offset + 3])
        }
        return (word(16), word(20))
    }
}
#endif

/// Holds the last card so the death screen does not redraw it on every frame.
private final class ShareCardCache {
    private var key: String?
    private var rendered: RenderedShareCard?

    func card(for copy: ShareCardCopy) -> RenderedShareCard? {
        let key = "\(copy.scoreText)\u{1f}\(copy.scoredLine)"
        if self.key != key {
            rendered = ShareCardRenderer.render(copy)
            self.key = key
        }
        #if DEBUG
        if let png = rendered?.png {
            ShareCardOfferLog.remember(png: png, caption: copy.caption)
        }
        #endif
        return rendered
    }
}
