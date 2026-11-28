// سكربت تصفير بيانات الزبائن — يحذف كل بيانات الزبائن (حسابات، طلبيات، إشعارات،
// توكنات الإشعارات، محادثات، تقييمات، كوبونات) ويخلي المنتجات والموظفين وإعدادات
// المتجر زي ما هي بدون أي تغيير.
//
// يشتغل مرة وحدة فقط عبر GitHub Actions (workflow_dispatch يدوي، مو على جدول).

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

// هذولة بس الي ينحذفون. "products", "staff", "banners", "settings", "secret",
// "staffCodes", "members" ما نلمسهم إطلاقاً.
const COLLECTIONS_TO_WIPE = [
  "customers",
  "orders",
  "notifications",
  "pushTokens",
  "chats",
  "reviews",
  "coupons",
  "pushQueue",
];

async function main() {
  const db = initAdmin();
  console.log("بداية التصفير...\n");

  for (const name of COLLECTIONS_TO_WIPE) {
    const before = await db.collection(name).limit(1).get();
    if (before.empty) {
      console.log(`- ${name}: فاضي أصلاً، تجاوزته.`);
      continue;
    }
    await db.recursiveDelete(db.collection(name));
    console.log(`✓ انحذف كامل: ${name}`);
  }

  console.log("\nتأكيد نهائي (لازم تطلع كلها 0):");
  for (const name of COLLECTIONS_TO_WIPE) {
    const snap = await db.collection(name).limit(1).get();
    console.log(`  ${name}: ${snap.empty ? "فاضي ✓" : "!! ما زال فيه بيانات"}`);
  }

  console.log("\nخلص التصفير. المنتجات والموظفين وإعدادات المتجر ما انلمست.");
}

main()
  .then(() => process.exit(0))
  .catch(e => {
    console.error("خطأ عام:", e);
    process.exit(1);
  });
