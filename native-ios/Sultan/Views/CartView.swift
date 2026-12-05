import SwiftUI
import MapKit
import CoreLocation

struct CartView: View {
    @EnvironmentObject var store: AppStore
    @State private var note = ""
    @State private var couponInput = ""
    @State private var sending = false
    @State private var pick: PickKind? = nil
    @State private var showMap = false

    enum PickKind: Identifiable { case city, area; var id: Int { self == .city ? 0 : 1 } }

    var body: some View {
        let t = store.totals()
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                if let no = store.justOrdered {
                    done(no)
                } else if t.lines.isEmpty {
                    EmptyState(icon: "bag", title: store.tr("cartEmpty"), text: store.tr("cartEmptyText")).padding(.top, 60)
                    Button(store.tr("browse")) { store.goHome() }.buttonStyle(PillButton()).padding(.horizontal, 60)
                } else {
                    Text(store.tr("cart") + " · \(Set(t.lines.map(\.product.id)).count) " + store.tr("productsWord"))
                        .font(.system(size: 22, weight: .heavy)).padding(.horizontal, 16).padding(.top, 10)
                    lines(t)
                    deliveryForm()
                    payment(t)
                    summary(t)
                    if t.short > 0 {
                        Text(store.tr("minOrder") + " " + store.money(t.minOrder) + " · " + store.tr("remaining") + " " + store.money(t.short))
                            .font(.system(size: 13, weight: .semibold)).foregroundColor(T.danger).padding(.horizontal, 16)
                    }
                    Button {
                        sending = true
                        Task { _ = await store.placeOrder(note: note); sending = false }
                    } label: {
                        HStack { Text(sending ? store.tr("sending") : store.tr("placeOrder")); Spacer(); Text(store.money(t.total)).monospacedDigit() }
                    }
                    .buttonStyle(PillButton()).disabled(t.short > 0 || sending).padding(.horizontal, 16)
                }
            }.padding(.bottom, 24)
        }
        .background(T.bg)
        .navigationBarHidden(true)
        .sheet(item: $pick) { k in
            PickerSheet(title: k == .city ? store.tr("governorate") : store.tr("area"),
                        options: k == .city ? Iraq.order : (Iraq.map[store.customer.city] ?? [])) { v in
                if k == .city { if store.customer.city != v { store.customer.area = "" }; store.customer.city = v; pick = nil
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { pick = .area } }
                else { store.customer.area = v; pick = nil }
            }
        }
        .sheet(isPresented: $showMap) { LocationPickerSheet() }
    }

    private func done(_ no: String) -> some View {
        VStack(spacing: 14) {
            Image(systemName: "checkmark").font(.system(size: 36, weight: .heavy)).foregroundColor(.white)
                .frame(width: 84, height: 84).background(T.ok).clipShape(Circle())
            Text(store.tr("orderReceived")).font(.system(size: 22, weight: .heavy))
            Text(store.tr("orderNo") + " #\(no)").font(.system(size: 15, weight: .bold)).monospacedDigit()
            Text(store.tr("orderDoneText")).font(.system(size: 14)).foregroundColor(T.muted).multilineTextAlignment(.center)
            HStack {
                Button(store.tr("backToProducts")) { store.justOrdered = nil; store.goHome() }.buttonStyle(PillButton(filled: false))
                Button(store.tr("myOrders")) { store.justOrdered = nil; store.tab = .account; store.accountPath = [.orders] }.buttonStyle(PillButton())
            }
        }.padding(24).padding(.top, 40)
    }

    private func lines(_ t: Totals) -> some View {
        let groups = Dictionary(grouping: t.lines, by: \.product.id)
        let ids = t.lines.map(\.product.id).reduce(into: [String]()) { if !$0.contains($1) { $0.append($1) } }
        return VStack(spacing: 10) {
            ForEach(ids, id: \.self) { pid in
                if let ls = groups[pid], let p = ls.first?.product {
                    VStack(alignment: .leading, spacing: 6) {
                        HStack(spacing: 10) {
                            ProductImage(p: p).frame(width: 52, height: 52).clipShape(RoundedRectangle(cornerRadius: 12))
                            VStack(alignment: .leading, spacing: 4) {
                                Text(p.name).font(.system(size: 14, weight: .bold)).lineLimit(2)
                                TextField(store.tr("itemNote"), text: Binding(get: { store.inote[p.id] ?? "" }, set: { store.inote[p.id] = $0 }))
                                    .font(.system(size: 12.5)).foregroundColor(T.muted)
                            }
                        }
                        ForEach(ls) { l in
                            HStack {
                                Text(store.tr(l.unit.nameKey)).font(.system(size: 13, weight: .semibold))
                                Text(store.money(l.product.priceOf(l.unit))).font(.system(size: 12)).foregroundColor(T.muted)
                                Spacer()
                                Text(store.money(r2(l.product.priceOf(l.unit) * Double(l.q)))).font(.system(size: 13, weight: .bold)).monospacedDigit()
                                Stepper2(q: l.q, small: true, onDec: { store.dec(l.product, l.unit) }, onInc: { store.inc(l.product, l.unit) })
                            }
                        }
                    }.panel()
                }
            }
        }.padding(.horizontal, 16)
    }

    /// Request #8: this is where a guest gives name + phone — only when they place their first order.
    private func deliveryForm() -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(store.tr("delivery")).font(.system(size: 17, weight: .heavy))
            field(store.tr("name"), text: $store.customer.name)
            field(store.tr("phone"), text: $store.customer.phone, keyboard: .phonePad, placeholder: "07xxxxxxxxx")
            HStack {
                pickerField(store.tr("governorate"), value: store.customer.city) { pick = .city }
                pickerField(store.tr("area"), value: store.customer.area) { pick = store.customer.city.isEmpty ? .city : .area }
            }
            field(store.tr("landmark"), text: $store.customer.addr)
            // Request #5: location is optional
            HStack {
                Text(store.customer.lat != nil ? "📍 " + store.tr("locationSet") : "📍 " + store.tr("locationOptional"))
                    .font(.system(size: 13, weight: .semibold))
                Spacer()
                Button(store.customer.lat != nil ? store.tr("edit") : store.tr("setLocation")) { showMap = true }
                    .font(.system(size: 13, weight: .bold)).padding(.horizontal, 12).padding(.vertical, 7)
                    .background(T.soft).clipShape(Capsule()).foregroundColor(T.pinkText)
            }
            .padding(10).background(store.customer.lat != nil ? T.ok.opacity(0.08) : T.bg).clipShape(RoundedRectangle(cornerRadius: T.rSm))
            TextField(store.tr("orderNote"), text: $note, axis: .vertical).lineLimit(2...4)
                .padding(10).background(T.bg).clipShape(RoundedRectangle(cornerRadius: T.rSm))
        }.panel().padding(.horizontal, 16)
    }

    private func payment(_ t: Totals) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(store.tr("payment")).font(.system(size: 17, weight: .heavy))
            Text("💵 " + store.tr("cod")).font(.system(size: 14, weight: .bold))
            if store.F("coupons") {
                if let c = t.coupon {
                    HStack {
                        Text(c.code + " ✓").font(.system(size: 13, weight: .bold)).foregroundColor(T.ok)
                        Spacer()
                        Button(store.tr("remove")) { store.couponCode = nil }.foregroundColor(T.danger)
                    }
                } else {
                    HStack {
                        TextField(store.tr("couponCode"), text: $couponInput).textInputAutocapitalization(.characters)
                            .padding(10).background(T.bg).clipShape(RoundedRectangle(cornerRadius: T.rSm))
                        Button(store.tr("apply")) {
                            let (c, err) = store.couponCheck(couponInput, sub: t.sub)
                            if let c { store.couponCode = c.code; store.show(store.tr("couponOn")) } else { store.show(err ?? "") }
                        }.font(.system(size: 14, weight: .bold)).padding(.horizontal, 14).padding(.vertical, 10)
                            .background(T.plum).foregroundColor(T.onPlum).clipShape(Capsule())
                    }
                }
            }
            if t.loyal {
                Text("💳 " + store.tr("loyaltyOrder")).font(.system(size: 13, weight: .semibold)).foregroundColor(T.pinkText)
            }
        }.panel().padding(.horizontal, 16)
    }

    private func summary(_ t: Totals) -> some View {
        VStack(spacing: 8) {
            row(store.tr("subtotal") + " (\(t.units) " + store.tr("pcs") + ")", store.money(t.sub))
            if t.disc > 0 { row(store.tr("discount"), "− " + store.money(t.disc), color: T.ok) }
            if t.loyalDisc > 0 { row(store.tr("loyaltyDisc"), "− " + store.money(t.loyalDisc), color: T.ok) }
            row(store.tr("deliveryFee"), t.del > 0 ? store.money(t.del) : store.tr("free"))
            Divider()
            row(store.tr("total"), store.money(t.total), bold: true)
        }.panel().padding(.horizontal, 16)
    }

    private func row(_ a: String, _ b: String, color: Color = T.fg, bold: Bool = false) -> some View {
        HStack { Text(a); Spacer(); Text(b).monospacedDigit() }
            .font(.system(size: bold ? 17 : 14, weight: bold ? .heavy : .regular)).foregroundColor(color)
    }

    private func field(_ label: String, text: Binding<String>, keyboard: UIKeyboardType = .default, placeholder: String = "") -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(label).font(.system(size: 12.5, weight: .semibold)).foregroundColor(T.muted)
            TextField(placeholder, text: text).keyboardType(keyboard)
                .padding(11).background(T.bg).clipShape(RoundedRectangle(cornerRadius: T.rSm))
                .overlay(RoundedRectangle(cornerRadius: T.rSm).stroke(T.line))
        }
    }

    private func pickerField(_ label: String, value: String, action: @escaping () -> Void) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(label).font(.system(size: 12.5, weight: .semibold)).foregroundColor(T.muted)
            Button(action: action) {
                HStack { Text(value.isEmpty ? store.tr("choose") : value).foregroundColor(value.isEmpty ? T.muted : T.fg); Spacer(); Image(systemName: "chevron.down").foregroundColor(T.muted) }
                    .padding(11).background(T.bg).clipShape(RoundedRectangle(cornerRadius: T.rSm))
                    .overlay(RoundedRectangle(cornerRadius: T.rSm).stroke(T.line))
            }.buttonStyle(.plain)
        }
    }
}

