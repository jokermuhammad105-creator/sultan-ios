import SwiftUI

struct AccountView: View {
    @EnvironmentObject var store: AppStore
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                HStack(spacing: 12) {
                    Image(systemName: "person.fill").font(.system(size: 24)).foregroundColor(T.pinkText)
                        .frame(width: 56, height: 56).background(T.soft).clipShape(Circle())
                    VStack(alignment: .leading, spacing: 2) {
                        Text(store.customer.name.isEmpty ? store.tr("guest") : store.customer.name).font(.system(size: 20, weight: .heavy))
                        Text(store.customer.isGuest ? store.tr("guestHint") : store.customer.phone).font(.system(size: 13)).foregroundColor(T.muted)
                    }
                    Spacer()
                }.padding(.horizontal, 16).padding(.top, 12)

                if store.F("loyalty") { LoyaltyCard().padding(.horizontal, 16) }

                VStack(spacing: 0) {
                    entry("list.bullet.rectangle", store.tr("myOrders"), store.tr("myOrdersSub")) { store.open(.orders) }
                    Divider()
                    entry("heart", store.tr("favorites"), "\(store.favs.count)") { store.open(.favorites) }
                    Divider()
                    entry("bell", store.tr("notifications"), store.unreadNotifs > 0 ? "\(store.unreadNotifs)" : "") { store.open(.notifications) }
                    Divider()
                    entry("gearshape", store.tr("settings"), store.tr("settingsSub")) { store.open(.settings) }
                }.panel().padding(.horizontal, 16)

                if let last = store.myOrders.sorted(by: { $0.at > $1.at }).first {
                    Text(store.tr("lastOrder")).font(.system(size: 17, weight: .heavy)).padding(.horizontal, 16)
                    OrderCard(o: last).padding(.horizontal, 16)
                }
            }.padding(.bottom, 24)
        }
        .background(T.bg).navigationBarHidden(true)
    }

    private func entry(_ icon: String, _ title: String, _ sub: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 12) {
                Image(systemName: icon).foregroundColor(T.pinkText).frame(width: 34, height: 34).background(T.soft).clipShape(Circle())
                VStack(alignment: .leading, spacing: 1) {
                    Text(title).font(.system(size: 15, weight: .bold)).foregroundColor(T.fg)
                    if !sub.isEmpty { Text(sub).font(.system(size: 12)).foregroundColor(T.muted).lineLimit(1) }
                }
                Spacer()
                Image(systemName: "chevron.forward").foregroundColor(T.muted)
            }.padding(.vertical, 10).contentShape(Rectangle())
        }.buttonStyle(.plain)
    }
}

struct LoyaltyCard: View {
    @EnvironmentObject var store: AppStore
    var body: some View {
        let E = store.settings.loyalEvery, n = store.loyalCount % E
        VStack(alignment: .leading, spacing: 8) {
            Text("💳 " + store.tr("loyaltyCard")).font(.system(size: 16, weight: .heavy))
            HStack(spacing: 8) {
                ForEach(0..<E, id: \.self) { i in
                    ZStack {
                        Circle().fill(i < n ? T.pinkText : T.soft)
                        Text(i == E - 1 ? "🎁" : i < n ? "✓" : "").foregroundColor(.white).font(.system(size: 14, weight: .bold))
                    }.frame(width: 34, height: 34)
                }
            }
            Text(String(format: store.tr("loyaltyRule"), "\(E)", store.money(store.settings.loyalMin), "\(Int(store.settings.loyalPct))"))
                .font(.system(size: 12)).foregroundColor(T.muted)
        }.frame(maxWidth: .infinity, alignment: .leading).panel()
    }
}

struct OrdersView: View {
    @EnvironmentObject var store: AppStore
    @Environment(\.dismiss) var dismiss
    var body: some View {
        let list = store.myOrders.sorted { $0.at > $1.at }
        return ZStack(alignment: .topLeading) {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    Color.clear.frame(height: 50)
                    Text(store.tr("myOrders")).font(.system(size: 22, weight: .heavy)).padding(.horizontal, 16)
                    if list.isEmpty { EmptyState(icon: "list.bullet.rectangle", title: store.tr("noOrders"), text: "") }
                    ForEach(list) { OrderCard(o: $0).padding(.horizontal, 16) }
                }.padding(.bottom, 24)
            }
            FloatingBack(title: store.tr("back")) { dismiss() }.padding(.leading, 16).padding(.top, 6)
        }.background(T.bg).navigationBarHidden(true)
    }
}

