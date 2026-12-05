import SwiftUI

/// Remote image with a soft placeholder (product art fallback = gradient + initial).
struct RemoteImage: View {
    let url: String
    var fallbackText: String = ""
    var fallbackColor: String = "#C2185B"
    var contentMode: ContentMode = .fill

    var body: some View {
        if let u = URL(string: url), !url.isEmpty {
            AsyncImage(url: u, transaction: Transaction(animation: .easeOut(duration: 0.2))) { phase in
                switch phase {
                case .success(let img): img.resizable().aspectRatio(contentMode: contentMode)
                case .failure: placeholder
                default: ZStack { T.soft; ProgressView().tint(T.pinkText) }
                }
            }
        } else {
            placeholder
        }
    }

    private var placeholder: some View {
        let c = Color(hex: fallbackColor.hasPrefix("#") && fallbackColor.count == 7 ? fallbackColor : "#C2185B")
        return ZStack {
            LinearGradient(colors: [c.opacity(0.18), c.opacity(0.38)], startPoint: .topLeading, endPoint: .bottomTrailing)
            Text(String(fallbackText.prefix(2)))
                .font(.system(size: 26, weight: .heavy))
                .foregroundColor(c.opacity(0.75))
        }
    }
}

struct ProductImage: View {
    let p: Product
    var body: some View { RemoteImage(url: p.img, fallbackText: p.brand.isEmpty ? p.name : p.brand, fallbackColor: p.color) }
}

struct Stepper2: View {
    let q: Int
    var disabled = false
    var small = false
    let onDec: () -> Void
    let onInc: () -> Void
    var body: some View {
        HStack(spacing: 0) {
            Button(action: onDec) { Image(systemName: "minus").frame(width: small ? 30 : 36, height: small ? 30 : 36) }
                .foregroundColor(T.fg)
            Text("\(q)").font(.system(size: small ? 14 : 16, weight: .bold)).monospacedDigit().frame(minWidth: 22)
            Button(action: onInc) {
                Image(systemName: "plus").frame(width: small ? 30 : 36, height: small ? 30 : 36)
                    .background(q > 0 ? T.plum : T.soft).clipShape(Circle())
            }
            .foregroundColor(T.onPlum)
            .disabled(disabled)
            .opacity(disabled ? 0.4 : 1)
        }
        .padding(2)
        .background(T.soft.opacity(0.6))
        .clipShape(Capsule())
    }
}

/// One sellable unit row on a product card ("نص درزن (6) — 12,000 د.ع  [- 0 +]")
struct UnitRow: View {
    @EnvironmentObject var store: AppStore
    let p: Product
    let u: Unit
    var big = false
    var body: some View {
        let q = store.cart[store.key(p, u)] ?? 0
        HStack(spacing: 6) {
            VStack(alignment: .leading, spacing: 1) {
                HStack(spacing: 3) {
                    Text(store.tr(u.nameKey)).font(.system(size: big ? 15 : 12.5, weight: .bold))
                    if u != .bundle { Text("(\(p.pcsIn(u)))").font(.system(size: 11)).foregroundColor(T.muted).monospacedDigit() }
                }
                Text(store.money(p.priceOf(u))).font(.system(size: big ? 14 : 12, weight: .semibold)).foregroundColor(T.pinkText).monospacedDigit()
            }
            Spacer(minLength: 2)
            Stepper2(q: q, disabled: p.stock < p.pcsIn(u), small: !big,
                     onDec: { store.dec(p, u) }, onInc: { store.inc(p, u) })
        }
        .padding(.vertical, big ? 8 : 3)
    }
}

struct ProductCard: View {
    @EnvironmentObject var store: AppStore
    let p: Product
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            ZStack(alignment: .topLeading) {
                Button { store.open(.product(p.id)) } label: {
                    ProductImage(p: p).frame(height: 140).frame(maxWidth: .infinity).clipped()
                }
                .buttonStyle(.plain)
                HStack {
                    if p.discountPct > 0 {
                        Text("-\(p.discountPct)٪").font(.system(size: 11, weight: .heavy)).padding(.horizontal, 7).padding(.vertical, 3)
                            .background(T.pinkText).foregroundColor(.white).clipShape(Capsule())
                    }
                    if p.trend { Text("🔥").font(.system(size: 13)) }
                    Spacer()
                    Button { store.toggleFav(p.id) } label: {
                        Image(systemName: store.favs.contains(p.id) ? "heart.fill" : "heart")
                            .foregroundColor(T.pinkText).padding(7).background(Color.white.opacity(0.9)).clipShape(Circle())
                    }
                }.padding(8)
            }
            .clipShape(RoundedRectangle(cornerRadius: T.rMd, style: .continuous))

