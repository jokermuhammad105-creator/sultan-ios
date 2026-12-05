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

async function main() {
  const db = initAdmin();

  const pendingSnap = await db.collection("notifications").where("sent", "==", false).get();
  if (pendingSnap.empty) {
    console.log("ماكو إشعارات جديدة بانتظار الإرسال.");
    return;
  }
  console.log(`لكيت ${pendingSnap.size} إشعار جديد.`);

  const tokensSnap = await db.collection("pushTokens").get();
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

    await doc.ref.update({ sent: true, sentAt: Date.now(), sentCount });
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
