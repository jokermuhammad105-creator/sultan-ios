import Foundation

// MARK: - Helpers to read loosely-typed Firestore data (the web app writes numbers as strings sometimes)
func num(_ v: Any?) -> Double {
    if let d = v as? Double { return d }
    if let i = v as? Int { return Double(i) }
    if let i = v as? Int64 { return Double(i) }
    if let n = v as? NSNumber { return n.doubleValue }
    if let s = v as? String { return Double(s.trimmingCharacters(in: .whitespaces)) ?? 0 }
    return 0
}
func str(_ v: Any?) -> String {
    if let s = v as? String { return s }
    if let n = v as? NSNumber { return n.stringValue }
    return ""
}
func r2(_ n: Double) -> Double { (n * 100).rounded() / 100 }

// MARK: - Units (same as web: half / dozen / bundle; piece kept for completeness)
enum Unit: String, CaseIterable {
    case carton, dozen, piece, half, bundle
    var nameKey: String { "unit_" + rawValue }
}

struct Product: Identifiable, Equatable {
    let id: String
    var name: String
    var brand: String
    var section: String
    var cat: String
    var price: Double
    var oldPrice: Double
    var dozenPrice: Double
    var halfPrice: Double
    var dozenN: Int
    var units: String
    var bundle: Bool
    var stock: Int
    var img: String
    var imgs: [String]
    var video: String
    var desc: String
    var contents: String
    var tags: [String]
    var barcode: String
    var color: String
    var best: Bool
    var trend: Bool
    var featured: Bool
    var createdAt: Double
    var vidAt: Double

    init(id: String, d: [String: Any]) {
        self.id = id
        name = str(d["name"])
        brand = str(d["brand"])
        section = str(d["section"])
        cat = str(d["cat"])
        price = num(d["price"])
        oldPrice = num(d["oldPrice"])
        dozenPrice = num(d["dozenPrice"])
        halfPrice = num(d["halfPrice"])
        dozenN = Int(num(d["dozenN"]).rounded())
        units = str(d["units"])
        bundle = (d["bundle"] as? Bool) ?? false
        stock = Int(num(d["stock"]))
        img = str(d["img"])
        imgs = (d["imgs"] as? [Any])?.map { str($0) }.filter { !$0.isEmpty } ?? []
        video = str(d["video"])
        desc = str(d["desc"])
        contents = str(d["contents"])
        tags = (d["tags"] as? [Any])?.map { str($0) } ?? []
        barcode = str(d["barcode"])
        color = str(d["color"])
        best = (d["best"] as? Bool) ?? false
        trend = (d["trend"] as? Bool) ?? false
        featured = (d["featured"] as? Bool) ?? false
        createdAt = num(d["createdAt"])
        vidAt = num(d["vidAt"])
    }

    var isBundle: Bool { bundle || section == "packages" }
    var dozN: Int { dozenN > 0 ? dozenN : 12 }
    var halfN: Int { max(1, Int((Double(dozN) / 2).rounded())) }
    func pcsIn(_ u: Unit) -> Int { u == .dozen ? dozN : u == .half ? halfN : 1 }
    func priceOf(_ u: Unit) -> Double {
        let b = price
        switch u {
        case .dozen: return dozenPrice > 0 ? dozenPrice : b * Double(dozN)
        case .half:
            if halfPrice > 0 { return halfPrice }
            if dozenPrice > 0 { return (dozenPrice / Double(dozN) * Double(halfN)).rounded() }
            return b * Double(halfN)
        default: return b
        }
    }
    var sellUnits: [Unit] {
        if isBundle { return [.bundle] }
        if units == "half" { return [.half] }
        if units == "dozen" { return [.dozen] }
        return [.half, .dozen]
    }
    var allImages: [String] {
        var a = imgs
        if !img.isEmpty && !a.contains(img) { a.insert(img, at: 0) }
        return a
    }
    var discountPct: Int { oldPrice > price && oldPrice > 0 ? Int((100 - price / oldPrice * 100).rounded()) : 0 }
    var perPiece: Double { let u = sellUnits[0]; return priceOf(u) / Double(max(1, pcsIn(u))) }
    var bundleItems: [String] {
        contents.components(separatedBy: CharacterSet(charactersIn: "\n،")).map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
    }
    var hasVideo: Bool { VideoRef.parse(video) != nil }
}