struct OrderCard: View {
    @EnvironmentObject var store: AppStore
    let o: Order
    @State private var open = false
    var body: some View {
        let si = o.statusIndex
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("#" + o.no).font(.system(size: 15, weight: .heavy)).monospacedDigit()
                Spacer()
                Text(o.status).font(.system(size: 12, weight: .bold)).padding(.horizontal, 10).padding(.vertical, 4)
                    .background(statusColor(si).opacity(0.15)).foregroundColor(statusColor(si)).clipShape(Capsule())
            }
            Text(Date(timeIntervalSince1970: o.at / 1000).formatted(date: .abbreviated, time: .shortened))
                .font(.system(size: 12)).foregroundColor(T.muted)
            DisclosureGroup(isExpanded: $open) {
                VStack(spacing: 8) {
                    ForEach(Array(o.items.enumerated()), id: \.offset) { _, i in
                        HStack(spacing: 8) {
                            if let p = store.byId(i.id) { ProductImage(p: p).frame(width: 38, height: 38).clipShape(RoundedRectangle(cornerRadius: 8)) }
                            VStack(alignment: .leading, spacing: 1) {
                                Text(i.name).font(.system(size: 13, weight: .bold)).lineLimit(1)
                                Text("\(i.q) × \(i.unit) · \(store.money(i.price))").font(.system(size: 11.5)).foregroundColor(T.muted)
                            }
                            Spacer()
                            Text(store.money(r2(i.price * Double(i.q)))).font(.system(size: 13, weight: .bold)).monospacedDigit()
                        }
                    }
                    Divider()
                    line(store.tr("subtotal"), store.money(o.sub))
                    if o.disc > 0 { line(store.tr("discount"), "− " + store.money(o.disc)) }
                    if o.loyalDisc > 0 { line(store.tr("loyaltyDisc"), "− " + store.money(o.loyalDisc)) }
                    line(store.tr("deliveryFee"), o.del > 0 ? store.money(o.del) : store.tr("free"))
                }.padding(.top, 6)
            } label: {
                Text(store.tr("details") + " · \(o.items.count) " + store.tr("productsWord")).font(.system(size: 13.5, weight: .semibold)).foregroundColor(T.fg)
            }
            HStack {
                Text(store.money(o.total)).font(.system(size: 17, weight: .heavy)).foregroundColor(T.pinkText).monospacedDigit()
                Spacer()
                Text(o.payLabel).font(.system(size: 12)).foregroundColor(T.muted)
            }
            if si < 4 {
                HStack(spacing: 4) { ForEach(0..<4, id: \.self) { i in Capsule().fill(i <= si ? T.pinkText : T.soft).frame(height: 5) } }
                HStack { ForEach(Order.statuses.prefix(4), id: \.self) { Text($0).font(.system(size: 10)).foregroundColor(T.muted).frame(maxWidth: .infinity) } }
            }
            HStack(spacing: 8) {
                // Request #1: printable invoice
                Button { Invoice.print(o, store: store) } label: { Label(store.tr("printInvoice"), systemImage: "printer") }
                    .buttonStyle(PillButton(filled: false))
                Button {
                    if let u = waURL(store.settings.whatsapp, Invoice.text(o, store: store.settings, toStore: true)) { UIApplication.shared.open(u) }
                } label: { Label(store.tr("sendInvoice"), systemImage: "message") }
                    .buttonStyle(PillButton(filled: false))
            }
        }.panel()
    }
    private func line(_ a: String, _ b: String) -> some View {
        HStack { Text(a); Spacer(); Text(b).monospacedDigit() }.font(.system(size: 13))
    }
    private func statusColor(_ i: Int) -> Color { [Color(hex: "#C27A12"), Color(hex: "#3E7CB1"), Color(hex: "#7B49C4"), T.ok, T.danger][min(i, 4)] }
}

