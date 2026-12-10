/**
 * Connecting Lives - Cloud Functions (Node.js 22, 2nd gen)
 *
 * 1. screenNewMessage : runs when a message is created.
 *    Sends the text to the AI Agent, saves the risk level in ai_analysis,
 *    and moves the message from "pending" to "needs_review".
 *    If the AI fails, the message is NEVER auto-approved: it is marked
 *    "unassessed" and goes to manual review.
 *
 * 2. notifyOnStatusChange : runs when a message's status changes to
 *    approved / rejected and sends push notifications (FCM) to the family
 *    member and (for approved messages) to the inmate's tablet.
 */
const { onDocumentCreated, onDocumentUpdated } = require("firebase-functions/v2/firestore");
const { defineSecret, defineString } = require("firebase-functions/params");
const { setGlobalOptions, logger } = require("firebase-functions/v2");
const { initializeApp } = require("firebase-admin/app");
const { getFirestore, FieldValue } = require("firebase-admin/firestore");
const { getMessaging } = require("firebase-admin/messaging");
const { analyseMessage } = require("./agent");

initializeApp();
const db = getFirestore();

setGlobalOptions({ region: "us-central1", maxInstances: 5 });

// Set with:  firebase functions:secrets:set GEMINI_API_KEY
const GEMINI_API_KEY = defineSecret("GEMINI_API_KEY");
// Optional: change the model without code changes (asked during deploy).
const GEMINI_MODEL = defineString("GEMINI_MODEL", { default: "gemini-flash-latest" });

exports.screenNewMessage = onDocumentCreated(
  { document: "messages/{messageId}", secrets: [GEMINI_API_KEY], timeoutSeconds: 60 },
  async (event) => {
    const snap = event.data;
    if (!snap) return;
    const messageId = event.params.messageId;
    const msg = snap.data();
    if (msg.status !== "pending") return;

    const started = Date.now();
    let result;
    let error = null;
    let model = GEMINI_MODEL.value();

    try {
      const settings = await db.doc("settings/ai_rules").get();
      const rules = settings.exists ? settings.get("rules") : undefined;
      if (settings.exists && settings.get("model")) model = settings.get("model");
      result = await analyseMessage({
        apiKey: GEMINI_API_KEY.value(),
        model,
        rules,
        text: msg.text,
      });
    } catch (e) {
      // SAFE FALLBACK: never auto-approve, send to manual review.
      error = String(e && e.message ? e.message : e);
      logger.error("AI Agent failed", { messageId, error });
      result = {
        risk_level: "unassessed",
        categories: [],
        reason: "AI check failed or gave an invalid answer. Please review manually.",
      };
    }

    const batch = db.batch();
    batch.set(db.doc(`ai_analysis/${messageId}`), {
      messageId,
      riskLevel: result.risk_level,
      categories: result.categories,
      reason: result.reason,
      model,
      error,
      latencyMs: Date.now() - started,
      createdAt: FieldValue.serverTimestamp(),
    });
    batch.update(snap.ref, { status: "needs_review" });
    batch.set(db.collection("activity_logs").doc(), {
      actorId: "ai_agent",
      actorEmail: "ai_agent",
      action: "ai_screened",
      targetId: messageId,
      details: `risk=${result.risk_level}`,
      source: "cloud_function",
      createdAt: FieldValue.serverTimestamp(),
    });
    await batch.commit();
  }
);

exports.notifyOnStatusChange = onDocumentUpdated("messages/{messageId}", async (event) => {
  const before = event.data.before.data();
  const after = event.data.after.data();
  if (before.status === after.status) return;
  if (!["approved", "rejected"].includes(after.status)) return;

  const sends = [];

  // Family member who sent the message.
  const sender = await db.doc(`users/${after.senderId}`).get();
  const familyTokens = sender.exists ? sender.get("fcmTokens") || [] : [];
  sends.push(
    pushTo(familyTokens, {
      title: after.status === "approved" ? "Message approved" : "Message rejected",
      body:
        after.status === "approved"
          ? `Your message to ${after.inmateName} was delivered.`
          : `Your message to ${after.inmateName} was not approved.`,
    }, after.senderId)
  );

  // Inmate tablet - only for approved messages.
  if (after.status === "approved") {
    const inmates = await db.collection("users").where("inmateId", "==", after.inmateId).get();
    inmates.forEach((u) =>
      sends.push(
        pushTo(u.get("fcmTokens") || [], {
          title: "New message",
          body: `You have a new message from ${after.senderName}.`,
        }, u.id)
      )
    );
  }
  await Promise.all(sends);
});

/** Sends a push notification and removes tokens that are no longer valid. */
async function pushTo(tokens, notification, uid) {
  if (!tokens.length) return;
  const res = await getMessaging().sendEachForMulticast({ tokens, notification });
  const bad = [];
  res.responses.forEach((r, i) => {
    if (!r.success && r.error && /registration-token-not-registered|invalid-argument/.test(r.error.code)) {
      bad.push(tokens[i]);
    }
  });
  if (bad.length) {
    await db.doc(`users/${uid}`).update({
      fcmTokens: FieldValue.arrayRemove(...bad),
    });
  }
}
