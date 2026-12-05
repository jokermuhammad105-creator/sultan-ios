import SwiftUI
import WebKit

struct RootView: View {
    @EnvironmentObject var store: AppStore
    @State private var splash = true

    var body: some View {
        ZStack(alignment: .bottom) {
            T.bg.ignoresSafeArea()
            Group {
                switch store.tab {
                case .home:
                    NavigationStack(path: $store.homePath) { HomeView().routes() }
                case .cats:
                    NavigationStack(path: $store.catsPath) { CategoriesView().routes() }
                case .reels:
                    ReelsView()
                case .cart:
                    NavigationStack(path: $store.cartPath) { CartView().routes() }
                case .account:
                    NavigationStack(path: $store.accountPath) { AccountView().routes() }
                }
            }
            .safeAreaInset(edge: .bottom) { Color.clear.frame(height: 72) }

            TabBar()

            if let t = store.toast {
                ToastView(text: t).padding(.bottom, 96).transition(.move(edge: .bottom).combined(with: .opacity))
            }
            if splash { SplashView().transition(.opacity).zIndex(10) }
        }
        .animation(.spring(response: 0.3), value: store.toast)
        .onAppear { DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) { withAnimation(.easeOut(duration: 0.45)) { splash = false } } }
        .sheet(isPresented: $store.showTeam) { TeamWebView() }
    }
}

extension View {
    func routes() -> some View {
        navigationDestination(for: Route.self) { r in
            switch r {
            case .product(let id): ProductView(id: id)
            case .section(let k): SectionListView(key: k)
            case .special(let k): SectionListView(key: k)
            case .brand(let b): SearchResultsView(query: b, title: b)
            case .brands: BrandsView()
            case .search(let q): SearchResultsView(query: q, title: q)
            case .settings: SettingsView()
            case .orders: OrdersView()
            case .favorites: FavoritesView()
            case .notifications: NotificationsView()
            }
        }
    }
}

struct TabBar: View {
    @EnvironmentObject var store: AppStore
    @State private var accountTaps: [Date] = []

    var body: some View {
        HStack(spacing: 0) {
            item(.home, "house", store.tr("home"))
            item(.cats, "square.grid.2x2", store.tr("cats"))
            item(.reels, "play.rectangle", store.tr("reels"))   // middle of the bar (request #4)
            item(.cart, "bag", store.tr("cart"), badge: store.cartCount)
            item(.account, "person", store.tr("account"))
        }
        .padding(.horizontal, 6).padding(.vertical, 6)
        .background(.ultraThinMaterial)
        .background(T.surface.opacity(0.7))
        .clipShape(Capsule())
        .overlay(Capsule().stroke(T.line))
        .shadow(color: T.plum.opacity(0.3), radius: 16, y: 8)
        .padding(.horizontal, 12).padding(.bottom, 6)
        .opacity(store.tab == .reels ? 0.92 : 1)
    }

    @ViewBuilder
    private func item(_ t: Tab, _ icon: String, _ label: String, badge: Int = 0) -> some View {
        let on = store.tab == t
        Button {
            if t == .account { teamTap() }
            if store.tab == t {
                switch t { case .home: store.homePath = []; case .cats: store.catsPath = []; case .cart: store.cartPath = []; case .account: store.accountPath = []; default: break }
            }
            store.justOrdered = t == .cart ? store.justOrdered : nil
            withAnimation(.spring(response: 0.3)) { store.tab = t }
            Haptics.tap()
        } label: {
            VStack(spacing: 2) {
                ZStack(alignment: .topTrailing) {
                    Image(systemName: on ? icon + ".fill" : icon).font(.system(size: 19, weight: .semibold))
                    if badge > 0 {
                        Text("\(badge)").font(.system(size: 10, weight: .heavy)).foregroundColor(.white)
                            .padding(.horizontal, 5).padding(.vertical, 1).background(T.pinkText).clipShape(Capsule())
                            .offset(x: 10, y: -6)
                    }
                }
                Text(label).font(.system(size: 10.5, weight: .semibold)).lineLimit(1)
            }
            .foregroundColor(on ? T.pinkText : T.muted)
            .frame(maxWidth: .infinity).padding(.vertical, 6)
            .background(on ? T.soft : .clear).clipShape(Capsule())
        }
        .buttonStyle(.plain)
    }

    /// Hidden team login: triple-tap "حسابي" (same gesture as the web app).
    private func teamTap() {
        let now = Date()
        accountTaps = accountTaps.filter { now.timeIntervalSince($0) < 0.7 * 3 } + [now]
        if accountTaps.count >= 3 { accountTaps = []; store.showTeam = true }
    }
}

struct SplashView: View {
    @EnvironmentObject var store: AppStore
    @State private var on = false
    var body: some View {
        ZStack {
            T.bg.ignoresSafeArea()
            VStack(spacing: 10) {
                Image("StoreLogo").resizable().scaledToFill().frame(width: 110, height: 110).clipShape(Circle())
                    .shadow(color: T.plum.opacity(0.5), radius: 20, y: 10)
                    .scaleEffect(on ? 1 : 0.6)
                Text(store.settings.storeName).font(.system(size: 26, weight: .heavy)).foregroundColor(T.pinkText)
                Text(store.settings.tagline).font(.system(size: 14)).foregroundColor(T.muted).opacity(on ? 1 : 0)
            }
        }
        .onAppear { withAnimation(.spring(response: 0.6, dampingFraction: 0.6)) { on = true } }
    }
}

/// Staff/owner panel. Phase 1 opens the existing web admin (same codes, same rules);
/// the native admin screens come in phase 2.
struct TeamWebView: View {
    @Environment(\.dismiss) var dismiss
    @EnvironmentObject var store: AppStore
    var body: some View {
        NavigationStack {
            WebContainer(url: URL(string: "https://sultan-cosmetics-756ce.web.app/?team=1")!)
                .ignoresSafeArea(edges: .bottom)
                .navigationTitle(store.tr("teamPanel"))
                .navigationBarTitleDisplayMode(.inline)
                .toolbar { ToolbarItem(placement: .cancellationAction) { Button(store.tr("close")) { dismiss() } } }
        }
    }
}

struct WebContainer: UIViewRepresentable {
    let url: URL
    func makeUIView(context: Context) -> WKWebView {
        let w = WKWebView()
        w.load(URLRequest(url: url))
        return w
    }
    func updateUIView(_ uiView: WKWebView, context: Context) {}
}
