// يشغّل موسم الكريسماس بإعدادات المطور (settings/dev) بدون ما يمس باقي الإعدادات
const admin = require("firebase-admin");
admin.initializeApp({ credential: admin.credential.cert(JSON.parse(process.env.FIREBASE_SERVICE_ACCOUNT)) });
const db = admin.firestore();
(async () => {
  const ref = db.doc("settings/dev");
  const before = (await ref.get()).data() || {};
  console.log("قبل:", JSON.stringify(before.seasons || {}));
  const start = Date.parse(process.env.START);
  const end = Date.parse(process.env.END);
  await ref.set({ seasons: { christmas: { on: true, start, end, prio: 5, title: "", sub: "", img: "", link: "" } } }, { merge: true });
  const after = (await ref.get()).data() || {};
  console.log("بعد:", JSON.stringify(after.seasons || {}));
  process.exit(0);
})().catch(e => { console.error(e); process.exit(1); });
