package com.kingdev.sultan

import android.content.Context
import android.net.Uri
import org.json.JSONObject
import java.text.NumberFormat
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale
import kotlin.math.max
import kotlin.math.roundToInt
import kotlin.math.roundToLong

fun num(v: Any?): Double = when (v) {
    is Number -> v.toDouble()
    is String -> v.trim().toDoubleOrNull() ?: 0.0
    else -> 0.0
}
fun str(v: Any?): String = when (v) {
    null -> ""
    is String -> v
    is Number -> if (v.toDouble() == v.toLong().toDouble()) v.toLong().toString() else v.toString()
    else -> v.toString()
}
fun r2(n: Double): Double = (n * 100).roundToLong() / 100.0

enum class SellUnit(val key: String) {
    CARTON("carton"), DOZEN("dozen"), PIECE("piece"), HALF("half"), BUNDLE("bundle");
    val nameKey get() = "unit_$key"
    companion object { fun of(s: String?) = entries.firstOrNull { it.key == s } ?: HALF }
}

data class Product(
    val id: String, val name: String, val brand: String, val section: String, val cat: String,
    val price: Double, val oldPrice: Double, val dozenPrice: Double, val halfPrice: Double, val dozenN: Int,
    val units: String, val bundle: Boolean, val stock: Int, val img: String, val imgs: List<String>,
    val video: String, val desc: String, val contents: String, val tags: List<String>, val barcode: String,
    val color: String, val best: Boolean, val trend: Boolean, val featured: Boolean, val createdAt: Double, val vidAt: Double,
) {
    companion object {
        @Suppress("UNCHECKED_CAST")
        fun from(id: String, d: Map<String, Any?>) = Product(
            id, str(d["name"]), str(d["brand"]), str(d["section"]), str(d["cat"]),
            num(d["price"]), num(d["oldPrice"]), num(d["dozenPrice"]), num(d["halfPrice"]), num(d["dozenN"]).roundToInt(),
            str(d["units"]), d["bundle"] == true, num(d["stock"]).toInt(), str(d["img"]),
            ((d["imgs"] as? List<Any?>) ?: emptyList()).map { str(it) }.filter { it.isNotEmpty() },
            str(d["video"]), str(d["desc"]), str(d["contents"]),
            ((d["tags"] as? List<Any?>) ?: emptyList()).map { str(it) }, str(d["barcode"]), str(d["color"]),
            d["best"] == true, d["trend"] == true, d["featured"] == true, num(d["createdAt"]), num(d["vidAt"]),
        )
    }
    val isBundle get() = bundle || section == "packages"
    val dozN get() = if (dozenN > 0) dozenN else 12
    val halfN get() = max(1, (dozN / 2.0).roundToInt())
    fun pcsIn(u: SellUnit) = when (u) { SellUnit.DOZEN -> dozN; SellUnit.HALF -> halfN; else -> 1 }
    fun priceOf(u: SellUnit): Double = when (u) {
        SellUnit.DOZEN -> if (dozenPrice > 0) dozenPrice else price * dozN
        SellUnit.HALF -> when {
            halfPrice > 0 -> halfPrice
            dozenPrice > 0 -> (dozenPrice / dozN * halfN).roundToLong().toDouble()
            else -> price * halfN
        }
        else -> price
    }
    val sellUnits: List<SellUnit> get() = when {
        isBundle -> listOf(SellUnit.BUNDLE)
        units == "half" -> listOf(SellUnit.HALF)
        units == "dozen" -> listOf(SellUnit.DOZEN)
        else -> listOf(SellUnit.HALF, SellUnit.DOZEN)
    }
    val allImages: List<String> get() = if (img.isNotEmpty() && !imgs.contains(img)) listOf(img) + imgs else imgs
    val discountPct get() = if (oldPrice > price && oldPrice > 0) (100 - price / oldPrice * 100).roundToInt() else 0
    val perPiece get() = sellUnits[0].let { priceOf(it) / max(1, pcsIn(it)) }
    val bundleItems get() = contents.split('\n', '،').map { it.trim() }.filter { it.isNotEmpty() }
    val videoRef get() = VideoRef.parse(video)
}

sealed class VideoRef {
    data class File(val url: String) : VideoRef()
    data class External(val url: String) : VideoRef()
    companion object {
        fun parse(raw: String): VideoRef? {
            val u = raw.trim(); if (u.isEmpty()) return null
            val l = u.lowercase()
            if (listOf(".mp4", ".webm", ".mov", ".m4v").any { l.contains(it) } || u.startsWith("/v/"))
                return File(if (u.startsWith("/")) "https://sultan-cosmetics-756ce.web.app$u" else u)
            if (listOf("youtube.com/", "youtu.be/", "tiktok.com/", "instagram.com/", "t.me/").any { l.contains(it) }) return External(u)
            return null
        }
    }
}

