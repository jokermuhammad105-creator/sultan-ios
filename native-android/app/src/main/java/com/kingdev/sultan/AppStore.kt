package com.kingdev.sultan

import android.content.Context
import android.content.Intent
import android.content.SharedPreferences
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateListOf
import androidx.compose.runtime.mutableStateMapOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import com.google.firebase.auth.FirebaseAuth
import com.google.firebase.firestore.FirebaseFirestore
import com.google.firebase.firestore.Query
import com.google.firebase.firestore.SetOptions
import com.google.firebase.messaging.FirebaseMessaging
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import kotlinx.coroutines.tasks.await
import org.json.JSONArray
import org.json.JSONObject
import kotlin.math.max
import kotlin.math.min
import kotlin.math.roundToLong

enum class Tab { HOME, CATS, REELS, CART, ACCOUNT }

sealed class Route {
    data class ProductR(val id: String) : Route()
    data class SectionR(val key: String) : Route()
    data class BrandR(val name: String) : Route()
    data class SearchR(val q: String) : Route()
    data object Brands : Route()
    data object Settings : Route()
    data object Orders : Route()
    data object Favorites : Route()
    data object Notifications : Route()
}

data class CartLine(val key: String, val product: Product, val unit: SellUnit, val q: Int)
data class Totals(
    val lines: List<CartLine> = emptyList(), val sub: Double = 0.0, val disc: Double = 0.0, val coupon: Coupon? = null,
    val loyal: Boolean = false, val loyalDisc: Double = 0.0, val del: Double = 0.0, val total: Double = 0.0,
    val units: Int = 0, val minOrder: Double = 0.0, val short: Double = 0.0,
)