struct PickerSheet: View {
    @EnvironmentObject var store: AppStore
    let title: String
    let options: [String]
    let onPick: (String) -> Void
    @State private var q = ""
    var body: some View {
        NavigationStack {
            List(options.filter { q.isEmpty || normQ($0).contains(normQ(q)) }, id: \.self) { o in
                Button(o) { onPick(o) }.foregroundColor(T.fg)
            }
            .searchable(text: $q, prompt: store.tr("search"))
            .navigationTitle(title).navigationBarTitleDisplayMode(.inline)
        }
        .presentationDetents([.medium, .large])
        .environment(\.layoutDirection, store.isRTL ? .rightToLeft : .leftToRight)
    }
}

// MARK: - Optional map pin (request #5)
final class LocationFetcher: NSObject, ObservableObject, CLLocationManagerDelegate {
    private let m = CLLocationManager()
    @Published var coord: CLLocationCoordinate2D?
    override init() { super.init(); m.delegate = self }
    func request() { m.requestWhenInUseAuthorization(); m.requestLocation() }
    func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) { coord = locations.last?.coordinate }
    func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {}
    func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        if manager.authorizationStatus == .authorizedWhenInUse || manager.authorizationStatus == .authorizedAlways { manager.requestLocation() }
    }
}

struct LocationPickerSheet: View {
    @EnvironmentObject var store: AppStore
    @Environment(\.dismiss) var dismiss
    @StateObject private var loc = LocationFetcher()
    @State private var region = MKCoordinateRegion(center: CLLocationCoordinate2D(latitude: 33.3152, longitude: 44.3661),
                                                   span: MKCoordinateSpan(latitudeDelta: 0.08, longitudeDelta: 0.08))
    var body: some View {
        NavigationStack {
            ZStack {
                Map(coordinateRegion: $region, showsUserLocation: true).ignoresSafeArea(edges: .bottom)
                Image(systemName: "mappin").font(.system(size: 38, weight: .bold)).foregroundColor(T.pinkText).offset(y: -18)
                VStack {
                    Spacer()
                    HStack {
                        Button { loc.request() } label: { Label(store.tr("myLocation"), systemImage: "location.fill") }.buttonStyle(PillButton(filled: false))
                        Button(store.tr("saveLocation")) {
                            store.customer.lat = (region.center.latitude * 1e6).rounded() / 1e6
                            store.customer.lng = (region.center.longitude * 1e6).rounded() / 1e6
                            store.show(store.tr("locationSaved")); dismiss()
                        }.buttonStyle(PillButton())
                    }.padding(16)
                }
            }
            .navigationTitle(store.tr("setLocation")).navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(store.tr("close")) { dismiss() } }
                if store.customer.lat != nil {
                    ToolbarItem(placement: .destructiveAction) {
                        Button(store.tr("remove")) { store.customer.lat = nil; store.customer.lng = nil; dismiss() }
                    }
                }
            }
            .onReceive(loc.$coord) { c in if let c { region.center = c } }
            .onAppear {
                if let la = store.customer.lat, let ln = store.customer.lng { region.center = .init(latitude: la, longitude: ln) }
            }
        }
    }
}