data class StoreSettings(
    val storeName: String = "كوزمتك السلطان", val tagline: String = "مكياج وعناية بالبشرة",
    val whatsapp: String = "9647700076075", val telegram: String = "", val instagram: String = "", val facebook: String = "",
    val delivery: Double = 5000.0, val minOrder: Double = 75000.0, val currency: String = "د.ع",
    val returnPolicy: String = "", val about: String = "", val loyal: Map<String, Any?> = emptyMap(),
) {
    companion object {
        @Suppress("UNCHECKED_CAST")
        fun from(d: Map<String, Any?>): StoreSettings {
            val v2 = d["v2"] == true
            return StoreSettings(
                storeName = str(d["storeName"]).ifEmpty { "كوزمتك السلطان" }, tagline = str(d["tagline"]),
                whatsapp = str(d["whatsapp"]), telegram = str(d["telegram"]), instagram = str(d["instagram"]), facebook = str(d["facebook"]),
                delivery = if (d["delivery"] != null) num(d["delivery"]) else 5000.0,
                minOrder = if (v2) num(d["minOrder"]) else 75000.0,
                currency = str(d["currency"]).ifEmpty { "د.ع" }, returnPolicy = str(d["returnPolicy"]), about = str(d["about"]),
                loyal = (d["loyal"] as? Map<String, Any?>) ?: emptyMap(),
            )
        }
    }
    val loyalMin get() = num(loyal["min"]).let { if (it > 0) it else 250000.0 }
    val loyalPct get() = if (loyal["pct"] == null) 5.0 else num(loyal["pct"])
    val loyalEvery get() = num(loyal["every"]).toInt().let { if (it > 0) max(2, it) else 3 }
    val loyalFreeDelivery get() = loyal["fd"] != false
}

data class Coupon(val code: String, val type: String, val value: Double, val minTotal: Double, val expires: String, val active: Boolean) {
    companion object { fun from(d: Map<String, Any?>) = Coupon(str(d["code"]).uppercase(), str(d["type"]), num(d["value"]), num(d["minTotal"]), str(d["expires"]), d["active"] == true) }
}
data class Banner(val id: String, val title: String, val eyebrow: String, val btn: String, val act: String, val img: String, val order: Double, val active: Boolean)
data class Notif(val id: String, val title: String, val body: String, val productId: String, val at: Double)
data class Review(val stars: Int, val text: String, val at: Double, val name: String, val uid: String)

data class OrderItem(val id: String, val name: String, val price: Double, val q: Int, val unit: String, val pcs: Int, val note: String) {
    companion object { fun from(d: Map<String, Any?>) = OrderItem(str(d["id"]), str(d["name"]), num(d["price"]), num(d["q"]).toInt(), str(d["unit"]), max(1, num(d["pcs"]).toInt()), str(d["note"])) }
    fun toMap(): Map<String, Any> = buildMap { put("id", id); put("name", name); put("price", price); put("q", q); put("unit", unit); put("pcs", pcs); if (note.isNotEmpty()) put("note", note) }
}

class Order(val raw: Map<String, Any?>) {
    val no = str(raw["no"]); val status = str(raw["status"]).ifEmpty { "جديد" }
    val name = str(raw["name"]); val phone = str(raw["phone"]); val city = str(raw["city"]); val area = str(raw["area"]); val addr = str(raw["addr"])
    val note = str(raw["note"]); val payLabel = str(raw["payLabel"]); val coupon = str(raw["coupon"])
    val lat: Double? = raw["lat"]?.let { num(it) }; val lng: Double? = raw["lng"]?.let { num(it) }
    @Suppress("UNCHECKED_CAST")
    val items: List<OrderItem> = ((raw["items"] as? List<Map<String, Any?>>) ?: emptyList()).map { OrderItem.from(it) }
    val sub = num(raw["sub"]); val disc = num(raw["disc"]); val loyalDisc = num(raw["loyalDisc"]); val del = num(raw["del"]); val total = num(raw["total"]); val at = num(raw["at"])
    val statusIndex get() = STATUSES.indexOf(status).let { if (it < 0) 0 else it }
    companion object { val STATUSES = listOf("جديد", "قيد التجهيز", "تم الشحن", "تم التوصيل", "ملغي") }
}

data class Customer(val via: String = "guest", val name: String = "", val phone: String = "", val city: String = "", val area: String = "", val addr: String = "", val lat: Double? = null, val lng: Double? = null) {
    val isGuest get() = via == "guest" || phone.isEmpty()
    fun toJson(): String = JSONObject().apply { put("via", via); put("name", name); put("phone", phone); put("city", city); put("area", area); put("addr", addr); lat?.let { put("lat", it) }; lng?.let { put("lng", it) } }.toString()
    companion object {
        fun fromJson(s: String?): Customer = try {
            val o = JSONObject(s ?: "{}")
            Customer(o.optString("via", "guest"), o.optString("name"), o.optString("phone"), o.optString("city"), o.optString("area"), o.optString("addr"),
                if (o.has("lat")) o.getDouble("lat") else null, if (o.has("lng")) o.getDouble("lng") else null)
        } catch (_: Exception) { Customer() }
    }
}

