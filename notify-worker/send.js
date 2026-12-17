// سكربت إرسال إشعارات كوزمتك السلطان — يشتغل عبر GitHub Actions كل كم دقيقة
// (بديل مجاني عن Firebase Cloud Functions اللي تحتاج خطة Blaze وبطاقة مصرفية)
//
// شلون يشتغل:
// 1) يفتح قاعدة بيانات فايربيس (Firestore) بنفس مشروع التطبيق
// 2) يدور على إشعارات مكتوبة بـ collection اسمه "notifications" وما انرسلت بعد (sent == false)
// 3) يجيب كل التوكنات (pushTokens) ويرسلها عبر Firebase Cloud Messaging
// 4) يعلّم الإشعار "sent: true" حتى ما ينرسل مرتين، ويمسح التوكنات المنتهية

const admin = require("firebase-admin");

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

function chunk(arr, n) {
  const out = [];
  for (let i = 0; i < arr.length; i += n) out.push(arr.slice(i, i + n));
  return out;
}

function sleep(ms) {
  return new Promise(resolve => setTimeout(resolve, ms));
}

// فايربيس أحياناً يرجع "RESOURCE_EXHAUSTED: Quota exceeded" مؤقتاً (ضغط لحظي)
// حتى لو المشروع تحت الحد اليومي المجاني — نعيد المحاولة بدل ما ننتظر التشغيلة الجاية
// (اللي ممكن تتأخر ساعات)، فالإشعار ما ينضاع، بس يتأخر شوي.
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
      console.log(`تحذير: Quota exceeded مؤقتاً، أعيد المحاولة بعد ${delay / 1000} ثانية (محاولة ${i + 1}/${attempts})...`);
      await sleep(delay);
    }
  }
  throw lastErr;
}

async function dryRunCheck(db) {
  // فحص بدون إرسال فعلي للزبائن: يتأكد من كل توكن وشنو الخطأ
  const tokensSnap = await withRetry(() => db.collection("pushTokens").get());
  const docs = tokensSnap.docs.map(d => ({ id: d.id, ...d.data() })).filter(d => d.token);
  console.log(`DRY RUN — عدد التوكنات: ${docs.length}`);
  const resp = await admin.messaging().sendEachForMulticast({
    tokens: docs.map(d => d.token),
    notification: { title: "test", body: "test" },
  }, true);
  // جرب نفس شكل آخر إشعار حقيقي
  const last = await db.collection("notifications").orderBy("sentAt", "desc").limit(3).get();
  for (const nd of last.docs) {
    const n = nd.data();
    const image = n.img || n.image || "";
    console.log(`LAST notif ${nd.id}: title=${n.title} imgType=${image.slice(0, 30)} imgLen=${image.length} keys=${Object.keys(n).join(",")}`);
    const r2 = await admin.messaging().sendEachForMulticast({
      tokens: docs.slice(0, 3).map(d => d.token),
      notification: { title: n.title || "x", body: n.body || "", ...(image ? { image } : {}) },
      ...(image ? { apns: { fcmOptions: { imageUrl: image } } } : {}),
      webpush: { notification: { icon: "/icons/icon-192.png", ...(image ? { image } : {}) }, fcmOptions: { link: "https://sultan-cosmetics-756ce.web.app/" } },
    }, true);
    r2.responses.forEach((r, i) => console.log(`  real-shape #${i}: ${r.success ? "OK" : r.error.code + " — " + r.error.message}`));
  }
  resp.responses.forEach((r, i) => {
    const d = docs[i];
    const meta = Object.keys(d).filter(k => k !== "token").map(k => `${k}=${JSON.stringify(d[k])}`).join(" ");
    console.log(`#${i} ${r.success ? "OK" : (r.error.code + " — " + r.error.message)} | ${meta} | tokenLen=${d.token.length} prefix=${d.token.slice(0, 12)}`);
  });
}

async function main() {
  const db = initAdmin();
  if (process.env.DRY_RUN === "1") return dryRunCheck(db);

  const pendingSnap = await withRetry(() =>
    db.collection("notifications").where("sent", "==", false).get()
  );
  if (pendingSnap.empty) {
    console.log("ماكو إشعارات جديدة بانتظار الإرسال.");
    return;
  }
  console.log(`لكيت ${pendingSnap.size} إشعار جديد.`);

  const tokensSnap = await withRetry(() => db.collection("pushTokens").get());
  const tokenDocs = tokensSnap.docs
    .map(d => ({ id: d.id, token: d.data().token }))
    .filter(d => d.token);
  const tokens = [...new Set(tokenDocs.map(d => d.token))];
  console.log(`عدد الأجهزة المسجلة: ${tokens.length}`);

  const badTokenIds = new Set();

  for (const doc of pendingSnap.docs) {
    const n = doc.data();
    const title = n.title || "كوزمتك السلطان";
    const body = n.body || "";
    const link = n.productId ? `/?p=${n.productId}` : "/";

    if (tokens.length === 0) {
      await doc.ref.update({ sent: true, sentAt: Date.now(), sentCount: 0, note: "no tokens" });
      continue;
    }

    const image = n.img || n.image || "";

    let sentCount = 0;
    for (const group of chunk(tokens, 500)) {
      const message = {
        tokens: group,
        notification: { title, body, ...(image ? { image } : {}) },
        webpush: {
          notification: {
            icon: "/icons/icon-192.png",
            dir: "rtl",
            lang: "ar",
            ...(image ? { image } : {}),
          },
          fcmOptions: { link: `https://sultan-cosmetics-756ce.web.app${link}` },
        },
        data: { link },
        ...(image ? { apns: { fcmOptions: { imageUrl: image } } } : {}),
      };
      try {
        const resp = await admin.messaging().sendEachForMulticast(message);
        sentCount += resp.successCount;
        resp.responses.forEach((r, i) => {
          if (!r.success) {
            const code = r.error && r.error.code;
            const msg = r.error && r.error.message;
            console.error(`فشل إرسال لتوكن #${i}: ${code} — ${msg}`);
            if (
              code === "messaging/registration-token-not-registered" ||
              code === "messaging/invalid-argument"
            ) {
              const badToken = group[i];
              const owner = tokenDocs.find(d => d.token === badToken);
              if (owner) badTokenIds.add(owner.id);
            }
          }
        });
      } catch (e) {
        console.error("فشل إرسال دفعة:", e.message);
      }
    }

    await withRetry(() => doc.ref.update({ sent: true, sentAt: Date.now(), sentCount }));
    console.log(`انرسل "${title}" لـ ${sentCount} جهاز.`);
  }

  if (badTokenIds.size) {
    await Promise.all([...badTokenIds].map(id => db.collection("pushTokens").doc(id).delete()));
    console.log(`انحذف ${badTokenIds.size} توكن منتهي.`);
  }
}

main()
  .then(() => process.exit(0))
  .catch(e => {
    console.error("خطأ عام:", e);
    process.exit(1);
  });
