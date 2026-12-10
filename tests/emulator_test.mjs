/**
 * End-to-end test of the whole message workflow + security rules,
 * running against the Firebase Emulator (no real Firebase project needed).
 *
 * From the project root folder:
 *   firebase emulators:exec --project demo-connecting-lives "node tests/emulator_test.mjs"
 */
import { initializeApp as initAdmin } from "firebase-admin/app";
import { getFirestore as adminDb, FieldValue } from "firebase-admin/firestore";
import { getAuth as adminAuth } from "firebase-admin/auth";
import { initializeApp, deleteApp } from "firebase/app";
import { getAuth, connectAuthEmulator, signInWithEmailAndPassword, createUserWithEmailAndPassword } from "firebase/auth";
import {
  getFirestore, connectFirestoreEmulator, doc, setDoc, getDoc, getDocs, addDoc, updateDoc,
  collection, query, where, orderBy, serverTimestamp, writeBatch,
} from "firebase/firestore";

const PROJECT = "demo-connecting-lives";
process.env.FIRESTORE_EMULATOR_HOST ??= "127.0.0.1:8080";
process.env.FIREBASE_AUTH_EMULATOR_HOST ??= "127.0.0.1:9099";

initAdmin({ projectId: PROJECT });
const adb = adminDb();
const aauth = adminAuth();

let passed = 0, failed = 0;
function check(name, ok) {
  if (ok) { passed++; console.log("  PASS", name); } else { failed++; console.log("  FAIL", name); }
}
async function denied(name, fn) {
  try { await fn(); check(name + " (should be denied)", false); }
  catch (e) { check(name + " is denied", String(e.code || e).includes("permission-denied")); }
}
const sleep = (ms) => new Promise((r) => setTimeout(r, ms));

async function client(email, password, create = false) {
  const app = initializeApp({ projectId: PROJECT, apiKey: "fake-key" }, email);
  const auth = getAuth(app);
  connectAuthEmulator(auth, "http://127.0.0.1:9099", { disableWarnings: true });
  const db = getFirestore(app);
  connectFirestoreEmulator(db, "127.0.0.1", 8080);
  const cred = create
    ? await createUserWithEmailAndPassword(auth, email, password)
    : await signInWithEmailAndPassword(auth, email, password);
  return { app, db, uid: cred.user.uid };
}

console.log("Seeding admin, inmate and tablet login...");
const adminUser = await aauth.createUser({ email: "admin@jail.pk", password: "admin123" });
await adb.doc(`users/${adminUser.uid}`).set({ role: "admin", name: "Supervisor", email: "admin@jail.pk" });
await adb.doc("inmates/INM-001").set({
  inmateNumber: "INM-001", name: "Ali Raza", jail: "Camp Jail Lahore", block: "B-2",
  authorisedFamilyEmails: ["family@test.pk"],
});
await adb.doc("inmates/INM-002").set({
  inmateNumber: "INM-002", name: "Other Inmate", jail: "Camp Jail Lahore", block: "C-1",
  authorisedFamilyEmails: [],
});
const tablet = await aauth.createUser({ email: "inm001@jail.pk", password: "tablet123" });
await adb.doc(`users/${tablet.uid}`).set({ role: "inmate", inmateId: "INM-001", name: "Ali Raza", email: "inm001@jail.pk" });

console.log("\n1. Family registration and sending");
const fam = await client("family@test.pk", "family123", true);
await denied("Family creating its own profile as admin", () =>
  setDoc(doc(fam.db, "users", fam.uid), { role: "admin", name: "x", email: "family@test.pk" }));
await setDoc(doc(fam.db, "users", fam.uid), { role: "family", name: "Sana", email: "family@test.pk", fcmTokens: [] });
check("Family can create own family profile", true);
await denied("Family changing own role to admin", () => updateDoc(doc(fam.db, "users", fam.uid), { role: "admin" }));

const mine = await getDocs(query(collection(fam.db, "inmates"), where("authorisedFamilyEmails", "array-contains", "family@test.pk")));
check("Family sees only authorised inmate (1 result)", mine.size === 1 && mine.docs[0].id === "INM-001");

