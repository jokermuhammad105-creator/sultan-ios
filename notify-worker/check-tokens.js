const admin = require("firebase-admin");
function initAdmin() {
  const key = JSON.parse(process.env.FIREBASE_SERVICE_ACCOUNT);
  admin.initializeApp({ credential: admin.credential.cert(key) });
  return admin.firestore();
}
(async () => {
  const db = initAdmin();
  const snap = await db.collection("pushTokens").get();
  console.log("pushTokens count:", snap.size);
  snap.forEach(d => {
    const v = d.data();
    console.log(d.id, "token:", (v.token||"").slice(0,20)+"...", "updatedAt:", new Date(v.updatedAt).toISOString());
  });
  process.exit(0);
})().catch(e => { console.error(e); process.exit(1); });
