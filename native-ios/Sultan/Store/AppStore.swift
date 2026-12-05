import Foundation
import SwiftUI
import FirebaseAuth
import FirebaseFirestore
import FirebaseMessaging

enum Tab: String, Hashable { case home, cats, reels, cart, account }

struct CartLine: Identifiable {
    var id: String { key }
    let key: String
    let product: Product
    let unit: Unit
    let q: Int
}

struct Totals {
    var lines: [CartLine] = []
    var sub: Double = 0
    var disc: Double = 0
    var coupon: Coupon? = nil
    var loyal = false
    var loyalDisc: Double = 0
    var del: Double = 0
    var total: Double = 0
    var units = 0
    var minOrder: Double = 0
    var short: Double = 0
}

final class AppStore: ObservableObject {
    // data
    @Published var products: [Product] = []
    @Published var dbReady = false
    @Published var settings = StoreSettings()
    @Published var devFlags: [String: Bool] = [:]
    @Published var banners: [Banner] = []
    @Published var coupons: [Coupon] = []
    @Published var notifs: [Notif] = []
    @Published var reviews: [String: [Review]] = [:]
    @Published var myOrders: [Order] = []
    @Published var brandImg: [String: String] = [:]
    @Published var secOv: [String: [String: Any]] = [:]

    // local state (persisted like the web app's localStorage "lamsa.*")
    @Published var cart: [String: Int] = [:] { didSet { save("lamsa.cart", cart) } }
    @Published var favs: [String] = [] { didSet { save("lamsa.favs", favs) } }
    @Published var customer = Customer() { didSet { saveCustomer() } }
    @Published var couponCode: String? = nil
    @Published var inote: [String: String] = [:]
    @Published var notifSeen: Double = 0 { didSet { UserDefaults.standard.set(notifSeen, forKey: "lamsa.notifSeen") } }
    @Published var lang: String = "ar" { didSet { UserDefaults.standard.set(lang, forKey: "lamsa.lang") } }

    // navigation
    @Published var tab: Tab = .home
    @Published var homePath: [Route] = []
    @Published var catsPath: [Route] = []
    @Published var cartPath: [Route] = []
    @Published var accountPath: [Route] = []
    @Published var toast: String? = nil
    @Published var justOrdered: String? = nil
    @Published var showTeam = false

    private(set) var uid: String?
    private var db: Firestore?
    private var listeners: [ListenerRegistration] = []
    private let bootAt = Date().timeIntervalSince1970 * 1000

    init() {
        let ud = UserDefaults.standard
        if let d = ud.data(forKey: "lamsa.cart"), let v = try? JSONDecoder().decode([String: Int].self, from: d) { cart = v }
        if let d = ud.data(forKey: "lamsa.favs"), let v = try? JSONDecoder().decode([String].self, from: d) { favs = v }
        if let d = ud.data(forKey: "lamsa.customer"), let v = try? JSONDecoder().decode(Customer.self, from: d) { customer = v }
        notifSeen = ud.double(forKey: "lamsa.notifSeen")
        lang = ud.string(forKey: "lamsa.lang") ?? "ar"
    }

    private func save<V: Encodable>(_ key: String, _ v: V) {
        if let d = try? JSONEncoder().encode(v) { UserDefaults.standard.set(d, forKey: key) }
    }
    private func saveCustomer() { save("lamsa.customer", customer) }

    // MARK: - Boot
    @MainActor func start() {
        guard db == nil else { return }
        Task {
            do { let r = try await Auth.auth().signInAnonymously(); uid = r.user.uid } catch { uid = Auth.auth().currentUser?.uid }
            db = Firestore.firestore()
            listen()
            PushManager.shared.syncToken()
            trackVisit()
        }
    }