            HStack {
                Text(p.brand).font(.system(size: 11)).foregroundColor(T.muted).lineLimit(1)
                Spacer()
                if let r = store.ratingOf(p.id) {
                    Text("★ " + String(format: "%.1f", r.avg)).font(.system(size: 11, weight: .bold)).foregroundColor(Color(hex: "#E8A400"))
                }
            }
            Text(p.name).font(.system(size: 13.5, weight: .bold)).foregroundColor(T.fg).lineLimit(2).frame(minHeight: 36, alignment: .top)
                .onTapGesture { store.open(.product(p.id)) }
            if p.stock <= 0 {
                Text(store.tr("soldOut")).font(.system(size: 12, weight: .bold)).foregroundColor(T.danger)
            } else if p.isBundle {
                Text(store.tr("bundle") + " · \(p.bundleItems.count) " + store.tr("items")).font(.system(size: 11.5)).foregroundColor(T.muted)
            } else {
                Text(p.cat).font(.system(size: 11.5)).foregroundColor(T.muted).lineLimit(1)
            }
            // dozen price only — adding to cart happens inside the product page
            let u: Unit = p.sellUnits.contains(.dozen) ? .dozen : p.sellUnits[0]
            Button { store.open(.product(p.id)) } label: {
                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    Text(store.tr(u.nameKey)).font(.system(size: 12, weight: .semibold)).foregroundColor(T.muted)
                    Spacer(minLength: 2)
                    Text(store.money(p.priceOf(u))).font(.system(size: 15, weight: .heavy)).foregroundColor(T.pinkText).monospacedDigit()
                        .minimumScaleFactor(0.7).lineLimit(1)
                }
                .padding(.horizontal, 10).padding(.vertical, 9)
                .background(T.soft).clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            }.buttonStyle(.plain)
        }
        .padding(8)
        .background(T.surface)
        .clipShape(RoundedRectangle(cornerRadius: T.rLg, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: T.rLg, style: .continuous).stroke(T.line))
        .shadow(color: T.plum.opacity(0.15), radius: 10, y: 6)
    }
}

struct ProductGrid: View {
    let items: [Product]
    var body: some View {
        LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 12) {
            ForEach(items) { ProductCard(p: $0) }
        }
    }
}

struct HScrollProducts: View {
    let items: [Product]
    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            LazyHStack(spacing: 10) { ForEach(items) { ProductCard(p: $0).frame(width: 168) } }
                .padding(.horizontal, 16).padding(.vertical, 4)
        }
    }
}

struct BlockHeader: View {
    let title: String
    var action: (() -> Void)? = nil
    @EnvironmentObject var store: AppStore
    var body: some View {
        HStack {
            Text(title).font(.system(size: 18, weight: .heavy)).foregroundColor(T.fg)
            Spacer()
            if let action { Button(store.tr("all"), action: action).font(.system(size: 14, weight: .semibold)).foregroundColor(T.pinkText) }
        }.padding(.horizontal, 16)
    }
}

/// The section tile used on Home and in the Categories page.
struct SectionTile: View {
    @EnvironmentObject var store: AppStore
    let key: String
    let name: String
    let g1: String, g2: String
    var body: some View {
        Button {
            if key == "all" { store.open(.special("all")) } else { store.open(.section(key)) }
        } label: {
            VStack(spacing: 6) {
                ZStack {
                    RoundedRectangle(cornerRadius: 20, style: .continuous)
                        .fill(LinearGradient(colors: [Color(hex: g1), Color(hex: g2)], startPoint: .topLeading, endPoint: .bottomTrailing))
                    if key == "all" {
                        Image(systemName: "square.grid.2x2.fill").font(.system(size: 22)).foregroundColor(Color(hex: "#FF9CC0"))
                    } else if let u = sectionImageURL(key, overrides: store.secOv) {
                        RemoteImage(url: u.absoluteString, fallbackText: name, contentMode: .fit).padding(6)
                    }
                }
                .aspectRatio(0.9, contentMode: .fit)
                .shadow(color: Color(hex: g2).opacity(0.6), radius: 8, y: 6)
                Text(name).font(.system(size: 11.5, weight: .semibold)).foregroundColor(T.fg)
                    .lineLimit(2).multilineTextAlignment(.center).minimumScaleFactor(0.8)
            }
        }
        .buttonStyle(.plain)
    }
}

