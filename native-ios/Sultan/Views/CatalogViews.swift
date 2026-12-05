import SwiftUI

/// Request #3: "الأقسام" tab → all categories + the store's social links.
struct CategoriesView: View {
    @EnvironmentObject var store: AppStore
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                SectionHero(icon: AnyView(Text("🗂️").font(.system(size: 34))), title: store.tr("cats"),
                            sub: store.tr("browseAll") + " " + store.settings.storeName)
                    .padding(.top, 10)
                SectionsGrid()

                // every section with its sub-categories
                VStack(spacing: 10) {
                    ForEach(SECTIONS, id: \.key) { s in
                        Button { store.open(.section(s.key)) } label: {
                            HStack(spacing: 12) {
                                ZStack {
                                    RoundedRectangle(cornerRadius: 14).fill(LinearGradient(colors: [Color(hex: s.g1), Color(hex: s.g2)], startPoint: .top, endPoint: .bottom))
                                    if let u = sectionImageURL(s.key, overrides: store.secOv) { RemoteImage(url: u.absoluteString, contentMode: .fit).padding(4) }
                                }.frame(width: 48, height: 48)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(store.sectionName(s)).font(.system(size: 15, weight: .bold)).foregroundColor(T.fg)
                                    Text(s.cats.joined(separator: "، ")).font(.system(size: 12)).foregroundColor(T.muted).lineLimit(1)
                                }
                                Spacer()
                                Image(systemName: "chevron.forward").foregroundColor(T.muted)
                            }
                            .padding(10).background(T.surface).clipShape(RoundedRectangle(cornerRadius: T.rMd))
                            .overlay(RoundedRectangle(cornerRadius: T.rMd).stroke(T.line))
                        }.buttonStyle(.plain)
                    }
                }.padding(.horizontal, 16)

                SocialLinks()
            }
            .padding(.bottom, 20)
        }
        .background(T.bg)
        .navigationBarHidden(true)
    }
}

struct SocialLinks: View {
    @EnvironmentObject var store: AppStore
    struct Link: Identifiable { let id: String; let url: String; let icon: String; let color: String; let label: String }
    var links: [Link] {
        let s = store.settings
        var a: [Link] = []
        if !s.telegram.isEmpty { a.append(.init(id: "tg", url: s.telegram, icon: "paperplane.fill", color: "#229ED9", label: store.tr("telegram"))) }
        if !s.instagram.isEmpty { a.append(.init(id: "ig", url: s.instagram, icon: "camera.fill", color: "#E1306C", label: store.tr("instagram"))) }
        if !s.whatsapp.isEmpty, let u = waURL(s.whatsapp, "مرحبا") { a.append(.init(id: "wa", url: u.absoluteString, icon: "message.fill", color: "#25D366", label: store.tr("whatsapp"))) }
        if !s.facebook.isEmpty { a.append(.init(id: "fb", url: s.facebook, icon: "f.circle.fill", color: "#1877F2", label: store.tr("facebook"))) }
        return a
    }
    var body: some View {
        let l = links
        if !l.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                Text(store.tr("followUs")).font(.system(size: 17, weight: .heavy)).padding(.horizontal, 16)
                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 10) {
                    ForEach(l) { x in
                        Button {
                            var u = x.url
                            if !u.hasPrefix("http") { u = "https://" + u }
                            if let url = URL(string: u) { UIApplication.shared.open(url) }
                        } label: {
                            HStack(spacing: 8) {
                                Image(systemName: x.icon).foregroundColor(.white).frame(width: 34, height: 34)
                                    .background(Color(hex: x.color)).clipShape(Circle())
                                Text(x.label).font(.system(size: 14, weight: .bold)).foregroundColor(T.fg)
                                Spacer()
                            }
                            .padding(10).background(T.surface).clipShape(RoundedRectangle(cornerRadius: T.rMd))
                            .overlay(RoundedRectangle(cornerRadius: T.rMd).stroke(T.line))
                        }.buttonStyle(.plain)
                    }
                }.padding(.horizontal, 16)
            }
        }
    }
}

/// A catalog section (makeup…) or a special list (best / offers / new / all).
struct SectionListView: View {
    @EnvironmentObject var store: AppStore
    @Environment(\.dismiss) var dismiss
    let key: String
    @State private var cat = "__all"
    @State private var sort = ""

    var body: some View {
        let sec = sectionFor(key)
        var list: [Product]
        switch key {
        case "best": list = store.bestList
        case "offers": list = store.products.filter { $0.oldPrice > $0.price }
        case "new": list = Array(store.products.sorted { $0.createdAt > $1.createdAt }.prefix(16))
        case "all": list = store.products
        default: list = store.products.filter { $0.section == key && (cat == "__all" || $0.cat == cat) }
        }
        list = AppStore.sort(list, sort)
        let title = sec.map { store.sectionName($0) } ?? store.tr("special_" + key)
        let items = list

        return ZStack(alignment: .topLeading) {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    Color.clear.frame(height: 50)
                    SectionHero(icon: AnyView(Group {
                        if let s = sec, let u = sectionImageURL(s.key, overrides: store.secOv) { RemoteImage(url: u.absoluteString, contentMode: .fit) }
                        else { Text(["best": "⭐", "offers": "🏷️", "new": "✨"][key] ?? "🛍️").font(.system(size: 34)) }
                    }), title: title, sub: (sec?.sub ?? "") + " · \(items.count) " + store.tr("productsWord"),
                       g1: sec?.g1 ?? "#FFE0EA", g2: sec?.g2 ?? "#FFC4D8")
                    if let s = sec {
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 8) {
                                chip("__all", store.tr("all"))
                                ForEach(s.cats, id: \.self) { chip($0, $0) }
                            }.padding(.horizontal, 16)
                        }
                    }
                    SortBar(sort: $sort)
                    if items.isEmpty { EmptyState(icon: "shippingbox", title: store.tr("nothingHere"), text: "") }
                    else { ProductGrid(items: items).padding(.horizontal, 16) }
                }.padding(.bottom, 20)
            }
            FloatingBack(title: store.tr("back")) { dismiss() }.padding(.leading, 16).padding(.top, 6)
        }
        .background(T.bg)
        .navigationBarHidden(true)
    }

    private func chip(_ v: String, _ label: String) -> some View {
        Button { cat = v } label: {
            Text(label).font(.system(size: 13, weight: .semibold))
                .padding(.horizontal, 12).padding(.vertical, 7)
                .background(cat == v ? T.plum : T.surface).foregroundColor(cat == v ? T.onPlum : T.fg)
                .clipShape(Capsule()).overlay(Capsule().stroke(T.line))
        }
    }
}