    private func listen() {
        guard let db else { return }
        listeners.append(db.collection("products").addSnapshotListener { [weak self] snap, _ in Task { @MainActor in
            guard let self, let snap else { return }
            let list = snap.documents.map { Product(id: $0.documentID, d: $0.data()) }
                .sorted { a, b in
                    let ai = a.img.isEmpty ? 0 : 1, bi = b.img.isEmpty ? 0 : 1
                    return ai != bi ? ai > bi : a.createdAt > b.createdAt
                }
            self.products = list
            self.dbReady = true
            if !list.isEmpty { self.cart = self.cart.filter { k, _ in self.byId(k.split(separator: "|").first.map(String.init) ?? "") != nil } }
        } })
        listeners.append(db.document("settings/store").addSnapshotListener { [weak self] s, _ in Task { @MainActor in
            guard let self, let d = s?.data() else { return }
            var st = StoreSettings(); st.apply(d); self.settings = st
        } })
        listeners.append(db.document("settings/dev").addSnapshotListener { [weak self] s, _ in Task { @MainActor in
            guard let self else { return }
            self.devFlags = (s?.data()?["f"] as? [String: Bool]) ?? [:]
        } })
        listeners.append(db.document("settings/brands").addSnapshotListener { [weak self] s, _ in Task { @MainActor in
            self?.brandImg = (s?.data()?["map"] as? [String: String]) ?? [:]
        } })
        listeners.append(db.document("settings/sections").addSnapshotListener { [weak self] s, _ in Task { @MainActor in
            self?.secOv = (s?.data()?["map"] as? [String: [String: Any]]) ?? [:]
        } })
        listeners.append(db.collection("banners").addSnapshotListener { [weak self] s, _ in Task { @MainActor in
            self?.banners = (s?.documents ?? []).map { Banner(id: $0.documentID, d: $0.data()) }
        } })
        listeners.append(db.collection("coupons").addSnapshotListener { [weak self] s, _ in Task { @MainActor in
            self?.coupons = (s?.documents ?? []).map { Coupon(d: $0.data()) }
        } })
        listeners.append(db.collection("notifications").order(by: "at", descending: true).limit(to: 30).addSnapshotListener { [weak self] s, _ in Task { @MainActor in
            self?.notifs = (s?.documents ?? []).map { Notif(id: $0.documentID, d: $0.data()) }
        } })
        listeners.append(db.collection("reviews").addSnapshotListener { [weak self] s, _ in Task { @MainActor in
            var m: [String: [Review]] = [:]
            for doc in s?.documents ?? [] {
                let d = doc.data()
                for (pid, r) in (d["items"] as? [String: [String: Any]] ?? [:]) {
                    m[pid, default: []].append(Review(stars: Int(num(r["stars"])), text: str(r["text"]), at: num(r["at"]), name: str(d["name"]), uid: doc.documentID))
                }
            }
            self?.reviews = m
        } })
        if let uid {
            listeners.append(db.document("orders/\(uid)").addSnapshotListener { [weak self] s, _ in Task { @MainActor in
                guard let self, let d = s?.data() else { return }
                self.myOrders = (d["list"] as? [[String: Any]] ?? []).map { Order(d: $0) }
            } })
        }
    }

    // MARK: - Feature flags (settings/dev.f), same defaults as web F(k)
    func F(_ k: String) -> Bool { devFlags[k] != false }

