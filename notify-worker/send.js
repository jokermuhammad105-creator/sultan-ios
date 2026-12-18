// سكربت إرسال إشعارات كوزمتك السلطان — يشتغل على GitHub Actions (مجاني، بدون خطة Blaze)
//
// الوضع الافتراضي (LISTEN_MINUTES>0): يفتح "مستمع فوري" على Firestore لساعات.
// أول ما الأدمن يضيف إشعار بالتطبيق، ينرسل خلال ثواني. بعدين الوركفلو يشغل نفسه من جديد.
//
// إصلاح مهم: صور الإشعارات كانت مخزونة base64 (data:image/...) وFCM يرفضها
// ("imageUrl must be a valid URL string") فكان الإشعار كله يفشل لكل الأجهزة.
// هسه الصورة ترتفع لـ Supabase Storage وتنرسل كرابط https، ولو فشل الرفع ينرسل بدون صورة.

const admin = require("firebase-admin");

const SB_URL = "https://hssjcgijmkvjpoyhutyt.supabase.co";
const SB_KEY = "sb_publishable_V7pheRwjBXaKf_ZmJ0oM9Q_n1QRkrXG";
const SITE = "https://sultan-cosmetics-756ce.web.app";

function initAdmin() {
  const raw = process.env.FIREBASE_SERVICE_ACCOUNT;
  if (!raw) {
    console.error("FIREBASE_SERVICE_ACCOUNT secret مو موجود — ضيفه بإعدادات GitHub Actions.");
    process.exit(1);
  }
  let creds;
  try {
    creds = JSON.parse(raw);
  } catch (e) {
    console.error("FIREBASE_SERVICE_ACCOUNT مو JSON صحيح:", e.message);
    process.exit(1);
  }
  admin.initializeApp({ credential: admin.credential.cert(creds) });
  return admin.firestore();
}

const sleep = ms => new Promise(r => setTimeout(r, ms));

function chunk(arr, n) {
  const out = [];
  for (let i = 0; i < arr.length; i += n) out.push(arr.slice(i, i + n));
  return out;
}

// فايربيس أحياناً يرجع RESOURCE_EXHAUSTED مؤقتاً — نعيد المحاولة
async function withRetry(fn, { attempts = 4, baseDelayMs = 5000 } = {}) {
  let lastErr;
  for (let i = 0; i < attempts; i++) {
    try {
      return await fn();
    } catch (e) {
      lastErr = e;
      const isQuota = e && (e.code === 8 || /RESOURCE_EXHAUSTED|Quota exceeded/i.test(e.message || ""));
      if (!isQuota || i === attempts - 1) throw e;
      const delay = baseDelayMs * Math.pow(2, i);
      console.log(`Quota مؤقت، إعادة بعد ${delay / 1000}ث (${i + 1}/${attempts})`);
      await sleep(delay);
    }
  }
  throw lastErr;
}