/// Mirrors web parseVid(): only direct video files play natively; social links open externally.
enum VideoRef {
    case file(URL)
    case external(URL)
    static func parse(_ raw: String) -> VideoRef? {
        let u = raw.trimmingCharacters(in: .whitespaces)
        if u.isEmpty { return nil }
        let lower = u.lowercased()
        let isFile = [".mp4", ".webm", ".mov", ".m4v"].contains { lower.contains($0) } || u.hasPrefix("/v/")
        if isFile {
            let full = u.hasPrefix("/") ? "https://sultan-cosmetics-756ce.web.app" + u : u
            return URL(string: full).map { .file($0) }
        }
        let patterns = ["youtube.com/", "youtu.be/", "tiktok.com/", "instagram.com/", "t.me/"]
        if patterns.contains(where: { lower.contains($0) }), let url = URL(string: u) { return .external(url) }
        return nil
    }
}

struct StoreSettings {
    var storeName = "كوزمتك السلطان"
    var tagline = "مكياج وعناية بالبشرة"
    var whatsapp = "9647700076075"
    var telegram = ""
    var instagram = ""
    var facebook = ""
    var delivery: Double = 5000
    var minOrder: Double = 0
    var currency = "د.ع"
    var v2 = false
    var returnPolicy = ""
    var about = ""
    var hours = ""
    var address = ""
    var mapUrl = ""
    var loyal: [String: Any] = [:]

    mutating func apply(_ d: [String: Any]) {
        if let v = d["storeName"] as? String, !v.isEmpty { storeName = v }
        if let v = d["tagline"] as? String { tagline = v }
        if let v = d["whatsapp"] { whatsapp = str(v) }
        telegram = str(d["telegram"]); instagram = str(d["instagram"]); facebook = str(d["facebook"])
        if d["delivery"] != nil { delivery = num(d["delivery"]) }
        v2 = (d["v2"] as? Bool) ?? false
        minOrder = v2 ? num(d["minOrder"]) : 75000
        if let v = d["currency"] as? String, !v.isEmpty { currency = v }
        returnPolicy = str(d["returnPolicy"]); about = str(d["about"]); hours = str(d["hours"])
        address = str(d["address"]); mapUrl = str(d["mapUrl"])
        loyal = d["loyal"] as? [String: Any] ?? [:]
    }
    var loyalMin: Double { let v = num(loyal["min"]); return v > 0 ? v : 250000 }
    var loyalPct: Double { loyal["pct"] == nil ? 5 : num(loyal["pct"]) }
    var loyalEvery: Int { max(2, Int(num(loyal["every"])) > 0 ? Int(num(loyal["every"])) : 3) }
    var loyalFreeDelivery: Bool { (loyal["fd"] as? Bool) != false }
}

struct Coupon {
    var code: String, type: String, value: Double, minTotal: Double, expires: String, active: Bool
    init(d: [String: Any]) {
        code = str(d["code"]).uppercased(); type = str(d["type"]); value = num(d["value"])
        minTotal = num(d["minTotal"]); expires = str(d["expires"]); active = (d["active"] as? Bool) ?? false
    }
}

struct Banner: Identifiable {
    let id: String
    var title, eyebrow, btn, act, img: String
    var order: Double
    var active: Bool
    init(id: String, d: [String: Any]) {
        self.id = id
        title = str(d["title"]); eyebrow = str(d["eyebrow"]); btn = str(d["btn"]); act = str(d["act"]); img = str(d["img"])
        order = num(d["order"]); active = (d["active"] as? Bool) ?? true
    }
}

struct Notif: Identifiable {
    let id: String
    var title, body, productId: String
    var at: Double
    init(id: String, d: [String: Any]) {
        self.id = id
        title = str(d["title"]); body = str(d["body"]); productId = str(d["productId"]); at = num(d["at"])
    }
}

struct Review { var stars: Int; var text: String; var at: Double; var name: String; var uid: String }

