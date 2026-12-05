import UIKit
import WebKit

/// Request #1: printable invoice (store logo + name, product photos in the table, totals).
enum Invoice {
    /// Same text the web app sends on WhatsApp (invoiceText).
    static func text(_ o: Order, store s: StoreSettings, toStore: Bool) -> String {
        let m = { (n: Double) in Money.fmt(n, currency: s.currency) }
        let date = Date(timeIntervalSince1970: o.at / 1000).formatted(date: .numeric, time: .shortened)
        var L = ["🧾 فاتورة \(s.storeName)", "رقم الطلبية: #\(o.no)", "التاريخ: \(date)", "",
                 "الاسم: \(o.name)", "الهاتف: \(o.phone)", "العنوان: \(o.city) - \(o.area)\(o.addr.isEmpty ? "" : " - " + o.addr)"]
        if let la = o.lat, let ln = o.lng { L.append("الموقع: https://maps.google.com/?q=\(la),\(ln)") }
        L.append(""); L.append("المنتجات:")
        for i in o.items {
            L.append("• \(i.name) — \(i.q) × \(i.unit)\(i.pcs > 1 ? " (\(i.q * i.pcs) قطعة)" : "") = \(m(r2(i.price * Double(i.q))))\(i.note.isEmpty ? "" : "\n   📝 " + i.note)")
        }
        L.append(""); L.append("المجموع: \(m(o.sub))")
        if o.disc > 0 { L.append("الخصم\(o.coupon.isEmpty ? "" : " (\(o.coupon))"): − \(m(o.disc))") }
        if o.loyalDisc > 0 { L.append("خصم بطاقة الولاء: − \(m(o.loyalDisc))") }
        L.append("التوصيل: \(o.del > 0 ? m(o.del) : "مجاني")")
        L.append("الإجمالي: \(m(o.total))")
        L.append("الدفع: \(o.payLabel)")
        L.append("الحالة: \(o.status)")
        if !o.note.isEmpty { L.append("ملاحظات: \(o.note)") }
        L.append(""); L.append(toStore ? "🛍️ طلب من تطبيق المتجر" : "شكراً لتسوقك ويانا 💕")
        return L.joined(separator: "\n")
    }

    @MainActor static func html(_ o: Order, store: AppStore) -> String {
        let s = store.settings
        let e = { (x: String) in x.replacingOccurrences(of: "&", with: "&amp;").replacingOccurrences(of: "<", with: "&lt;").replacingOccurrences(of: ">", with: "&gt;") }
        let logo = UIImage(named: "StoreLogo")?.pngData()?.base64EncodedString() ?? ""
        let rows = o.items.map { i -> String in
            let img = store.byId(i.id)?.img ?? ""
            let cell = img.isEmpty ? "" : "<img src=\"\(e(img))\">"
            return "<tr><td class=ii>\(cell)</td><td>\(e(i.name))\(i.note.isEmpty ? "" : "<br><small>📝 \(e(i.note))</small>")</td><td class=n>\(i.q) × \(e(i.unit))</td><td class=n>\(store.money(r2(i.price * Double(i.q))))</td></tr>"
        }.joined()
        func tr(_ a: String, _ b: String, _ cls: String = "") -> String { "<tr class=\"\(cls)\"><td>\(a)</td><td class=n>\(b)</td></tr>" }
        var sums = tr("المجموع", store.money(o.sub))
        if o.disc > 0 { sums += tr("الخصم\(o.coupon.isEmpty ? "" : " (\(e(o.coupon)))")", "− " + store.money(o.disc)) }
        if o.loyalDisc > 0 { sums += tr("خصم الولاء", "− " + store.money(o.loyalDisc)) }
        sums += tr("التوصيل", o.del > 0 ? store.money(o.del) : "مجاني")
        sums += tr("الإجمالي", store.money(o.total), "tot")
        let date = Date(timeIntervalSince1970: o.at / 1000).formatted(date: .numeric, time: .shortened)
        return """
        <!doctype html><html dir="rtl" lang="ar"><head><meta charset="utf-8"><style>
        body{font-family:-apple-system,'Geeza Pro',sans-serif;color:#000;margin:24px;direction:rtl}
        .h{display:flex;align-items:center;gap:14px;border-bottom:2px solid #000;padding-bottom:10px;margin-bottom:10px}
        .h img{width:64px;height:64px;border-radius:14px;object-fit:cover}
        h1{margin:0;font-size:22px}.h p{margin:2px 0 0;font-size:13px}
        .m{font-size:13px;margin:4px 0}
        table{width:100%;border-collapse:collapse}
        .t{margin-top:12px}.t th,.t td{border:1px solid #999;padding:6px 8px;font-size:12.5px;text-align:right}
        .t td.ii{width:48px}.t td.ii img{width:44px;height:44px;object-fit:contain}
        .s{margin-top:10px}.s td{padding:4px 8px;font-size:13px}
        .s tr.tot td{font-weight:800;font-size:16px;border-top:2px solid #000}
        .n{white-space:nowrap}
        .f{font-size:12.5px;margin-top:14px;text-align:center}
        </style></head><body>
        <div class="h"><img src="data:image/png;base64,\(logo)"><div><h1>\(e(s.storeName))</h1><p>\(e(s.tagline))</p></div></div>
        <p class="m">🧾 فاتورة — رقم الطلبية #\(e(o.no)) · \(date)</p>
        <p class="m">الزبون: \(e(o.name)) · \(e(o.phone))<br>\(e(o.city)) - \(e(o.area))\(o.addr.isEmpty ? "" : " - " + e(o.addr))</p>
        <table class="t"><thead><tr><th></th><th>المنتج</th><th>الكمية</th><th>السعر</th></tr></thead><tbody>\(rows)</tbody></table>
        <table class="s">\(sums)</table>
        \(o.note.isEmpty ? "" : "<p class=m>ملاحظات: \(e(o.note))</p>")
        <p class="f">شكراً لتسوقكم من \(e(s.storeName)) 💕</p>
        </body></html>
        """
    }

    private static var loader: Loader?

    @MainActor static func print(_ o: Order, store: AppStore) {
        let l = Loader(name: "فاتورة \(o.no)")
        loader = l
        l.start(html: html(o, store: store))
    }

    /// Loads the HTML (so product photos download) and then opens the iOS print dialog.
    @MainActor final class Loader: NSObject, WKNavigationDelegate {
        let web = WKWebView(frame: CGRect(x: 0, y: 0, width: 800, height: 1100))
        let name: String
        init(name: String) { self.name = name; super.init(); web.navigationDelegate = self }
        func start(html: String) { web.loadHTMLString(html, baseURL: URL(string: "https://sultan-cosmetics-756ce.web.app/")) }
        func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
            // small delay so remote images finish decoding
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) {
                let info = UIPrintInfo(dictionary: nil)
                info.outputType = .general
                info.jobName = self.name
                let pc = UIPrintInteractionController.shared
                pc.printInfo = info
                pc.printFormatter = webView.viewPrintFormatter()
                pc.present(animated: true) { _, _, _ in Invoice.loader = nil }
            }
        }
    }
}
