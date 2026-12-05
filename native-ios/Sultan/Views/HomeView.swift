import SwiftUI

struct TopBar: View {
    @EnvironmentObject var store: AppStore
    var body: some View {
        HStack(spacing: 10) {
            // Request #2: language toggle at the top of the home screen
            LangButton()
            Spacer()
            HStack(spacing: 8) {
                Image("StoreLogo").resizable().scaledToFill().frame(width: 38, height: 38).clipShape(Circle())
                VStack(alignment: .leading, spacing: 0) {
                    Text(store.settings.storeName).font(.system(size: 16, weight: .heavy)).foregroundColor(T.fg)
                    Text(store.settings.tagline).font(.system(size: 11)).foregroundColor(T.muted).lineLimit(1)
                }
            }
            .onTapGesture { store.goHome() }
            Spacer()
            Button { store.open(.notifications) } label: {
                ZStack(alignment: .topTrailing) {
                    Image(systemName: "bell").font(.system(size: 18, weight: .semibold)).frame(width: 40, height: 40)
                        .background(T.surface).clipShape(Circle()).overlay(Circle().stroke(T.line))
                    if store.unreadNotifs > 0 {
                        Text("\(store.unreadNotifs)").font(.system(size: 10, weight: .heavy)).foregroundColor(.white)
                            .padding(.horizontal, 5).background(T.pinkText).clipShape(Capsule())
                    }
                }
            }.foregroundColor(T.fg)
        }
        .padding(.horizontal, 16).padding(.top, 6)
    }
}

struct LangButton: View {
    @EnvironmentObject var store: AppStore
    @State private var show = false
    var body: some View {
        Button { show = true } label: {
            HStack(spacing: 4) {
                Image(systemName: "globe").font(.system(size: 16, weight: .semibold))
                Text(store.lang == "en" ? "EN" : store.lang == "ku" ? "KU" : "ع").font(.system(size: 13, weight: .heavy))
            }
            .foregroundColor(T.pinkText)
            .padding(.horizontal, 10).frame(height: 40)
            .background(T.surface).clipShape(Capsule()).overlay(Capsule().stroke(T.line))
        }
        .confirmationDialog(store.tr("language"), isPresented: $show, titleVisibility: .visible) {
            Button("العربية") { store.lang = "ar" }
            Button("کوردی") { store.lang = "ku" }
            Button("English") { store.lang = "en" }
            Button(store.tr("cancel"), role: .cancel) {}
        }
    }
}

struct SearchField: View {
    @EnvironmentObject var store: AppStore
    @Binding var text: String
    var onSubmit: () -> Void = {}
    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass").foregroundColor(T.muted)
            TextField(store.tr("search"), text: $text).submitLabel(.search).onSubmit(onSubmit)
            if !text.isEmpty { Button { text = "" } label: { Image(systemName: "xmark.circle.fill").foregroundColor(T.muted) } }
        }
        .padding(.horizontal, 14).frame(height: 46)
        .background(T.surface).clipShape(Capsule()).overlay(Capsule().stroke(T.line))
        .padding(.horizontal, 16)
    }
}

struct HomeView: View {
    @EnvironmentObject var store: AppStore
    @State private var q = ""

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                TopBar()
                SearchField(text: $q) { if !q.trimmingCharacters(in: .whitespaces).isEmpty { store.open(.search(q)) } }

                if !q.trimmingCharacters(in: .whitespaces).isEmpty {
                    let res = store.search(q)
                    Text("\(store.tr("resultsFor")) «\(q)» · \(res.count)").font(.system(size: 16, weight: .bold)).padding(.horizontal, 16)
                    if res.isEmpty { EmptyState(icon: "magnifyingglass", title: store.tr("noResults"), text: store.tr("tryOther")) }
                    else { ProductGrid(items: Array(res.prefix(40))).padding(.horizontal, 16) }
                } else {
                    if store.F("banners") { BannerCarousel() }
                    // Request #6: two fixed rows, no sideways scrolling
                    SectionsGrid()
                    // Request #4: no Reels block on Home (reels live only in the tab bar)
                    if store.F("brands") { BrandsRow() }
                    if store.F("best"), !store.bestList.isEmpty {
                        BlockHeader(title: store.tr("best") + " ⭐") { store.open(.special("best")) }
                        ProductGrid(items: Array(store.bestList.prefix(8))).padding(.horizontal, 16)
                    }
                    if store.F("offers"), !store.offers.isEmpty {
                        BlockHeader(title: store.tr("offers")) { store.open(.special("offers")) }
                        ProductGrid(items: Array(store.offers.prefix(8))).padding(.horizontal, 16)
                    }
                    if store.F("trend"), !store.trends.isEmpty {
                        BlockHeader(title: store.tr("trend") + " 🔥")
                        ProductGrid(items: store.trends).padding(.horizontal, 16)
                    }
                    if !store.dbReady {
                        HStack { Spacer(); ProgressView().tint(T.pinkText); Spacer() }.padding(40)
                    }
                }
            }
            .padding(.bottom, 20)
        }
        .background(T.bg)
        .navigationBarHidden(true)
        .refreshable {}
    }
}