// يحول صورة base64 لرابط https عام (FCM يقبل روابط بس)
async function toImageUrl(img) {
  if (!img) return "";
  if (/^https:\/\//i.test(img)) return img;
  const m = /^data:(image\/[a-z0-9.+-]+);base64,(.+)$/i.exec(img);
  if (!m) return "";
  const type = m[1];
  const ext = (type.split("/")[1] || "jpg").replace("jpeg", "jpg").replace(/[^a-z0-9]/gi, "");
  const name = `notif_${Date.now()}_${Math.random().toString(36).slice(2, 8)}.${ext}`;
  try {
    const res = await fetch(`${SB_URL}/storage/v1/object/products/${name}`, {
      method: "POST",
      headers: { apikey: SB_KEY, Authorization: `Bearer ${SB_KEY}`, "Content-Type": type },
      body: Buffer.from(m[2], "base64"),
    });
    if (!res.ok) throw new Error(`HTTP ${res.status} ${await res.text()}`);
    return `${SB_URL}/storage/v1/object/public/products/${name}`;
  } catch (e) {
    console.error("فشل رفع صورة الإشعار، راح ينرسل بدون صورة:", e.message, e.cause ? String(e.cause.code || e.cause.message || e.cause) : "");
    return "";
  }
}

function buildMessage(tokens, { title, body, link, image }) {
  return {
    tokens,
    notification: { title, body, ...(image ? { imageUrl: image } : {}) },
    android: {
      priority: "high",
      notification: { sound: "default", ...(image ? { imageUrl: image } : {}) },
    },
    apns: {
      headers: { "apns-priority": "10" },
      payload: { aps: { sound: "default", "mutable-content": 1 } },
      ...(image ? { fcmOptions: { imageUrl: image } } : {}),
    },
    webpush: {
      notification: { icon: "/icons/icon-192.png", dir: "rtl", lang: "ar", ...(image ? { image } : {}) },
      fcmOptions: { link: `${SITE}${link}` },
    },
    data: { link },
  };
}

async function loadTokens(db) {
  const snap = await withRetry(() => db.collection("pushTokens").get());
  const docs = snap.docs.map(d => ({ id: d.id, token: d.data().token, native: d.data().native || "web" })).filter(d => d.token);
  return { docs, tokens: [...new Set(docs.map(d => d.token))] };
}

async function sendOne(db, doc) {
  // نحجز الإشعار أول شي حتى ما ينرسل مرتين
  const claimed = await withRetry(() =>
    db.runTransaction(async tx => {
      const fresh = await tx.get(doc.ref);
      if (!fresh.exists || fresh.data().sent !== false) return false;
      tx.update(doc.ref, { sent: true, sentAt: Date.now() });
      return true;
    })
  );
  if (!claimed) return;

  const n = doc.data();
  const title = n.title || "كوزمتك السلطان";
  const body = n.body || "";
  const link = n.productId ? `/?p=${n.productId}` : "/";
  const image = await toImageUrl(n.img || n.image || "");

  const { docs: tokenDocs, tokens } = await loadTokens(db);
  let sentCount = 0;
  const errors = {};
  const badIds = new Set();

  for (const group of chunk(tokens, 500)) {
    let resp;
    try {
      resp = await admin.messaging().sendEachForMulticast(buildMessage(group, { title, body, link, image }));
      // لو انرفض بسبب الصورة، نعيد بدون صورة
      if (image && resp.successCount === 0 && resp.responses.some(r => r.error && r.error.code === "messaging/invalid-payload")) {
        console.log("الصورة انرفضت — إعادة الإرسال بدون صورة");
        resp = await admin.messaging().sendEachForMulticast(buildMessage(group, { title, body, link, image: "" }));
      }
    } catch (e) {
      console.error("فشل إرسال دفعة:", e.message);
      errors[e.code || "batch-error"] = group.length;
      continue;
    }
    sentCount += resp.successCount;
    resp.responses.forEach((r, i) => {
      if (r.success) return;
      const code = (r.error && r.error.code) || "unknown";
      errors[code] = (errors[code] || 0) + 1;
      const owner0 = tokenDocs.find(d => d.token === group[i]);
      console.log(`  ✗ ${owner0 ? owner0.native : "?"}: ${code} — ${(r.error && r.error.message || "").slice(0, 160)}`);
      if (code === "messaging/registration-token-not-registered" || code === "messaging/invalid-registration-token") {
        const owner = tokenDocs.find(d => d.token === group[i]);
        if (owner) badIds.add(owner.id);
      }
    });
  }

  await withRetry(() =>
    doc.ref.update({
      sentCount,
      deviceCount: tokens.length,
      ...(image ? { imgUrl: image } : {}),
      ...(Object.keys(errors).length ? { errors } : {}),
    })
  );
  console.log(`انرسل "${title}" لـ ${sentCount}/${tokens.length} جهاز${Object.keys(errors).length ? " — أخطاء: " + JSON.stringify(errors) : ""}`);

  if (badIds.size) {
    await Promise.all([...badIds].map(id => db.collection("pushTokens").doc(id).delete()));
    console.log(`انحذف ${badIds.size} توكن منتهي.`);
  }
}

async function processPending(db, docs) {
  for (const doc of docs) {
    try {
      await sendOne(db, doc);
    } catch (e) {
      console.error(`خطأ بإشعار ${doc.id}:`, e.message);
    }
  }
}

async function runOnce(db) {
  const snap = await withRetry(() => db.collection("notifications").where("sent", "==", false).get());
  if (snap.empty) return console.log("ماكو إشعارات جديدة.");
  await processPending(db, snap.docs);
}

// مستمع فوري لمدة محددة
async function listen(db, minutes) {
  const until = Date.now() + minutes * 60 * 1000;
  console.log(`مستمع فوري شغال لمدة ${minutes} دقيقة...`);
  let busy = Promise.resolve();
  let unsub = null;
  const start = () => {
    unsub = db.collection("notifications").where("sent", "==", false).onSnapshot(
      snap => {
        if (snap.empty) return;
        const docs = snap.docs;
        busy = busy.then(() => processPending(db, docs));
      },
      err => {
        console.error("المستمع انقطع، إعادة تشغيل بعد 10ث:", err.message);
        try { unsub && unsub(); } catch (e) {}
        setTimeout(start, 10000);
      }
    );
  };
  start();
  while (Date.now() < until) await sleep(15000);
  try { unsub && unsub(); } catch (e) {}
  await busy;
  console.log("انتهت مدة المستمع.");
}

async function resendLast(db) {
  const snap = await db.collection("notifications").orderBy("at", "desc").limit(1).get();
  if (snap.empty) return;
  const d = snap.docs[0];
  await d.ref.update({ sent: false });
  console.log(`أعدت تجهيز آخر إشعار للإرسال: ${d.id} "${d.data().title}"`);
}

async function main() {
  const db = initAdmin();
  if (process.env.RESEND_LAST === "1") await resendLast(db);
  const minutes = parseInt(process.env.LISTEN_MINUTES || "0", 10);
  if (minutes > 0) await listen(db, minutes);
  else await runOnce(db);
}

main()
  .then(() => process.exit(0))
  .catch(e => {
    console.error("خطأ عام:", e);
    process.exit(1);
  });