    // MARK: - Catalog helpers
    func byId(_ id: String) -> Product? { products.first { $0.id == id } }
    var bestList: [Product] {
        let b = products.filter(\.best)
        let l = b.isEmpty ? products.filter(\.trend) + products.filter { $0.featured && !$0.trend } : b
        return l.filter { $0.stock > 0 }
    }
    var offers: [Product] { products.filter { $0.oldPrice > $0.price && $0.stock > 0 } }
    var trends: [Product] { products.filter { $0.trend && $0.stock > 0 } }
    var reels: [Product] { products.filter(\.hasVideo).sorted { ($0.vidAt, $0.createdAt) > ($1.vidAt, $1.createdAt) } }
    func brands() -> [(name: String, color: String, count: Int)] {
        var order: [String] = []; var m: [String: (String, Int)] = [:]
        for p in products where !p.brand.isEmpty && !p.isBundle {
            if m[p.brand] == nil { order.append(p.brand); m[p.brand] = (p.color.isEmpty ? "#D12F6A" : p.color, 0) }
            m[p.brand]!.1 += 1
        }
        return order.map { (name: $0, color: m[$0]!.0, count: m[$0]!.1) }
    }
    func brandLogo(_ b: String) -> String {
        if let s = brandImg[b], !s.isEmpty { return s }
        if let s = BrandLogos.map[b] { return s }
        return products.first { $0.brand == b && !$0.img.isEmpty }?.img ?? ""
    }
    func sectionName(_ s: Section) -> String { (secOv[s.key]?["name"] as? String).flatMap { $0.isEmpty ? nil : $0 } ?? s.name }
    func ratingOf(_ pid: String) -> (avg: Double, n: Int)? {
        guard let r = reviews[pid], !r.isEmpty else { return nil }
        return (Double(r.map(\.stars).reduce(0, +)) / Double(r.count), r.count)
    }
    func search(_ q: String) -> [Product] {
        let words = normQ(q).split(separator: " ").map(String.init)
        guard !words.isEmpty else { return [] }
        return products.filter { p in
            let h = normQ(p.name + " " + p.brand + " " + p.tags.joined(separator: " ") + " " + p.cat + " " + p.barcode)
            return words.allSatisfy { h.contains($0) }
        }
    }
    static func sort(_ l: [Product], _ key: String) -> [Product] {
        switch key {
        case "new": return l.sorted { $0.createdAt > $1.createdAt }
        case "cheap": return l.sorted { $0.perPiece < $1.perPiece }
        case "exp": return l.sorted { $0.perPiece > $1.perPiece }
        case "offers": return l.filter { $0.oldPrice > $0.price }
        default: return l
        }
    }

    // MARK: - Cart
    func key(_ p: Product, _ u: Unit) -> String { p.id + "|" + u.rawValue }
    var cartCount: Int { cart.values.reduce(0, +) }
    func pcsInCart(_ pid: String) -> Int {
        cart.reduce(0) { a, kv in
            let parts = kv.key.split(separator: "|").map(String.init)
            guard parts.first == pid, let p = byId(pid) else { return a }
            let u = Unit(rawValue: parts.count > 1 ? parts[1] : "half") ?? .half
            return a + kv.value * p.pcsIn(u)
        }
    }
    func inc(_ p: Product, _ u: Unit) {
        if pcsInCart(p.id) + p.pcsIn(u) > p.stock { show(tr("allInStock")); return }
        cart[key(p, u), default: 0] += 1
        Haptics.tap()
    }
    func dec(_ p: Product, _ u: Unit) {
        let k = key(p, u)
        guard let q = cart[k] else { return }
        if q <= 1 { cart.removeValue(forKey: k) } else { cart[k] = q - 1 }
    }
    func productSum(_ p: Product) -> Double {
        r2(p.sellUnits.reduce(0) { $0 + Double(cart[key(p, $1)] ?? 0) * p.priceOf($1) })
    }
    func toggleFav(_ id: String) {
        if let i = favs.firstIndex(of: id) { favs.remove(at: i); show(tr("favRemoved")) } else { favs.append(id); show(tr("favAdded")) }
    }

    func couponCheck(_ code: String, sub: Double) -> (Coupon?, String?) {
        let c = coupons.first { $0.code == code.trimmingCharacters(in: .whitespaces).uppercased() }
        guard let c, c.active else { return (nil, tr("couponBad")) }
        if !c.expires.isEmpty && c.expires < dayKey() { return (nil, tr("couponExpired")) }
        if c.minTotal > 0 && sub < c.minTotal { return (nil, tr("couponMin") + " " + money(c.minTotal)) }
        return (c, nil)
    }
    var loyalCount: Int { myOrders.filter { $0.status != "ملغي" && $0.sub >= settings.loyalMin }.count }