object Store {
    private lateinit var prefs: SharedPreferences
    private lateinit var appCtx: Context
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main)
    private var db: FirebaseFirestore? = null
    var uid: String? = null; private set

    // data
    var products by mutableStateOf<List<Product>>(emptyList())
    var dbReady by mutableStateOf(false)
    var settings by mutableStateOf(StoreSettings())
    var devFlags by mutableStateOf<Map<String, Boolean>>(emptyMap())
    var banners by mutableStateOf<List<Banner>>(emptyList())
    var coupons by mutableStateOf<List<Coupon>>(emptyList())
    var notifs by mutableStateOf<List<Notif>>(emptyList())
    var reviews by mutableStateOf<Map<String, List<Review>>>(emptyMap())
    var myOrders by mutableStateOf<List<Order>>(emptyList())
    var brandImg by mutableStateOf<Map<String, String>>(emptyMap())
    var secOv by mutableStateOf<Map<String, Map<String, Any?>>>(emptyMap())

    // local
    val cart = mutableStateMapOf<String, Int>()
    val favs = mutableStateListOf<String>()
    var customer by mutableStateOf(Customer())
    var couponCode by mutableStateOf<String?>(null)
    val inote = mutableStateMapOf<String, String>()
    var notifSeen by mutableStateOf(0.0)
    var lang by mutableStateOf("ar")

    // navigation
    var tab by mutableStateOf(Tab.HOME)
    val stacks = mutableStateMapOf<Tab, List<Route>>()
    var toast by mutableStateOf<String?>(null)
    var justOrdered by mutableStateOf<String?>(null)
    var showTeam by mutableStateOf(false)
    var printRequest by mutableStateOf<Order?>(null)

    fun init(ctx: Context) {
        if (::prefs.isInitialized) return
        appCtx = ctx.applicationContext
        prefs = ctx.getSharedPreferences("lamsa", Context.MODE_PRIVATE)
        Assets.load(ctx)
        try { JSONObject(prefs.getString("cart", "{}")!!).let { o -> o.keys().forEach { cart[it] = o.getInt(it) } } } catch (_: Exception) {}
        try { JSONArray(prefs.getString("favs", "[]")!!).let { a -> for (i in 0 until a.length()) favs.add(a.getString(i)) } } catch (_: Exception) {}
        customer = Customer.fromJson(prefs.getString("customer", null))
        notifSeen = prefs.getFloat("notifSeen", 0f).toDouble()
        lang = prefs.getString("lang", "ar") ?: "ar"
    }

    fun persist() {
        prefs.edit()
            .putString("cart", JSONObject(cart.toMap() as Map<*, *>).toString())
            .putString("favs", JSONArray(favs.toList()).toString())
            .putString("customer", customer.toJson())
            .putFloat("notifSeen", notifSeen.toFloat())
            .putString("lang", lang)
            .apply()
    }
    fun updateCustomer(c: Customer) { customer = c; persist() }
    fun setLanguage(l: String) { lang = l; persist() }

    // MARK: boot
    fun start() {
        if (db != null) return
        val fdb = FirebaseFirestore.getInstance(); db = fdb
        scope.launch {
            try { uid = FirebaseAuth.getInstance().signInAnonymously().await().user?.uid } catch (_: Exception) { uid = FirebaseAuth.getInstance().currentUser?.uid }
            listen(fdb)
            Push.syncToken(appCtx)
            trackVisit()
        }
    }

    @Suppress("UNCHECKED_CAST")
    private fun listen(db: FirebaseFirestore) {
        db.collection("products").addSnapshotListener { s, _ ->
            s ?: return@addSnapshotListener
            val list = s.documents.map { Product.from(it.id, it.data ?: emptyMap()) }
                .sortedWith(compareByDescending<Product> { if (it.img.isNotEmpty()) 1 else 0 }.thenByDescending { it.createdAt })
            products = list; dbReady = true
            if (list.isNotEmpty()) { cart.keys.toList().forEach { k -> if (byId(k.substringBefore("|")) == null) cart.remove(k) }; persist() }
        }
        db.document("settings/store").addSnapshotListener { s, _ -> s?.data?.let { settings = StoreSettings.from(it) } }
        db.document("settings/dev").addSnapshotListener { s, _ -> devFlags = (s?.data?.get("f") as? Map<String, Boolean>) ?: emptyMap() }
        db.document("settings/brands").addSnapshotListener { s, _ -> brandImg = (s?.data?.get("map") as? Map<String, String>) ?: emptyMap() }
        db.document("settings/sections").addSnapshotListener { s, _ -> secOv = (s?.data?.get("map") as? Map<String, Map<String, Any?>>) ?: emptyMap() }
        db.collection("banners").addSnapshotListener { s, _ ->
            banners = s?.documents?.map { d -> val x = d.data ?: emptyMap(); Banner(d.id, str(x["title"]), str(x["eyebrow"]), str(x["btn"]), str(x["act"]), str(x["img"]), num(x["order"]), x["active"] != false) } ?: emptyList()
        }
        db.collection("coupons").addSnapshotListener { s, _ -> coupons = s?.documents?.map { Coupon.from(it.data ?: emptyMap()) } ?: emptyList() }
        db.collection("notifications").orderBy("at", Query.Direction.DESCENDING).limit(30).addSnapshotListener { s, _ ->
            notifs = s?.documents?.map { d -> val x = d.data ?: emptyMap(); Notif(d.id, str(x["title"]), str(x["body"]), str(x["productId"]), num(x["at"])) } ?: emptyList()
        }
        db.collection("reviews").addSnapshotListener { s, _ ->
            val m = mutableMapOf<String, MutableList<Review>>()
            s?.documents?.forEach { d ->
                val x = d.data ?: emptyMap()
                ((x["items"] as? Map<String, Map<String, Any?>>) ?: emptyMap()).forEach { (pid, r) ->
                    m.getOrPut(pid) { mutableListOf() }.add(Review(num(r["stars"]).toInt(), str(r["text"]), num(r["at"]), str(x["name"]), d.id))
                }
            }
            reviews = m
        }
        uid?.let { u ->
            db.document("orders/$u").addSnapshotListener { s, _ ->
                myOrders = ((s?.data?.get("list") as? List<Map<String, Any?>>) ?: emptyList()).map { Order(it) }
            }
        }
    }

    fun F(k: String) = devFlags[k] != false

    // MARK: catalog
    fun byId(id: String) = products.firstOrNull { it.id == id }
    val bestList: List<Product> get() {
        val b = products.filter { it.best }
        val l = if (b.isEmpty()) products.filter { it.trend } + products.filter { it.featured && !it.trend } else b
        return l.filter { it.stock > 0 }
    }
    val offers get() = products.filter { it.oldPrice > it.price && it.stock > 0 }
    val trends get() = products.filter { it.trend && it.stock > 0 }
    val reels get() = products.filter { it.videoRef != null }.sortedWith(compareByDescending<Product> { it.vidAt }.thenByDescending { it.createdAt })
    data class BrandInfo(val name: String, val color: String, val count: Int)
    fun brands(): List<BrandInfo> {
        val m = LinkedHashMap<String, Pair<String, Int>>()
        products.filter { it.brand.isNotEmpty() && !it.isBundle }.forEach { p ->
            val cur = m[p.brand]; m[p.brand] = (cur?.first ?: p.color.ifEmpty { "#D12F6A" }) to ((cur?.second ?: 0) + 1)
        }
        return m.map { (k, v) -> BrandInfo(k, v.first, v.second) }
    }
    fun brandLogo(b: String) = brandImg[b]?.takeIf { it.isNotEmpty() } ?: Assets.brandLogos[b] ?: products.firstOrNull { it.brand == b && it.img.isNotEmpty() }?.img ?: ""
    fun sectionName(s: Section) = str(secOv[s.key]?.get("name")).ifEmpty { s.name }
    fun ratingOf(pid: String): Pair<Double, Int>? = reviews[pid]?.takeIf { it.isNotEmpty() }?.let { r -> r.map { it.stars }.average() to r.size }
    fun search(q: String): List<Product> {
        val words = normQ(q).split(" ").filter { it.isNotEmpty() }
        if (words.isEmpty()) return emptyList()
        return products.filter { p -> val h = normQ("${p.name} ${p.brand} ${p.tags.joinToString(" ")} ${p.cat} ${p.barcode}"); words.all { h.contains(it) } }
    }
    fun sort(l: List<Product>, k: String) = when (k) {
        "new" -> l.sortedByDescending { it.createdAt }
        "cheap" -> l.sortedBy { it.perPiece }
        "exp" -> l.sortedByDescending { it.perPiece }
        "offers" -> l.filter { it.oldPrice > it.price }
        else -> l
    }

    // MARK: cart
    fun key(p: Product, u: SellUnit) = p.id + "|" + u.key
    val cartCount get() = cart.values.sum()
    fun pcsInCart(pid: String) = cart.entries.sumOf { (k, q) -> if (k.substringBefore("|") == pid) q * (byId(pid)?.pcsIn(SellUnit.of(k.substringAfter("|", "half"))) ?: 0) else 0 }
    fun inc(p: Product, u: SellUnit) {
        if (pcsInCart(p.id) + p.pcsIn(u) > p.stock) { show(tr("allInStock")); return }
        cart[key(p, u)] = (cart[key(p, u)] ?: 0) + 1; persist()
    }
    fun dec(p: Product, u: SellUnit) {
        val k = key(p, u); val q = cart[k] ?: return
        if (q <= 1) cart.remove(k) else cart[k] = q - 1; persist()
    }
    fun productSum(p: Product) = r2(p.sellUnits.sumOf { (cart[key(p, it)] ?: 0) * p.priceOf(it) })
    fun toggleFav(id: String) { if (favs.remove(id)) show(tr("favRemoved")) else { favs.add(id); show(tr("favAdded")) }; persist() }

    fun couponCheck(code: String, sub: Double): Pair<Coupon?, String?> {
        val c = coupons.firstOrNull { it.code == code.trim().uppercase() }
        if (c == null || !c.active) return null to tr("couponBad")
        if (c.expires.isNotEmpty() && c.expires < dayKey()) return null to tr("couponExpired")
        if (c.minTotal > 0 && sub < c.minTotal) return null to (tr("couponMin") + " " + money(c.minTotal))
        return c to null
    }
    val loyalCount get() = myOrders.count { it.status != "ملغي" && it.sub >= settings.loyalMin }

    fun totals(): Totals {
        val lines = cart.entries.mapNotNull { (k, q) -> val p = byId(k.substringBefore("|")) ?: return@mapNotNull null; if (q <= 0) null else CartLine(k, p, SellUnit.of(k.substringAfter("|", "half")), q) }.sortedBy { it.key }
        val sub = r2(lines.sumOf { it.product.priceOf(it.unit) * it.q })
        var disc = 0.0; var coupon: Coupon? = null
        couponCode?.let { code -> couponCheck(code, sub).first?.let { c -> coupon = c; disc = if (c.type == "percent") (sub * c.value / 100).roundToLong().toDouble() else min(sub, c.value) } }
        val s = settings
        val loyal = F("loyalty") && lines.isNotEmpty() && loyalCount % s.loyalEvery == s.loyalEvery - 1 && sub >= s.loyalMin
        val loyalDisc = if (loyal) (sub * s.loyalPct / 100).roundToLong().toDouble() else 0.0
        val del = if (lines.isEmpty()) 0.0 else if (loyal && s.loyalFreeDelivery) 0.0 else s.delivery
        return Totals(lines, sub, disc, coupon, loyal, loyalDisc, del, r2(max(0.0, sub - disc - loyalDisc) + del),
            lines.sumOf { it.q * it.product.pcsIn(it.unit) }, s.minOrder, r2(max(0.0, s.minOrder - sub)))
    }

    private var pendingNo: String? = null
    fun buildOrder(t: Totals, note: String): Order {
        if (pendingNo == null) pendingNo = "SL" + System.currentTimeMillis().toString(36).uppercase().takeLast(6)
        val c = customer
        val d = mutableMapOf<String, Any?>(
            "no" to pendingNo, "status" to "جديد", "name" to c.name, "phone" to iqPhone(c.phone), "city" to c.city, "area" to c.area,
            "addr" to c.addr, "note" to note, "payLabel" to "نقداً عند الاستلام", "lat" to c.lat, "lng" to c.lng,
            "units" to t.units, "sub" to t.sub, "disc" to t.disc, "coupon" to (t.coupon?.code ?: ""), "wheelDisc" to 0, "wheel" to "",
            "loyalDisc" to t.loyalDisc, "loyal" to t.loyal, "del" to t.del, "total" to t.total, "at" to System.currentTimeMillis(),
        )
        d["items"] = t.lines.map { l -> OrderItem(l.product.id, l.product.name, l.product.priceOf(l.unit), l.q, L10n.ar[l.unit.nameKey] ?: "", l.product.pcsIn(l.unit), inote[l.product.id] ?: "").toMap() }
        return Order(d)
    }

    /** Request #5: location never blocks. Request #8: first order turns the guest into a customer. */
    suspend fun placeOrder(ctx: Context, note: String): Boolean {
        val t = totals()
        if (t.short > 0) { show(tr("minOrder") + " " + money(t.minOrder)); return false }
        if (customer.name.isBlank()) { show(tr("enterName")); return false }
        if (!isIraqiMobile(iqPhone(customer.phone))) { show(tr("badPhone")); return false }
        if (customer.area.isEmpty()) { show(tr("pickArea")); return false }
        if (!F("ordering")) { show(tr("orderingOff")); return false }
        val o = buildOrder(t, note)
        updateCustomer(customer.copy(phone = iqPhone(customer.phone), via = if (customer.via == "guest") "phone" else customer.via))
        myOrders = myOrders + o
        val u = uid; val fdb = db
        if (u != null && fdb != null) {
            try {
                val ref = fdb.document("orders/$u")
                @Suppress("UNCHECKED_CAST")
                val server = ((ref.get().await().get("list") as? List<Map<String, Any?>>) ?: emptyList()) + o.raw
                ref.set(mapOf("list" to server.takeLast(50))).await()
            } catch (_: Exception) { show(tr("orderNotSent")) }
        }
        trackVisit(true)
        if (F("whatsapp")) try { ctx.startActivity(Intent(Intent.ACTION_VIEW, waUri(settings.whatsapp, Invoice.text(o, settings, true))).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)) } catch (_: Exception) {}
        justOrdered = o.no; pendingNo = null; cart.clear(); couponCode = null; inote.clear(); persist()
        return true
    }

    suspend fun submitReview(p: Product, stars: Int, text: String) {
        val u = uid ?: return; val fdb = db ?: return
        try {
            val ref = fdb.document("reviews/$u")
            @Suppress("UNCHECKED_CAST")
            val items = ((ref.get().await().get("items") as? Map<String, Any?>) ?: emptyMap()).toMutableMap()
            items[p.id] = mapOf("stars" to stars, "text" to text.take(400), "at" to System.currentTimeMillis())
            ref.set(mapOf("name" to customer.name.split(" ").first(), "items" to items)).await()
            show(tr("thanksReview"))
        } catch (_: Exception) { show(tr("reviewFailed")) }
    }

    private var tracked = false
    fun trackVisit(force: Boolean = false) {
        val fdb = db ?: return; val u = uid ?: return
        if (customer.isGuest || (tracked && !force)) return
        tracked = true; val c = customer; val today = dayKey()
        scope.launch {
            try {
                val ref = fdb.document("customers/$u")
                val cur = ref.get().await().data ?: emptyMap()
                @Suppress("UNCHECKED_CAST")
                val days = (((cur["days"] as? List<String>) ?: emptyList()) + today).toSortedSet().toList().takeLast(60)
                ref.set(mapOf("name" to c.name, "contact" to c.phone, "via" to c.via, "skin" to "", "firstDay" to (cur["firstDay"] ?: today),
                    "lastDay" to today, "lastSeen" to System.currentTimeMillis(), "days" to days)).await()
            } catch (_: Exception) {}
        }
    }

    fun savePushToken(token: String, enabled: Boolean) {
        val fdb = db ?: return; val u = uid ?: return
        fdb.document("pushTokens/$u").set(mapOf("token" to token, "native" to "android", "enabled" to enabled, "updatedAt" to System.currentTimeMillis()), SetOptions.merge())
    }

    suspend fun deleteAccount() {
        val fdb = db; val u = uid
        if (fdb != null && u != null) listOf("customers", "pushTokens", "reviews", "chats").forEach { try { fdb.document("$it/$u").delete().await() } catch (_: Exception) {} }
        try { FirebaseAuth.getInstance().currentUser?.delete()?.await() } catch (_: Exception) {}
        prefs.edit().clear().apply()
        customer = Customer(); cart.clear(); favs.clear(); myOrders = emptyList()
        show(tr("accountDeleted"))
    }

    // MARK: UI helpers
    fun money(n: Double) = money(n, settings.currency)
    fun tr(k: String) = L10n.t(k, lang)
    fun show(m: String) { toast = m; scope.launch { delay(2400); if (toast == m) toast = null } }
    val unreadNotifs get() = notifs.count { it.at > notifSeen }
    val isRtl get() = lang != "en"

    fun stack(t: Tab = tab) = stacks[t] ?: emptyList()
    fun open(r: Route) {
        val t = if (tab == Tab.REELS) Tab.HOME.also { tab = it } else tab
        stacks[t] = stack(t) + r
    }
    fun back(): Boolean { val s = stack(); if (s.isEmpty()) return false; stacks[tab] = s.dropLast(1); return true }
    fun goHome() { tab = Tab.HOME; stacks[Tab.HOME] = emptyList() }

    fun handleLink(link: String?) {
        val l = link ?: return
        val id = l.substringAfter("p=", "").substringBefore("&").substringBefore("#")
        when {
            id.isNotEmpty() -> { tab = Tab.HOME; stacks[Tab.HOME] = listOf(Route.ProductR(id)) }
            l.contains("cart") -> tab = Tab.CART
            l.contains("order") -> { tab = Tab.ACCOUNT; stacks[Tab.ACCOUNT] = listOf(Route.Orders) }
        }
    }
}

object Push {
    private const val OFF = "pushOff"
    fun userDisabled(ctx: Context) = ctx.getSharedPreferences("lamsa", Context.MODE_PRIVATE).getBoolean(OFF, false)
    fun setDisabled(ctx: Context, v: Boolean) = ctx.getSharedPreferences("lamsa", Context.MODE_PRIVATE).edit().putBoolean(OFF, v).apply()
    fun systemAllowed(ctx: Context) = androidx.core.app.NotificationManagerCompat.from(ctx).areNotificationsEnabled()
    fun isOn(ctx: Context) = systemAllowed(ctx) && !userDisabled(ctx)
    fun syncToken(ctx: Context) {
        FirebaseMessaging.getInstance().token.addOnSuccessListener { t -> val on = isOn(ctx); Store.savePushToken(if (on) t else "", on) }
    }
}
