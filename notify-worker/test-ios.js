// يرسل إشعار تجربة حقيقي لأجهزة الآيفون اللي سجلت خلال آخر MINUTES دقيقة فقط
const admin = require("firebase-admin");
admin.initializeApp({ credential: admin.credential.cert(JSON.parse(process.env.FIREBASE_SERVICE_ACCOUNT)) });
const db = admin.firestore();
const MIN = parseInt(process.env.MINUTES || "30", 10);
(async () => {
  const { access_token } = await admin.app().options.credential.getAccessToken();
  const snap = await db.collection("pushTokens").get();
  const since = Date.now() - MIN * 60000;
  const docs = snap.docs.map(d => ({ id: d.id, ...d.data() })).filter(d => d.token && (d.updatedAt || 0) >= since);
  console.log(`توكنات محدثة آخر ${MIN} دقيقة: ${docs.length}`);
  for (const d of docs) {
    const r = await fetch(`https://iid.googleapis.com/iid/info/${d.token}?details=true`, { headers: { Authorization: `Bearer ${access_token}`, access_token_auth: "true" } });
    const j = await r.json();
    if (j.platform !== "IOS") { console.log(`تخطي ${j.platform}`); continue; }
    try {
      const id = await admin.messaging().send({
        token: d.token,
        notification: { title: "تجربة إشعار 🔔", body: "إذا شفت هذا، إشعارات الآيفون شغالة ✓" },
        apns: { headers: { "apns-priority": "10" }, payload: { aps: { sound: "default" } } },
      });
      console.log(`آيفون ${d.id.slice(0, 6)} upd=${new Date(d.updatedAt).toISOString()} → OK ${id}`);
    } catch (e) {
      console.log(`آيفون ${d.id.slice(0, 6)} → فشل ${e.code} ${e.message}`);
    }
  }
  process.exit(0);
})().catch(e => { console.error(e); process.exit(1); });
