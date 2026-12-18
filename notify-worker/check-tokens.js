// فحص توكنات الإشعارات: يعرف نوع كل جهاز (آيفون/أندرويد/متصفح) عن طريق Instance ID API
const admin = require("firebase-admin");
const creds = JSON.parse(process.env.FIREBASE_SERVICE_ACCOUNT);
admin.initializeApp({ credential: admin.credential.cert(creds) });
const db = admin.firestore();

(async () => {
  const { access_token } = await admin.app().options.credential.getAccessToken();
  const snap = await db.collection("pushTokens").get();
  const docs = snap.docs.map(d => ({ id: d.id, ...d.data() })).filter(d => d.token);
  console.log(`عدد التوكنات: ${docs.length}`);
  for (const [i, d] of docs.entries()) {
    let info = "";
    try {
      const r = await fetch(`https://iid.googleapis.com/iid/info/${d.token}?details=true`, {
        headers: { Authorization: `Bearer ${access_token}`, access_token_auth: "true" },
      });
      const j = await r.json();
      info = `${r.status} platform=${j.platform || "?"} app=${j.application || "?"} ver=${j.applicationVersion || ""} sandbox=${j.attestStatus || ""} ${j.error || ""} ${JSON.stringify(j).slice(0, 200)}`;
    } catch (e) {
      info = "iid err " + e.message;
    }
    const upd = d.updatedAt ? new Date(d.updatedAt).toISOString().slice(0, 16) : "-";
    console.log(`#${i} upd=${upd} name=${d.name || ""} | ${info}`);
  }
  process.exit(0);
})().catch(e => { console.error(e); process.exit(1); });