data class Section(val key: String, val name: String, val sub: String, val cats: List<String>, val g1: String, val g2: String)
val SECTIONS = listOf(
    Section("makeup", "المكياج", "وجه، عيون، شفاه، خدود", listOf("الوجه","العيون","الشفاه","الخدود","الأدوات"), "#FFE0EA", "#FFB8CF"),
    Section("skincare", "العناية", "بشرة وجسم", listOf("التنظيف","السيروم","الترطيب","واقي الشمس","الماسكات","الجسم"), "#FFF1DD", "#FFD9A8"),
    Section("hair", "الشعر والأصباغ", "شامبو وعناية وصبغات", listOf("شامبو","بلسم وماسك","زيوت وسيروم","صبغات الشعر","تصفيف الشعر"), "#FFF0DC", "#F7D3A2"),
    Section("perfume", "العطور", "عطور ومعطرات", listOf("عطور رجالية","عطور نسائية","بخاخات الجسم","معطرات الجو","البخور والدخون"), "#F1E9FF", "#D9C8FF"),
    Section("men", "الرجالي", "حلاقة ولحية وعناية", listOf("الحلاقة","العناية باللحية","العناية الرجالية","شعر رجالي","مزيل العرق"), "#E3F0FF", "#BCD8FF"),
    Section("nails", "الأظافر", "طلاء وعناية وأدوات", listOf("طلاء الأظافر","مزيل الطلاء","تقوية الأظافر","أدوات المانيكير","أظافر صناعية"), "#FFE3E6", "#FFC0C8"),
    Section("oral", "الأسنان والفم", "معجون وفرش وغسول", listOf("معجون الأسنان","فرش الأسنان","غسول الفم","خيط الأسنان","تبييض الأسنان"), "#E0F6FF", "#B5E6F8"),
    Section("packages", "البكجات", "بكجات جاهزة بسعر واحد", listOf("بكجات الهدايا","بكجات العناية","بكجات السهرة"), "#FFE4EE", "#FFC4D8"),
    Section("feet", "القدمين", "كريمات وبديكير", listOf("كريمات القدم","مقشرات القدم","أدوات البديكير"), "#E2F7EF", "#BDEBDA"),
)
fun sectionFor(k: String) = SECTIONS.firstOrNull { it.key == k }
fun sectionImage(k: String, ov: Map<String, Map<String, Any?>>): String? {
    val o = ov[k] ?: emptyMap()
    str(o["img"]).let { if (it.isNotEmpty()) return it }
    if (o["noDef"] == true) return null
    return if (sectionFor(k) != null) "https://sultan-cosmetics-756ce.web.app/sec/$k.webp?v=1" else null
}

object Assets {
    var iraq: Map<String, List<String>> = emptyMap(); private set
    var brandLogos: Map<String, String> = emptyMap(); private set
    val iraqOrder = listOf("بغداد","البصرة","نينوى","أربيل","السليمانية","دهوك","كركوك","الأنبار","صلاح الدين","ديالى","بابل","كربلاء","النجف","واسط","القادسية","المثنى","ذي قار","ميسان")
    fun load(ctx: Context) {
        try {
            val o = JSONObject(ctx.assets.open("iraq.json").bufferedReader().readText())
            iraq = o.keys().asSequence().associateWith { k -> o.getJSONArray(k).let { a -> (0 until a.length()).map { a.getString(it) } } }
            val b = JSONObject(ctx.assets.open("brandlogos.json").bufferedReader().readText())
            brandLogos = b.keys().asSequence().associateWith { b.getString(it) }
        } catch (_: Exception) {}
    }
}

fun normQ(s: String): String {
    var t = s.lowercase()
    listOf("أ" to "ا", "إ" to "ا", "آ" to "ا", "ة" to "ه", "ى" to "ي", "ؤ" to "و", "ئ" to "ي", "ـ" to "").forEach { (a, b) -> t = t.replace(a, b) }
    return t.trim()
}
fun iqPhone(s: String): String {
    val sb = StringBuilder()
    for (c in s) when (c) {
        in '٠'..'٩' -> sb.append(c - '٠')
        in '۰'..'۹' -> sb.append(c - '۰')
        in '0'..'9' -> sb.append(c)
    }
    var d = sb.toString()
    if (d.startsWith("00964")) d = d.substring(5) else if (d.startsWith("964")) d = d.substring(3)
    if (d.length == 10 && d[0] == '7') d = "0$d"
    return d
}
fun isIraqiMobile(s: String) = s.length == 11 && s.startsWith("07") && s.all { it.isDigit() }
fun dayKey(d: Date = Date()): String = SimpleDateFormat("yyyy-MM-dd", Locale.US).format(d)
fun money(n: Double, currency: String = "د.ع"): String {
    val f = NumberFormat.getNumberInstance(Locale.US).apply { maximumFractionDigits = 2 }
    val c = currency.trim()
    return if (c == "$") "$" + f.format(n) else f.format(n) + " " + c
}
fun waUri(phone: String, text: String): Uri {
    var d = phone.filter { it.isDigit() }
    if (d.startsWith("0")) d = "964" + d.substring(1)
    return Uri.parse("https://wa.me/$d?text=" + Uri.encode(text))
}