    func totals() -> Totals {
        var t = Totals()
        t.lines = cart.compactMap { k, q in
            let parts = k.split(separator: "|").map(String.init)
            guard let p = byId(parts[0]), q > 0 else { return nil }
            let u = Unit(rawValue: parts.count > 1 ? parts[1] : "half") ?? .half
            return CartLine(key: k, product: p, unit: u, q: q)
        }.sorted { $0.key < $1.key }
        t.sub = r2(t.lines.reduce(0) { $0 + $1.product.priceOf($1.unit) * Double($1.q) })
        if let code = couponCode {
            let (c, _) = couponCheck(code, sub: t.sub)
            if let c { t.coupon = c; t.disc = c.type == "percent" ? (t.sub * c.value / 100).rounded() : min(t.sub, c.value) }
        }
        let s = settings
        t.loyal = F("loyalty") && !t.lines.isEmpty && loyalCount % s.loyalEvery == s.loyalEvery - 1 && t.sub >= s.loyalMin
        t.loyalDisc = t.loyal ? (t.sub * s.loyalPct / 100).rounded() : 0
        t.del = t.lines.isEmpty ? 0 : ((t.loyal && s.loyalFreeDelivery) ? 0 : s.delivery)
        t.units = t.lines.reduce(0) { $0 + $1.q * $1.product.pcsIn($1.unit) }
        t.minOrder = s.minOrder
        t.short = r2(max(0, t.minOrder - t.sub))
        t.total = r2(max(0, t.sub - t.disc - t.loyalDisc) + t.del)
        return t
    }

    // MARK: - Checkout (same order object + WhatsApp hand-off as web)
    private var pendingNo: String?
    func buildOrder(_ t: Totals, note: String) -> Order {
        if pendingNo == nil {
            let s = String(Int(Date().timeIntervalSince1970 * 1000), radix: 36).uppercased()
            pendingNo = "SL" + String(s.suffix(6))
        }
        let c = customer
        var d: [String: Any] = [
            "no": pendingNo!, "status": "جديد", "name": c.name, "phone": iqPhone(c.phone), "city": c.city, "area": c.area,
            "addr": c.addr, "note": note, "payLabel": "نقداً عند الاستلام",
            "lat": c.lat.map { $0 as Any } ?? NSNull(), "lng": c.lng.map { $0 as Any } ?? NSNull(),
            "units": t.units, "sub": t.sub, "disc": t.disc, "coupon": t.coupon?.code ?? "",
            "wheelDisc": 0, "wheel": "", "loyalDisc": t.loyalDisc, "loyal": t.loyal, "del": t.del, "total": t.total,
            "at": Date().timeIntervalSince1970 * 1000,
        ]
        d["items"] = t.lines.map { l in
            OrderItem(id: l.product.id, name: l.product.name, price: l.product.priceOf(l.unit), q: l.q,
                      unit: unitName(l.unit), pcs: l.product.pcsIn(l.unit), note: inote[l.product.id] ?? "").dict
        }
        return Order(d: d)
    }

    @MainActor func placeOrder(note: String) async -> Bool {
        let t = totals()
        if t.short > 0 { show(tr("minOrder") + " " + money(t.minOrder)); return false }
        if customer.name.trimmingCharacters(in: .whitespaces).isEmpty { show(tr("enterName")); return false }
        if !isIraqiMobile(iqPhone(customer.phone)) { show(tr("badPhone")); return false }
        if customer.area.isEmpty { show(tr("pickArea")); return false }
        if !F("ordering") { show(tr("orderingOff")); return false }
        // location is OPTIONAL (user request #5) — never block on it.
        let o = buildOrder(t, note: note)
        customer.phone = iqPhone(customer.phone)
        if customer.via == "guest" { customer.via = "phone" }   // first order = the customer is now "signed up" (request #8)
        myOrders.append(o)
        if let db, let uid {
            do {
                let ref = db.document("orders/\(uid)")
                let snap = try await ref.getDocument()
                var server = (snap.data()?["list"] as? [[String: Any]]) ?? []
                server.append(o.raw)
                try await ref.setData(["list": Array(server.suffix(50))])
            } catch { show(tr("orderNotSent")) }
        }
        trackVisit(force: true)
        if F("whatsapp"), let url = waURL(settings.whatsapp, Invoice.text(o, store: settings, toStore: true)) {
            await UIApplication.shared.open(url)
        }
        justOrdered = o.no
        pendingNo = nil
        cart = [:]
        couponCode = nil
        inote = [:]
        return true
    }