// MARK: - Orders (same object shape the web app stores in orders/{uid}.list)
struct OrderItem {
    var id, name, unit, note: String
    var price: Double
    var q: Int
    var pcs: Int
    init(d: [String: Any]) {
        id = str(d["id"]); name = str(d["name"]); unit = str(d["unit"]); note = str(d["note"])
        price = num(d["price"]); q = Int(num(d["q"])); pcs = max(1, Int(num(d["pcs"])))
    }
    init(id: String, name: String, price: Double, q: Int, unit: String, pcs: Int, note: String) {
        self.id = id; self.name = name; self.price = price; self.q = q; self.unit = unit; self.pcs = pcs; self.note = note
    }
    var dict: [String: Any] {
        var d: [String: Any] = ["id": id, "name": name, "price": price, "q": q, "unit": unit, "pcs": pcs]
        if !note.isEmpty { d["note"] = note }
        return d
    }
}

struct Order: Identifiable {
    var id: String { no }
    var no, status, name, phone, city, area, addr, note, payLabel, coupon, wheel: String
    var lat: Double?, lng: Double?
    var items: [OrderItem]
    var units: Int
    var sub, disc, wheelDisc, loyalDisc, del, total, at: Double
    var loyal: Bool
    var raw: [String: Any]

    init(d: [String: Any]) {
        raw = d
        no = str(d["no"]); status = str(d["status"]).isEmpty ? "جديد" : str(d["status"])
        name = str(d["name"]); phone = str(d["phone"]); city = str(d["city"]); area = str(d["area"]); addr = str(d["addr"])
        note = str(d["note"]); payLabel = str(d["payLabel"]); coupon = str(d["coupon"]); wheel = str(d["wheel"])
        lat = d["lat"] == nil || d["lat"] is NSNull ? nil : num(d["lat"])
        lng = d["lng"] == nil || d["lng"] is NSNull ? nil : num(d["lng"])
        items = (d["items"] as? [[String: Any]] ?? []).map { OrderItem(d: $0) }
        units = Int(num(d["units"]))
        sub = num(d["sub"]); disc = num(d["disc"]); wheelDisc = num(d["wheelDisc"]); loyalDisc = num(d["loyalDisc"])
        del = num(d["del"]); total = num(d["total"]); at = num(d["at"])
        loyal = (d["loyal"] as? Bool) ?? false
    }
    static let statuses = ["جديد", "قيد التجهيز", "تم الشحن", "تم التوصيل", "ملغي"]
    var statusIndex: Int { Order.statuses.firstIndex(of: status) ?? 0 }
}

struct Customer: Codable, Equatable {
    var via = "guest"
    var name = ""
    var phone = ""
    var city = ""
    var area = ""
    var addr = ""
    var lat: Double? = nil
    var lng: Double? = nil
    var isGuest: Bool { via == "guest" || phone.isEmpty }
}

// MARK: - Catalog sections (same keys / names / sub-categories as web SECTIONS)
struct Section {
    let key: String, name: String, sub: String, cats: [String], g1: String, g2: String
}
let SECTIONS: [Section] = [
    .init(key: "makeup", name: "المكياج", sub: "وجه، عيون، شفاه، خدود", cats: ["الوجه","العيون","الشفاه","الخدود","الأدوات"], g1: "#FFE0EA", g2: "#FFB8CF"),
    .init(key: "skincare", name: "العناية", sub: "بشرة وجسم", cats: ["التنظيف","السيروم","الترطيب","واقي الشمس","الماسكات","الجسم"], g1: "#FFF1DD", g2: "#FFD9A8"),
    .init(key: "hair", name: "الشعر والأصباغ", sub: "شامبو وعناية وصبغات", cats: ["شامبو","بلسم وماسك","زيوت وسيروم","صبغات الشعر","تصفيف الشعر"], g1: "#FFF0DC", g2: "#F7D3A2"),
    .init(key: "perfume", name: "العطور", sub: "عطور ومعطرات", cats: ["عطور رجالية","عطور نسائية","بخاخات الجسم","معطرات الجو","البخور والدخون"], g1: "#F1E9FF", g2: "#D9C8FF"),
    .init(key: "men", name: "الرجالي", sub: "حلاقة ولحية وعناية", cats: ["الحلاقة","العناية باللحية","العناية الرجالية","شعر رجالي","مزيل العرق"], g1: "#E3F0FF", g2: "#BCD8FF"),
    .init(key: "nails", name: "الأظافر", sub: "طلاء وعناية وأدوات", cats: ["طلاء الأظافر","مزيل الطلاء","تقوية الأظافر","أدوات المانيكير","أظافر صناعية"], g1: "#FFE3E6", g2: "#FFC0C8"),
    .init(key: "oral", name: "الأسنان والفم", sub: "معجون وفرش وغسول", cats: ["معجون الأسنان","فرش الأسنان","غسول الفم","خيط الأسنان","تبييض الأسنان"], g1: "#E0F6FF", g2: "#B5E6F8"),
    .init(key: "packages", name: "البكجات", sub: "بكجات جاهزة بسعر واحد", cats: ["بكجات الهدايا","بكجات العناية","بكجات السهرة"], g1: "#FFE4EE", g2: "#FFC4D8"),
    .init(key: "feet", name: "القدمين", sub: "كريمات وبديكير", cats: ["كريمات القدم","مقشرات القدم","أدوات البديكير"], g1: "#E2F7EF", g2: "#BDEBDA"),
]
func sectionFor(_ key: String) -> Section? { SECTIONS.first { $0.key == key } }

