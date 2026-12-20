// سكربت تصفير الريلز — يمسح رابط الفيديو (video) وتاريخه (vidAt) من كل المنتجات
// الحالية، حتى تختفي كل الريلز الحالية من شاشة "ريلز"، وتبقى فاضية لحد ما
// يضيف المدير فيديوهات جديدة من لوحة الإدارة. ما يلمس أي شي ثاني بالمنتج
// (الاسم، السعر، المخزون، الصور...إلخ).
//
// يشتغل مرة وحدة فقط عبر GitHub Actions (workflow_dispatch يدوي).

const admin = require("firebase-admin");

function initAdmin() {
  const raw = process.env.FIREBASE_SERVICE_ACCOUNT;
  if (!raw) {
    console.error("FIREBASE_SERVICE_ACCOUNT secret مو موجود.");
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

(async () => {
  const db = initAdmin();
  const snap = await db.collection("products").get();
  const toClear = snap.docs.filter((d) => {
    const v = d.data().video;
    return typeof v === "string" && v.trim().length > 0;
  });

  console.log(`لكينا ${snap.size} منتج، منهم ${toClear.length} عندهم فيديو.`);

  if (!toClear.length) {
    console.log("ماكو فيديوهات أصلاً، ماكو شي يتصفر.");
    process.exit(0);
  }

  const chunks = [];
  for (let i = 0; i < toClear.length; i += 400) chunks.push(toClear.slice(i, i + 400));

  for (const chunk of chunks) {
    const batch = db.batch();
    chunk.forEach((d) => {
      batch.update(d.ref, {
        video: admin.firestore.FieldValue.delete(),
        vidAt: admin.firestore.FieldValue.delete(),
      });
    });
    await batch.commit();
    console.log(`انصفّر ${chunk.length} منتج.`);
  }

  console.log(`خلص. انصفّر الفيديو من ${toClear.length} منتج — صفحة الريلز هسه فاضية.`);
  process.exit(0);
})().catch((e) => {
  console.error(e);
  process.exit(1);
});