struct BannerCarousel: View {
    @EnvironmentObject var store: AppStore
    @State private var idx = 0
    let timer = Timer.publish(every: 4.5, on: .main, in: .common).autoconnect()

    var slides: [Banner] { store.banners.filter(\.active).sorted { $0.order < $1.order } }

    var body: some View {
        let s = slides
        if !s.isEmpty {
            TabView(selection: $idx) {
                ForEach(Array(s.enumerated()), id: \.offset) { i, b in
                    Button { act(b.act) } label: {
                        ZStack(alignment: .bottomLeading) {
                            if !b.img.isEmpty { RemoteImage(url: b.img) } else {
                                LinearGradient(colors: [T.rose, T.plum], startPoint: .topLeading, endPoint: .bottomTrailing)
                            }
                            LinearGradient(colors: [.clear, .black.opacity(0.45)], startPoint: .center, endPoint: .bottom)
                            VStack(alignment: .leading, spacing: 4) {
                                if !b.eyebrow.isEmpty { Text(b.eyebrow).font(.system(size: 12, weight: .bold)).foregroundColor(.white.opacity(0.9)) }
                                if !b.title.isEmpty { Text(b.title).font(.system(size: 20, weight: .heavy)).foregroundColor(.white) }
                                if !b.btn.isEmpty {
                                    Text(b.btn).font(.system(size: 13, weight: .bold)).padding(.horizontal, 14).padding(.vertical, 7)
                                        .background(.white).foregroundColor(T.pinkText).clipShape(Capsule())
                                }
                            }.padding(16)
                        }
                        .clipShape(RoundedRectangle(cornerRadius: T.rLg, style: .continuous))
                        .padding(.horizontal, 16)
                    }
                    .buttonStyle(.plain)
                    .tag(i)
                }
            }
            .tabViewStyle(.page(indexDisplayMode: .automatic))
            .frame(height: 180)
            .onReceive(timer) { _ in withAnimation { idx = s.isEmpty ? 0 : (idx + 1) % s.count } }
        }
    }

    private func act(_ a: String) {
        switch a {
        case "offers", "best", "new", "all": store.open(.special(a))
        case "", "wheel": break
        default:
            if a.hasPrefix("http"), let u = URL(string: a) { UIApplication.shared.open(u) }
            else if a.hasPrefix("sec:") { store.open(.section(String(a.dropFirst(4)))) }
            else if sectionFor(a) != nil { store.open(.section(a)) }
            else if store.byId(a) != nil { store.open(.product(a)) }
        }
    }
}

struct BrandsRow: View {
    @EnvironmentObject var store: AppStore
    var body: some View {
        let b = store.brands()
        if b.count >= 2 {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text(store.tr("brands")).font(.system(size: 18, weight: .heavy))
                    Spacer()
                    Button { store.open(.brands) } label: {
                        Text("\(store.tr("allBrands")) (\(b.count))").font(.system(size: 13, weight: .semibold)).foregroundColor(T.pinkText)
                    }
                }.padding(.horizontal, 16)
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 12) {
                        ForEach(b, id: \.name) { x in BrandBubble(name: x.name, color: x.color, count: nil) }
                    }.padding(.horizontal, 16)
                }
            }
        }
    }
}

struct BrandBubble: View {
    @EnvironmentObject var store: AppStore
    let name: String, color: String
    let count: Int?
    var body: some View {
        Button { store.open(.brand(name)) } label: {
            VStack(spacing: 5) {
                ZStack {
                    Circle().fill(Color(hex: color).opacity(0.15))
                    let lg = store.brandLogo(name)
                    if !lg.isEmpty { RemoteImage(url: lg, fallbackText: name, fallbackColor: color, contentMode: .fit).clipShape(Circle()).padding(4) }
                    else { Text(String(name.split(separator: " ").first ?? "")).font(.system(size: 12, weight: .heavy)).foregroundColor(Color(hex: color)) }
                }
                .frame(width: 64, height: 64)
                .overlay(Circle().stroke(T.line))
                Text(name).font(.system(size: 11.5, weight: .semibold)).foregroundColor(T.fg).lineLimit(1).frame(maxWidth: 72)
                if let count { Text("\(count) \(store.tr("productsWord"))").font(.system(size: 10.5)).foregroundColor(T.muted) }
            }
        }.buttonStyle(.plain)
    }
}