/// Request #6: 2 fixed rows × 5 columns, no horizontal scrolling.
struct SectionsGrid: View {
    @EnvironmentObject var store: AppStore
    var body: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 5), spacing: 14) {
            SectionTile(key: "all", name: store.tr("all"), g1: "#3B1626", g2: "#7A2E52")
            ForEach(SECTIONS, id: \.key) { s in SectionTile(key: s.key, name: store.sectionName(s), g1: s.g1, g2: s.g2) }
        }
        .padding(.horizontal, 16)
    }
}

struct SortOpt {
    let k: String, ic: String, lk: String
    static let all = [SortOpt(k: "new", ic: "✦", lk: "sortNew"), SortOpt(k: "cheap", ic: "↓", lk: "sortCheap"),
                      SortOpt(k: "exp", ic: "↑", lk: "sortExp"), SortOpt(k: "offers", ic: "🏷️", lk: "sortOffers")]
}

struct SortBar: View {
    @EnvironmentObject var store: AppStore
    @Binding var sort: String
    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(SortOpt.all, id: \.k) { o in
                    Button { sort = sort == o.k ? "" : o.k } label: {
                        Text(o.ic + " " + store.tr(o.lk)).font(.system(size: 13, weight: .semibold))
                            .padding(.horizontal, 12).padding(.vertical, 7)
                            .background(sort == o.k ? T.plum : T.surface)
                            .foregroundColor(sort == o.k ? T.onPlum : T.fg)
                            .clipShape(Capsule()).overlay(Capsule().stroke(T.line))
                    }
                }
            }.padding(.horizontal, 16)
        }
    }
}

struct ToastView: View {
    let text: String
    var body: some View {
        Text(text).font(.system(size: 14, weight: .semibold)).foregroundColor(.white)
            .padding(.horizontal, 18).padding(.vertical, 12)
            .background(T.fg.opacity(0.92)).clipShape(Capsule())
            .shadow(radius: 10)
    }
}

struct EmptyState: View {
    let icon: String, title: String, text: String
    var body: some View {
        VStack(spacing: 10) {
            Image(systemName: icon).font(.system(size: 30)).foregroundColor(T.pinkText)
                .frame(width: 72, height: 72).background(T.soft).clipShape(Circle())
            Text(title).font(.system(size: 18, weight: .heavy))
            Text(text).font(.system(size: 14)).foregroundColor(T.muted).multilineTextAlignment(.center)
        }.padding(30).frame(maxWidth: .infinity)
    }
}

/// Floating back button (request #7) — stays pinned while the list scrolls.
struct FloatingBack: View {
    let title: String
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) { Image(systemName: "chevron.backward"); Text(title) }
                .font(.system(size: 14, weight: .semibold))
                .foregroundColor(T.fg)
                .padding(.horizontal, 14).padding(.vertical, 10)
                .background(.ultraThinMaterial)
                .clipShape(Capsule())
                .shadow(color: .black.opacity(0.15), radius: 8, y: 4)
        }
    }
}

struct SectionHero: View {
    let icon: AnyView
    let title: String
    let sub: String
    var g1 = "#FFE0EA", g2 = "#FFC4D8"
    var body: some View {
        HStack(spacing: 12) {
            icon.frame(width: 56, height: 56)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.system(size: 22, weight: .heavy)).foregroundColor(T.fg)
                Text(sub).font(.system(size: 13)).foregroundColor(T.muted)
            }
            Spacer()
        }
        .padding(16)
        .background(LinearGradient(colors: [Color(hex: g1), Color(hex: g2)], startPoint: .topLeading, endPoint: .bottomTrailing))
        .clipShape(RoundedRectangle(cornerRadius: T.rLg, style: .continuous))
        .padding(.horizontal, 16)
    }
}
