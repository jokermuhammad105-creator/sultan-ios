import SwiftUI
import AVKit

/// Full-screen vertical reels (the only place reels appear — request #4).
struct ReelsView: View {
    @EnvironmentObject var store: AppStore
    @State private var idx = 0
    @State private var muted = true

    var body: some View {
        let list = store.reels
        GeometryReader { g in
            ZStack {
                Color.black.ignoresSafeArea()
                if list.isEmpty {
                    VStack(spacing: 10) {
                        Image(systemName: "play.rectangle").font(.system(size: 44)).foregroundColor(.white.opacity(0.7))
                        Text(store.tr("noReels")).foregroundColor(.white.opacity(0.8))
                    }
                } else {
                    // rotated TabView = vertical paging on iOS 16
                    TabView(selection: $idx) {
                        ForEach(Array(list.enumerated()), id: \.element.id) { i, p in
                            ReelSlide(p: p, active: i == idx, muted: $muted)
                                .frame(width: g.size.width, height: g.size.height)
                                .rotationEffect(.degrees(-90))
                                .tag(i)
                        }
                    }
                    .frame(width: g.size.height, height: g.size.width)
                    .rotationEffect(.degrees(90), anchor: .topLeading)
                    .offset(x: g.size.width)
                    .tabViewStyle(.page(indexDisplayMode: .never))
                }
            }
        }
        .ignoresSafeArea()
        .environment(\.layoutDirection, .leftToRight)
    }
}

struct ReelSlide: View {
    @EnvironmentObject var store: AppStore
    let p: Product
    let active: Bool
    @Binding var muted: Bool
    @State private var player: AVPlayer?

    var body: some View {
        ZStack(alignment: .bottom) {
            switch VideoRef.parse(p.video) {
            case .some(.file(let u)):
                VideoLayer(player: player)
                    .onAppear { if player == nil { player = AVPlayer(url: u); loop() }; sync() }
                    .onChange(of: active) { _ in sync() }
                    .onChange(of: muted) { _ in player?.isMuted = muted }
                    .onDisappear { player?.pause() }
                    .onTapGesture { muted.toggle() }
            case .some(.external(let u)):
                ZStack {
                    ProductImage(p: p).blur(radius: 18).opacity(0.6)
                    Button { UIApplication.shared.open(u) } label: {
                        Label(store.tr("watchVideo"), systemImage: "play.fill").font(.system(size: 17, weight: .bold))
                            .padding(.horizontal, 22).padding(.vertical, 14).background(.white).foregroundColor(.black).clipShape(Capsule())
                    }
                }
            case .none:
                ProductImage(p: p)
            }

            LinearGradient(colors: [.clear, .black.opacity(0.75)], startPoint: .center, endPoint: .bottom).allowsHitTesting(false)

            VStack(alignment: .trailing, spacing: 12) {
                HStack(alignment: .bottom) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(p.brand).font(.system(size: 13)).foregroundColor(.white.opacity(0.8))
                        Text(p.name).font(.system(size: 18, weight: .heavy)).foregroundColor(.white).lineLimit(2)
                        Text(store.money(p.priceOf(p.sellUnits[0])) + " · " + store.tr(p.sellUnits[0].nameKey))
                            .font(.system(size: 15, weight: .bold)).foregroundColor(T.rose)
                        HStack(spacing: 8) {
                            Button { store.inc(p, p.sellUnits[0]) } label: { Label(store.tr("addToCart"), systemImage: "bag.fill") }
                                .font(.system(size: 14, weight: .bold)).padding(.horizontal, 16).padding(.vertical, 10)
                                .background(T.plum).foregroundColor(T.onPlum).clipShape(Capsule())
                                .disabled(p.stock < p.pcsIn(p.sellUnits[0]))
                            Button { store.tab = .home; store.homePath = [.product(p.id)] } label: { Text(store.tr("viewProduct")) }
                                .font(.system(size: 14, weight: .bold)).padding(.horizontal, 16).padding(.vertical, 10)
                                .background(Color.white.opacity(0.2)).foregroundColor(.white).clipShape(Capsule())
                        }
                    }
                    Spacer()
                    VStack(spacing: 18) {
                        Button { store.toggleFav(p.id) } label: {
                            Image(systemName: store.favs.contains(p.id) ? "heart.fill" : "heart").font(.system(size: 28))
                                .foregroundColor(store.favs.contains(p.id) ? T.plum : .white)
                        }
                        ShareLink(item: URL(string: "https://sultan-cosmetics-756ce.web.app/?p=\(p.id)")!) {
                            Image(systemName: "arrowshape.turn.up.right.fill").font(.system(size: 26)).foregroundColor(.white)
                        }
                        Button { muted.toggle() } label: {
                            Image(systemName: muted ? "speaker.slash.fill" : "speaker.wave.2.fill").font(.system(size: 22)).foregroundColor(.white)
                        }
                    }
                }
            }
            .padding(.horizontal, 16).padding(.bottom, 110)
            .environment(\.layoutDirection, store.isRTL ? .rightToLeft : .leftToRight)
        }
        .clipped()
    }

    private func sync() {
        player?.isMuted = muted
        if active { player?.play() } else { player?.pause() }
    }
    private func loop() {
        NotificationCenter.default.addObserver(forName: .AVPlayerItemDidPlayToEndTime, object: player?.currentItem, queue: .main) { _ in
            player?.seek(to: .zero); player?.play()
        }
    }
}

struct VideoLayer: UIViewRepresentable {
    let player: AVPlayer?
    func makeUIView(context: Context) -> PlayerView { let v = PlayerView(); v.backgroundColor = .black; return v }
    func updateUIView(_ v: PlayerView, context: Context) { v.playerLayer.player = player; v.playerLayer.videoGravity = .resizeAspectFill }
    final class PlayerView: UIView {
        override class var layerClass: AnyClass { AVPlayerLayer.self }
        var playerLayer: AVPlayerLayer { layer as! AVPlayerLayer }
    }
}
