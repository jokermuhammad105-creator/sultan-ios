import SwiftUI
import AVKit

struct ProductView: View {
    @EnvironmentObject var store: AppStore
    @Environment(\.dismiss) var dismiss
    let id: String
    @State private var page = 0
    @State private var stars = 0
    @State private var reviewText = ""
    @State private var showVideo = false

    var body: some View {
        if let p = store.byId(id) {
            content(p)
        } else {
            VStack { ProgressView().tint(T.pinkText) }.frame(maxWidth: .infinity, maxHeight: .infinity).background(T.bg)
        }
    }

    private func content(_ p: Product) -> some View {
        let imgs = p.allImages
        let revs = (store.reviews[p.id] ?? []).sorted { $0.at > $1.at }
        let sum = store.productSum(p)
        return ZStack(alignment: .bottom) {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    ZStack(alignment: .topLeading) {
                        if imgs.count > 1 {
                            TabView(selection: $page) {
                                ForEach(Array(imgs.enumerated()), id: \.offset) { i, u in RemoteImage(url: u, contentMode: .fit).tag(i) }
                            }.tabViewStyle(.page)
                        } else {
                            ProductImage(p: p)
                        }
                        HStack {
                            FloatingBack(title: store.tr("back")) { dismiss() }
                            Spacer()
                            Button { store.toggleFav(p.id) } label: {
                                Image(systemName: store.favs.contains(p.id) ? "heart.fill" : "heart").foregroundColor(T.pinkText)
                                    .frame(width: 42, height: 42).background(.ultraThinMaterial).clipShape(Circle())
                            }
                            ShareLink(item: URL(string: "https://sultan-cosmetics-756ce.web.app/?p=\(p.id)")!) {
                                Image(systemName: "square.and.arrow.up").foregroundColor(T.fg)
                                    .frame(width: 42, height: 42).background(.ultraThinMaterial).clipShape(Circle())
                            }
                        }.padding(12)
                        if p.discountPct > 0 {
                            Text("-\(p.discountPct)٪").font(.system(size: 13, weight: .heavy)).padding(.horizontal, 9).padding(.vertical, 4)
                                .background(T.pinkText).foregroundColor(.white).clipShape(Capsule())
                                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading).padding(14)
                        }
                    }
                    .frame(height: 360)
                    .background(T.surface)
                    .clipShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
                    .padding(.horizontal, 12)

                    if VideoRef.parse(p.video) != nil {
                        Button { openVideo(p) } label: { Label(store.tr("watchVideo"), systemImage: "play.fill") }
                            .buttonStyle(PillButton(filled: false)).padding(.horizontal, 16)
                    }

                    VStack(alignment: .leading, spacing: 4) {
                        Text(p.brand).font(.system(size: 13)).foregroundColor(T.muted)
                        Text(p.name).font(.system(size: 22, weight: .heavy)).foregroundColor(T.fg)
                        if let r = store.ratingOf(p.id) {
                            Text(String(repeating: "★", count: Int(r.avg.rounded())) + " " + String(format: "%.1f", r.avg) + " (\(r.n))")
                                .font(.system(size: 14)).foregroundColor(Color(hex: "#E8A400"))
                        }
                        Text(p.stock <= 0 ? store.tr("soldOut") : p.stock <= 3 ? store.tr("onlyLeft") + " \(p.stock)" : store.tr("inStock"))
                            .font(.system(size: 13, weight: .semibold)).foregroundColor(p.stock <= 3 ? T.danger : T.ok)
                    }.padding(.horizontal, 16)

                    VStack(alignment: .leading, spacing: 6) {
                        Text(p.isBundle ? store.tr("orderBundle") : store.tr("pickQty")).font(.system(size: 17, weight: .heavy))
                        ForEach(p.sellUnits, id: \.self) { u in UnitRow(p: p, u: u, big: true); Divider() }
                        if sum > 0 {
                            HStack { Text(store.tr("inCartFromThis")); Spacer(); Text(store.money(sum)).bold().monospacedDigit() }
                                .font(.system(size: 14)).foregroundColor(T.pinkText)
                        }
                    }.panel().padding(.horizontal, 16)

                    if p.isBundle && !p.bundleItems.isEmpty {
                        VStack(alignment: .leading, spacing: 6) {
                            Text(store.tr("inBundle")).font(.system(size: 17, weight: .heavy))
                            ForEach(p.bundleItems, id: \.self) { Text("• " + $0).font(.system(size: 14)) }
                        }.frame(maxWidth: .infinity, alignment: .leading).panel().padding(.horizontal, 16)
                    }
                    if !p.desc.isEmpty {
                        VStack(alignment: .leading, spacing: 8) {
                            Text(store.tr("about")).font(.system(size: 17, weight: .heavy))
                            Text(p.desc).font(.system(size: 14))
                            if !p.tags.isEmpty {
                                ScrollView(.horizontal, showsIndicators: false) {
                                    HStack { ForEach(p.tags, id: \.self) { Text($0).font(.system(size: 12)).padding(.horizontal, 10).padding(.vertical, 5).background(T.soft).clipShape(Capsule()) } }
                                }
                            }
                        }.frame(maxWidth: .infinity, alignment: .leading).panel().padding(.horizontal, 16)
                    }
                    if !store.settings.whatsapp.isEmpty {
                        Button {
                            if let u = waURL(store.settings.whatsapp, "مرحبا، أريد أسأل عن: \(p.name)") { UIApplication.shared.open(u) }
                        } label: { Label(store.tr("askWhatsapp"), systemImage: "message.fill") }
                            .buttonStyle(PillButton(filled: false)).padding(.horizontal, 16)
                    }

                    // Reviews
                    VStack(alignment: .leading, spacing: 10) {
                        Text(store.tr("reviews")).font(.system(size: 17, weight: .heavy))
                        HStack {
                            ForEach(1...5, id: \.self) { i in
                                Button { stars = i } label: {
                                    Image(systemName: i <= stars ? "star.fill" : "star").font(.system(size: 26)).foregroundColor(Color(hex: "#E8A400"))
                                }
                            }
                        }
                        TextField(store.tr("yourOpinion"), text: $reviewText, axis: .vertical)
                            .lineLimit(2...4).padding(10).background(T.bg).clipShape(RoundedRectangle(cornerRadius: T.rSm))
                        Button(store.tr("postReview")) {
                            guard stars > 0 else { store.show(store.tr("pickStars")); return }
                            Task { await store.submitReview(p, stars: stars, text: reviewText) }
                        }.buttonStyle(PillButton())
                        if revs.isEmpty { Text(store.tr("noReviews")).foregroundColor(T.muted).font(.system(size: 13)) }
                        ForEach(Array(revs.enumerated()), id: \.offset) { _, r in
                            VStack(alignment: .leading, spacing: 3) {
                                HStack { Text(r.name.isEmpty ? store.tr("customer") : r.name).bold(); Spacer(); Text(String(repeating: "★", count: r.stars)).foregroundColor(Color(hex: "#E8A400")) }
                                if !r.text.isEmpty { Text(r.text) }
                            }.font(.system(size: 14)).padding(.vertical, 4)
                            Divider()
                        }
                    }.panel().padding(.horizontal, 16)

                    Color.clear.frame(height: 90)
                }
            }

            // sticky buy bar
            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 0) {
                    Text(store.tr("inCart")).font(.system(size: 11)).foregroundColor(T.muted)
                    Text(store.money(sum)).font(.system(size: 16, weight: .heavy)).monospacedDigit()
                }
                Button { store.inc(p, p.sellUnits[0]) } label: { Label(store.tr("addToCart"), systemImage: "bag.fill") }
                    .buttonStyle(PillButton()).disabled(p.stock < p.pcsIn(p.sellUnits[0]))
                Button { store.tab = .cart } label: {
                    Image(systemName: "bag").frame(width: 46, height: 46).background(T.soft).clipShape(Circle()).foregroundColor(T.pinkText)
                }
            }
            .padding(12).background(.ultraThinMaterial).clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
            .padding(.horizontal, 12).padding(.bottom, 4)
        }
        .background(T.bg)
        .navigationBarHidden(true)
        .onAppear {
            if let mine = store.reviews[p.id]?.first(where: { $0.uid == store.uid }) { stars = mine.stars; reviewText = mine.text }
        }
        .sheet(isPresented: $showVideo) {
            if case .some(.file(let u)) = VideoRef.parse(p.video) { VideoPlayer(player: AVPlayer(url: u)).ignoresSafeArea() }
        }
    }

    private func openVideo(_ p: Product) {
        switch VideoRef.parse(p.video) {
        case .some(.file): showVideo = true
        case .some(.external(let u)): UIApplication.shared.open(u)
        case .none: break
        }
    }
}