struct SearchResultsView: View {
    @EnvironmentObject var store: AppStore
    @Environment(\.dismiss) var dismiss
    let query: String
    let title: String
    @State private var sort = ""
    var body: some View {
        let items = AppStore.sort(store.search(query), sort)
        return ZStack(alignment: .topLeading) {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    Color.clear.frame(height: 50)
                    Text("«\(title)» · \(items.count) \(store.tr("productsWord"))").font(.system(size: 20, weight: .heavy)).padding(.horizontal, 16)
                    SortBar(sort: $sort)
                    if items.isEmpty { EmptyState(icon: "magnifyingglass", title: store.tr("noResults"), text: store.tr("tryOther")) }
                    else { ProductGrid(items: items).padding(.horizontal, 16) }
                }.padding(.bottom, 20)
            }
            FloatingBack(title: store.tr("back")) { dismiss() }.padding(.leading, 16).padding(.top, 6)
        }
        .background(T.bg).navigationBarHidden(true)
    }
}

/// Request #7: all brands, with a floating back button that works anywhere in the list.
struct BrandsView: View {
    @EnvironmentObject var store: AppStore
    @Environment(\.dismiss) var dismiss
    @State private var q = ""
    var body: some View {
        let all = store.brands().sorted { $0.count > $1.count }
        let nq = normQ(q)
        let list = nq.isEmpty ? all : all.filter { normQ($0.name).contains(nq) }
        return ZStack(alignment: .topLeading) {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    Color.clear.frame(height: 50)
                    SectionHero(icon: AnyView(Text("🏷️").font(.system(size: 34))), title: store.tr("allBrands"),
                                sub: "\(all.count) " + store.tr("brandsInStore"))
                    SearchField(text: $q)
                    if list.isEmpty { EmptyState(icon: "tag", title: store.tr("noBrand"), text: "") }
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 4), spacing: 16) {
                        ForEach(list, id: \.name) { b in BrandBubble(name: b.name, color: b.color, count: b.count) }
                    }.padding(.horizontal, 16)
                }.padding(.bottom, 30)
            }
            FloatingBack(title: store.tr("backHome")) { dismiss() }
                .padding(.leading, 16).padding(.top, 6)
                .zIndex(5)
        }
        .background(T.bg).navigationBarHidden(true)
    }
}

struct FavoritesView: View {
    @EnvironmentObject var store: AppStore
    @Environment(\.dismiss) var dismiss
    var body: some View {
        let items = store.favs.compactMap { store.byId($0) }
        return ZStack(alignment: .topLeading) {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    Color.clear.frame(height: 50)
                    Text(store.tr("favorites")).font(.system(size: 22, weight: .heavy)).padding(.horizontal, 16)
                    if items.isEmpty { EmptyState(icon: "heart", title: store.tr("noFavs"), text: store.tr("noFavsText")) }
                    else { ProductGrid(items: items).padding(.horizontal, 16) }
                }
            }
            FloatingBack(title: store.tr("back")) { dismiss() }.padding(.leading, 16).padding(.top, 6)
        }.background(T.bg).navigationBarHidden(true)
    }
}

struct NotificationsView: View {
    @EnvironmentObject var store: AppStore
    @Environment(\.dismiss) var dismiss
    var body: some View {
        ZStack(alignment: .topLeading) {
            ScrollView {
                VStack(alignment: .leading, spacing: 10) {
                    Color.clear.frame(height: 50)
                    Text(store.tr("notifications")).font(.system(size: 22, weight: .heavy)).padding(.horizontal, 16)
                    if store.notifs.isEmpty { EmptyState(icon: "bell", title: store.tr("noNotifs"), text: "") }
                    ForEach(store.notifs) { n in
                        Button { if !n.productId.isEmpty { store.open(.product(n.productId)) } } label: {
                            HStack(alignment: .top, spacing: 10) {
                                Circle().fill(n.at > store.notifSeen ? T.pinkText : .clear).frame(width: 8, height: 8).padding(.top, 6)
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(n.title).font(.system(size: 15, weight: .bold)).foregroundColor(T.fg)
                                    Text(n.body).font(.system(size: 13.5)).foregroundColor(T.muted)
                                    Text(Date(timeIntervalSince1970: n.at / 1000), style: .relative).font(.system(size: 11)).foregroundColor(T.muted)
                                }
                                Spacer()
                            }.panel()
                        }.buttonStyle(.plain).padding(.horizontal, 16)
                    }
                }.padding(.bottom, 20)
            }
            FloatingBack(title: store.tr("back")) { dismiss() }.padding(.leading, 16).padding(.top, 6)
        }
        .background(T.bg).navigationBarHidden(true)
        .onDisappear { store.notifSeen = max(store.notifSeen, store.notifs.map(\.at).max() ?? 0) }
    }
}