/// Default section photos shipped on the website (/sec/*.webp), overridable by admin (settings/sections).
func sectionImageURL(_ key: String, overrides: [String: [String: Any]]) -> URL? {
    let ov = overrides[key] ?? [:]
    if let s = ov["img"] as? String, !s.isEmpty { return URL(string: s) }
    if (ov["noDef"] as? Bool) == true { return nil }
    if sectionFor(key) != nil { return URL(string: "https://sultan-cosmetics-756ce.web.app/sec/\(key).webp?v=1") }
    return nil
}

enum Iraq {
    static let map: [String: [String]] = {
        guard let url = Bundle.main.url(forResource: "iraq", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let d = try? JSONSerialization.jsonObject(with: data) as? [String: [String]] else { return [:] }
        return d
    }()
    static let order = ["بغداد","البصرة","نينوى","أربيل","السليمانية","دهوك","كركوك","الأنبار","صلاح الدين","ديالى","بابل","كربلاء","النجف","واسط","القادسية","المثنى","ذي قار","ميسان"]
}

enum BrandLogos {
    static let map: [String: String] = {
        guard let url = Bundle.main.url(forResource: "brandlogos", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let d = try? JSONSerialization.jsonObject(with: data) as? [String: String] else { return [:] }
        return d
    }()
}

/// Normalises Arabic text for search, like the web normQ().
func normQ(_ s: String) -> String {
    var t = s.lowercased()
    let rep: [(String, String)] = [("أ","ا"),("إ","ا"),("آ","ا"),("ة","ه"),("ى","ي"),("ؤ","و"),("ئ","ي"),("ـ","")]
    for (a, b) in rep { t = t.replacingOccurrences(of: a, with: b) }
    return t.trimmingCharacters(in: .whitespaces)
}

/// Iraqi phone normaliser like web iqPhone(): Arabic digits → Western, keep digits, 964… → 0…
func iqPhone(_ s: String) -> String {
    var out = ""
    for ch in s {
        if let v = ch.unicodeScalars.first?.value {
            if (0x0660...0x0669).contains(v) { out += String(v - 0x0660); continue }
            if (0x06F0...0x06F9).contains(v) { out += String(v - 0x06F0); continue }
        }
        if ch.isASCII && ch.isNumber { out.append(ch) }
    }
    if out.hasPrefix("00964") { out = "0" + out.dropFirst(5) }
    else if out.hasPrefix("964") { out = "0" + out.dropFirst(3) }
    else if out.hasPrefix("7") && out.count == 10 { out = "0" + out }
    return out
}
func isIraqiMobile(_ s: String) -> Bool { s.count == 11 && s.hasPrefix("07") && s.allSatisfy(\.isNumber) }

func dayKey(_ d: Date = Date()) -> String {
    let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.dateFormat = "yyyy-MM-dd"
    return f.string(from: d)
}

func waURL(_ phone: String, _ text: String) -> URL? {
    var digits = phone.filter(\.isNumber)
    if digits.hasPrefix("0") { digits = "964" + digits.dropFirst() }
    let q = text.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? ""
    return URL(string: "https://wa.me/\(digits)?text=\(q)")
}
