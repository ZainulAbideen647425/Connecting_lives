import { initializeApp, deleteApp } from "firebase/app";
import {
  getAuth,
  createUserWithEmailAndPassword,
  signOut,
} from "firebase/auth";
import {
  getFirestore,
  collection,
  addDoc,
  serverTimestamp,
} from "firebase/firestore";
import { firebaseConfig } from "./firebaseConfig";

export const isConfigured = !String(firebaseConfig.apiKey).includes("PASTE");

export const app = isConfigured ? initializeApp(firebaseConfig) : null;
export const auth = app ? getAuth(app) : null;
export const db = app ? getFirestore(app) : null;

/** Add-only activity log entry. */
export async function logAction(action, targetId = "", details = "") {
  const u = auth.currentUser;
  if (!u) return;
  try {
    await addDoc(collection(db, "activity_logs"), {
      actorId: u.uid,
      actorEmail: u.email,
      action,
      targetId,
      details,
      source: "admin_portal",
      createdAt: serverTimestamp(),
    });
  } catch (e) {
    console.warn("Could not write log", e);
  }
}

/**
 * Creates a login (email + password) for an inmate tablet WITHOUT logging
 * the admin out. It uses a second, temporary Firebase app instance.
 * Returns the new user's uid.
 */
export async function createLoginWithoutSwitching(email, password) {
  const tempApp = initializeApp(firebaseConfig, "temp-" + Date.now());
  try {
    const tempAuth = getAuth(tempApp);
    const cred = await createUserWithEmailAndPassword(tempAuth, email, password);
    await signOut(tempAuth);
    return cred.user.uid;
  } finally {
    await deleteApp(tempApp);
  }
}

export function friendlyError(e) {
  const s = String(e?.code || e?.message || e);
  if (s.includes("invalid-credential")) return "Wrong email or password.";
  if (s.includes("email-already-in-use")) return "This email is already registered.";
  if (s.includes("weak-password")) return "Password must be at least 6 characters.";
  if (s.includes("permission-denied")) return "Permission denied. Is this account an admin?";
  return e?.message || s;
}