const msgData = (inmateId, text) => ({
  senderId: fam.uid, senderName: "Sana", senderEmail: "family@test.pk",
  inmateId, inmateName: "Ali Raza", text, imageUrl: null, imagePath: null,
  status: "pending", createdAt: serverTimestamp(),
});
const msgRef = await addDoc(collection(fam.db, "messages"), msgData("INM-001", "Ammi theek hain, dua karein."));
check("Family can send message to authorised inmate", !!msgRef.id);
await denied("Family sending to a NOT authorised inmate", () => addDoc(collection(fam.db, "messages"), msgData("INM-002", "hi")));
await denied("Family sending a message already 'approved'", () =>
  addDoc(collection(fam.db, "messages"), { ...msgData("INM-001", "hi"), status: "approved" }));

console.log("\n2. AI Cloud Function (no valid key, so the SAFE FALLBACK must happen)");
let msgSnap;
for (let i = 0; i < 40; i++) {
  msgSnap = await adb.doc(`messages/${msgRef.id}`).get();
  if (msgSnap.get("status") !== "pending") break;
  await sleep(500);
}
const ai = await adb.doc(`ai_analysis/${msgRef.id}`).get();
check("Function moved message to needs_review", msgSnap.get("status") === "needs_review");
check("AI failure gives 'unassessed', NOT approved", ai.exists && ai.get("riskLevel") === "unassessed");
await denied("Family reading AI analysis", () => getDoc(doc(fam.db, "ai_analysis", msgRef.id)));

console.log("\n3. Inmate tablet");
const inm = await client("inm001@jail.pk", "tablet123");
const inboxQ = query(collection(inm.db, "messages"), where("inmateId", "==", "INM-001"), where("status", "==", "approved"), orderBy("createdAt", "desc"));
check("Inmate inbox is empty before approval", (await getDocs(inboxQ)).size === 0);
await denied("Inmate reading an unapproved message", () => getDoc(doc(inm.db, "messages", msgRef.id)));
await denied("Inmate listing all messages", () => getDocs(collection(inm.db, "messages")));
await denied("Family approving its own message", () => updateDoc(doc(fam.db, "messages", msgRef.id), { status: "approved" }));

console.log("\n4. Admin decision");
const adm = await client("admin@jail.pk", "admin123");
const b = writeBatch(adm.db);
b.update(doc(adm.db, "messages", msgRef.id), { status: "approved", adminRemark: "OK", decidedAt: serverTimestamp(), decidedBy: adm.uid });
b.set(doc(adm.db, "decisions", msgRef.id), { messageId: msgRef.id, adminId: adm.uid, decision: "approved", remark: "OK", createdAt: serverTimestamp() });
await b.commit();
check("Admin can approve with a decision record", true);
check("Inmate inbox has 1 message after approval", (await getDocs(inboxQ)).size === 1);
await denied("Admin editing message text", () => updateDoc(doc(adm.db, "messages", msgRef.id), { text: "changed" }));
await denied("Changing a decision record", () => updateDoc(doc(adm.db, "decisions", msgRef.id), { decision: "rejected" }));

console.log("\n5. Activity logs are add-only");
const logRef = await addDoc(collection(fam.db, "activity_logs"), { actorId: fam.uid, action: "test", createdAt: serverTimestamp() });
check("Family can add a log", !!logRef.id);
await denied("Family reading logs", () => getDoc(doc(fam.db, "activity_logs", logRef.id)));
await denied("Admin editing a log", () => updateDoc(doc(adm.db, "activity_logs", logRef.id), { action: "x" }));
await denied("Faking another user's log", () => addDoc(collection(fam.db, "activity_logs"), { actorId: "someone-else", action: "x" }));
const aiLogs = await adb.collection("activity_logs").where("actorId", "==", "ai_agent").get();
check("AI Agent wrote a log entry", aiLogs.size >= 1);

for (const c of [fam, inm, adm]) await deleteApp(c.app);
console.log(`\n${passed} passed, ${failed} failed`);
process.exit(failed ? 1 : 0);
