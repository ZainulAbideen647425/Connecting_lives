import { useEffect, useState } from "react";
import { doc, getDoc, serverTimestamp, setDoc } from "firebase/firestore";
import { auth, db, logAction, friendlyError } from "../firebase";
import { DEFAULT_RULES } from "../agent";

/**
 * The jail can change what the AI Agent looks for WITHOUT changing code.
 * Saved in Firestore at settings/ai_rules and read by the Cloud Function.
 */
export default function AiRules() {
  const [rules, setRules] = useState("");
  const [model, setModel] = useState("");
  const [msg, setMsg] = useState("");

  useEffect(() => {
    getDoc(doc(db, "settings", "ai_rules")).then((d) => {
      setRules(d.exists() ? d.data().rules : DEFAULT_RULES);
      setModel(d.exists() ? d.data().model || "" : "");
    });
  }, []);

  async function save() {
    try {
      await setDoc(doc(db, "settings", "ai_rules"), {
        rules,
        model: model.trim(),
        updatedBy: auth.currentUser.email,
        updatedAt: serverTimestamp(),
      });
      await logAction("update_ai_rules", "settings/ai_rules");
      setMsg("Saved. New messages will be checked with these rules.");
    } catch (e) {
      setMsg(friendlyError(e));
    }
  }

  return (
    <div>
      <h1>AI rules</h1>
      <p className="muted">
        These rules tell the AI Agent what counts as restricted content. Write one rule per line in
        plain English. The AI only gives a risk level and reason; supervisors always make the final decision.
      </p>
      <div className="card">
        <textarea rows={16} value={rules} onChange={(e) => setRules(e.target.value)} />
        <label>
          AI model (optional, leave empty for default <code>gemini-flash-latest</code>)
          <input value={model} onChange={(e) => setModel(e.target.value)} placeholder="gemini-flash-latest" />
        </label>
        <div className="actions">
          <button className="btn" onClick={save}>Save rules</button>
          <button className="btn secondary" onClick={() => setRules(DEFAULT_RULES)}>Reset to default</button>
        </div>
        {msg && <p className="small">{msg}</p>}
      </div>
    </div>
  );
}