    // MARK: - Reviews
    @MainActor func submitReview(_ p: Product, stars: Int, text: String) async {
        guard let db, let uid else { return }
        do {
            let ref = db.document("reviews/\(uid)")
            let snap = try await ref.getDocument()
            var items = (snap.data()?["items"] as? [String: Any]) ?? [:]
            items[p.id] = ["stars": stars, "text": String(text.prefix(400)), "at": Date().timeIntervalSince1970 * 1000]
            try await ref.setData(["name": customer.name.split(separator: " ").first.map(String.init) ?? "", "items": items])
            show(tr("thanksReview"))
        } catch { show(tr("reviewFailed")) }
    }

    // MARK: - Analytics (feeds admin dashboard, same fields as web trackVisit)
    private var tracked = false
    func trackVisit(force: Bool = false) {
        guard let db, let uid, !customer.isGuest, (!tracked || force) else { return }
        tracked = true
        let today = dayKey(); let c = customer
        Task {
            let ref = db.document("customers/\(uid)")
            let cur = (try? await ref.getDocument().data()) ?? [:]
            var days = Set((cur["days"] as? [String]) ?? []); days.insert(today)
            try? await ref.setData([
                "name": c.name, "contact": c.phone, "via": c.via, "skin": "",
                "firstDay": (cur["firstDay"] as? String) ?? today, "lastDay": today,
                "lastSeen": Date().timeIntervalSince1970 * 1000, "days": Array(days.sorted().suffix(60)),
            ])
        }
    }

    // MARK: - Push token (pushTokens/{uid})
    func savePushToken(_ token: String, enabled: Bool) {
        guard let db, let uid else { return }
        db.document("pushTokens/\(uid)").setData([
            "token": token, "native": "ios", "enabled": enabled, "updatedAt": Date().timeIntervalSince1970 * 1000,
        ], merge: true)
    }

    @MainActor func deleteAccount() async {
        if let db, let uid {
            for c in ["customers", "pushTokens", "reviews", "chats"] { try? await db.document("\(c)/\(uid)").delete() }
        }
        try? await Auth.auth().currentUser?.delete()
        for k in UserDefaults.standard.dictionaryRepresentation().keys where k.hasPrefix("lamsa.") { UserDefaults.standard.removeObject(forKey: k) }
        customer = Customer(); cart = [:]; favs = []; myOrders = []
        show(tr("accountDeleted"))
    }

    // MARK: - UI helpers
    func money(_ n: Double) -> String { Money.fmt(n, currency: settings.currency) }
    func unitName(_ u: Unit) -> String { L10n.ar["unit_" + u.rawValue] ?? u.rawValue }
    func tr(_ k: String) -> String { L10n.t(k, lang) }
    func show(_ msg: String) {
        toast = msg
        let m = msg
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.4) { [weak self] in if self?.toast == m { self?.toast = nil } }
    }
    var unreadNotifs: Int { notifs.filter { $0.at > notifSeen }.count }
    var isRTL: Bool { lang != "en" }

    func goHome() { tab = .home; homePath = [] }
    func open(_ r: Route) {
        switch tab {
        case .home: homePath.append(r)
        case .cats: catsPath.append(r)
        case .cart: cartPath.append(r)
        case .account: accountPath.append(r)
        case .reels: tab = .home; homePath.append(r)
        }
    }
}

enum Route: Hashable {
    case product(String)
    case section(String)
    case special(String)
    case brand(String)
    case brands
    case search(String)
    case settings
    case orders
    case favorites
    case notifications
}

enum Haptics {
    static func tap() { UIImpactFeedbackGenerator(style: .light).impactOccurred() }
    static func success() { UINotificationFeedbackGenerator().notificationOccurred(.success) }
}
