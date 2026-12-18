// فحص توكنات الإشعارات: يرسل "dry run" (ما يوصل لأي جهاز) ويطبع حالة كل توكن ونوعه
const admin = require("firebase-admin");
admin.initializeApp({ credential: admin.credential.cert(JSON.parse(process.env.FIREBASE_SERVICE_ACCOUNT)) });
const db = admin.firestore();

(async () => {
  const snap = await db.collection("pushTokens").get();
  const docs = snap.docs.map(d => ({ id: d.id, ...d.data() })).filter(d => d.token);
  console.log(`عدد التوكنات: ${docs.length}`);
  const resp = await admin.messaging().sendEachForMulticast({
    tokens: docs.map(d => d.token),
    notification: { title: "test", body: "test" },
  }, true);
  resp.responses.forEach((r, i) => {
    const d = docs[i];
    const kind = d.native || d.platform || (d.token.includes(":APA91") ? "fcm" : "?");
    const upd = d.updatedAt ? new Date(d.updatedAt).toISOString().slice(0, 16) : "-";
    const keys = Object.keys(d).filter(k => !["token", "id"].includes(k)).join(",");
    console.log(`#${i} [${kind}] ${r.success ? "OK" : r.error.code + " — " + r.error.message.slice(0, 140)} | upd=${upd} | name=${d.name || ""} | keys=${keys}`);
  });
  process.exit(0);
})().catch(e => { console.error(e); process.exit(1); });