struct SettingsView: View {
    @EnvironmentObject var store: AppStore
    @Environment(\.dismiss) var dismiss
    @State private var pushOn = false
    @State private var confirmDelete = false
    @State private var showPolicy = false

    var body: some View {
        ZStack(alignment: .topLeading) {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    Color.clear.frame(height: 50)
                    Text(store.tr("settings")).font(.system(size: 22, weight: .heavy)).padding(.horizontal, 16)
                    VStack(spacing: 0) {
                        HStack {
                            Label(store.tr("language"), systemImage: "globe")
                            Spacer()
                            Picker("", selection: $store.lang) {
                                Text("العربية").tag("ar"); Text("کوردی").tag("ku"); Text("English").tag("en")
                            }.pickerStyle(.menu)
                        }.padding(.vertical, 6)
                        Divider()
                        Toggle(isOn: Binding(get: { pushOn }, set: { v in
                            Task { pushOn = await PushManager.shared.setEnabled(v) }
                        })) { Label(store.tr("notifications"), systemImage: "bell") }
                            .tint(T.pinkText).padding(.vertical, 6)
                    }.panel().padding(.horizontal, 16)

                    VStack(spacing: 0) {
                        link("heart.circle", store.tr("aboutUs")) { store.show(store.settings.about.isEmpty ? store.settings.tagline : store.settings.about) }
                        Divider()
                        link("arrow.uturn.backward.circle", store.tr("returnPolicy")) { showPolicy = true }
                        Divider()
                        link("lock.circle", store.tr("privacy")) { UIApplication.shared.open(URL(string: "https://sultan-cosmetics-756ce.web.app/privacy.html")!) }
                        Divider()
                        link("message.circle", store.tr("whatsappUs")) { if let u = waURL(store.settings.whatsapp, "مرحبا") { UIApplication.shared.open(u) } }
                    }.panel().padding(.horizontal, 16)

                    VStack(spacing: 0) {
                        if !store.customer.isGuest {
                            link("rectangle.portrait.and.arrow.right", store.tr("logout")) {
                                store.customer = Customer(); store.show(store.tr("loggedOut"))
                            }
                            Divider()
                        }
                        link("trash", store.tr("deleteAcct"), danger: true) { confirmDelete = true }
                    }.panel().padding(.horizontal, 16)

                    VStack(spacing: 0) {
                        link("hammer", store.tr("developer") + " · King") {
                            if let u = waURL("07700076075", "مرحبا King 👋") { UIApplication.shared.open(u) }
                        }
                    }.panel().padding(.horizontal, 16)

                    Text(store.settings.storeName + " · " + store.tr("version") + " 2.0").font(.system(size: 12)).foregroundColor(T.muted)
                        .frame(maxWidth: .infinity)
                }.padding(.bottom, 24)
            }
            FloatingBack(title: store.tr("backAccount")) { dismiss() }.padding(.leading, 16).padding(.top, 6)
        }
        .background(T.bg).navigationBarHidden(true)
        .task { pushOn = await PushManager.shared.isOn() }
        .alert(store.tr("deleteAcct"), isPresented: $confirmDelete) {
            Button(store.tr("deleteConfirm"), role: .destructive) { Task { await store.deleteAccount() } }
            Button(store.tr("cancel"), role: .cancel) {}
        } message: { Text(store.tr("deleteText")) }
        .sheet(isPresented: $showPolicy) {
            ScrollView { Text(store.settings.returnPolicy).padding(20).frame(maxWidth: .infinity, alignment: .leading) }
                .presentationDetents([.medium, .large])
        }
    }

    private func link(_ icon: String, _ title: String, danger: Bool = false, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack { Label(title, systemImage: icon).foregroundColor(danger ? T.danger : T.fg); Spacer(); Image(systemName: "chevron.forward").foregroundColor(T.muted) }
                .padding(.vertical, 10).contentShape(Rectangle())
        }.buttonStyle(.plain)
    }
}
