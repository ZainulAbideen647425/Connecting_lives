import { useEffect, useMemo, useRef, useState } from "react";
import {
  collection,
  doc,
  getDoc,
  limit,
  onSnapshot,
  orderBy,
  query,
  serverTimestamp,
  setDoc,
  updateDoc,
  writeBatch,
} from "firebase/firestore";
import { auth, db, logAction, friendlyError } from "../firebase";
import { analyseInBrowser, browserAiAvailable } from "../agent";

const STATUS_LABEL = {
  pending: "Pending",
  needs_review: "Under review",
  approved: "Approved",
  rejected: "Rejected",
};
const RISK_ORDER = { high: 0, unassessed: 1, medium: 2, low: 3 };

export default function Dashboard() {
  const [messages, setMessages] = useState([]);
  const [analysis, setAnalysis] = useState({});
  const [statusFilter, setStatusFilter] = useState("open");
  const [riskFilter, setRiskFilter] = useState("all");
  const [search, setSearch] = useState("");
  const [selectedId, setSelectedId] = useState(null);
  const [toast, setToast] = useState("");
  const seenHigh = useRef(null);

  useEffect(() => {
    const q1 = query(collection(db, "messages"), orderBy("createdAt", "desc"), limit(500));
    const un1 = onSnapshot(q1, (s) => setMessages(s.docs.map((d) => ({ id: d.id, ...d.data() }))));
    const q2 = query(collection(db, "ai_analysis"), orderBy("createdAt", "desc"), limit(500));
    const un2 = onSnapshot(q2, (s) => {
      const map = {};
      s.docs.forEach((d) => (map[d.id] = d.data()));
      setAnalysis(map);
    });
    return () => {
      un1();
      un2();
    };
  }, []);

  // Join messages with their AI result.
  const rows = useMemo(
    () =>
      messages.map((m) => {
        const a = analysis[m.id];
        return {
          ...m,
          risk: a?.riskLevel || (m.status === "pending" ? "waiting" : "unassessed"),
          reason: a?.reason || "",
          categories: a?.categories || [],
        };
      }),
    [messages, analysis]
  );

  // Alert the admin when a NEW high-risk message arrives.
  useEffect(() => {
    const highOpen = rows.filter((r) => r.risk === "high" && r.status === "needs_review");
    const ids = new Set(highOpen.map((r) => r.id));
    if (seenHigh.current) {
      const fresh = highOpen.filter((r) => !seenHigh.current.has(r.id));
      if (fresh.length) setToast(`HIGH RISK: new message from ${fresh[0].senderName} to ${fresh[0].inmateName}`);
    }
    seenHigh.current = ids;
  }, [rows]);

  const counts = useMemo(() => {
    const c = { pending: 0, needs_review: 0, approved: 0, rejected: 0, flagged: 0, high: 0 };
    rows.forEach((r) => {
      c[r.status] = (c[r.status] || 0) + 1;
      const open = r.status === "needs_review" || r.status === "pending";
      if (open && (r.risk === "medium" || r.risk === "high" || r.risk === "unassessed")) c.flagged++;
      if (open && r.risk === "high") c.high++;
    });
    return c;
  }, [rows]);

  const filtered = useMemo(() => {
    const s = search.trim().toLowerCase();
    return rows
      .filter((r) =>
        statusFilter === "all"
          ? true
          : statusFilter === "open"
          ? r.status === "pending" || r.status === "needs_review"
          : r.status === statusFilter
      )
      .filter((r) => (riskFilter === "all" ? true : r.risk === riskFilter))
      .filter(
        (r) =>
          !s ||
          [r.senderName, r.senderEmail, r.inmateName, r.inmateId, r.text]
            .join(" ")
            .toLowerCase()
            .includes(s)
      )
      .sort((a, b) => {
        // Open items: high risk first. Then newest first.
        if (statusFilter === "open") {
          const d = (RISK_ORDER[a.risk] ?? 4) - (RISK_ORDER[b.risk] ?? 4);
          if (d) return d;
        }
        return (b.createdAt?.seconds || 0) - (a.createdAt?.seconds || 0);
      });
  }, [rows, statusFilter, riskFilter, search]);

  const selected = rows.find((r) => r.id === selectedId);

  return (
    <div>
      <h1>Dashboard</h1>
      {toast && (
        <div className="alert high" onClick={() => setToast("")}>
          {toast} <span className="small">(click to dismiss)</span>
        </div>
      )}
      <div className="stats">
        <Stat label="Pending (AI)" value={counts.pending} onClick={() => setStatusFilter("pending")} />
        <Stat label="Under review" value={counts.needs_review} onClick={() => setStatusFilter("needs_review")} />
        <Stat label="Flagged" value={counts.flagged} tone="medium" onClick={() => { setStatusFilter("open"); setRiskFilter("all"); }} />
        <Stat label="High risk" value={counts.high} tone="high" onClick={() => { setStatusFilter("open"); setRiskFilter("high"); }} />
        <Stat label="Approved" value={counts.approved} tone="ok" onClick={() => setStatusFilter("approved")} />
        <Stat label="Rejected" value={counts.rejected} onClick={() => setStatusFilter("rejected")} />
      </div>

      <div className="filters">
        <input placeholder="Search sender, inmate or text..." value={search} onChange={(e) => setSearch(e.target.value)} />
        <select value={statusFilter} onChange={(e) => setStatusFilter(e.target.value)}>
          <option value="open">Open (pending + under review)</option>
          <option value="all">All statuses</option>
          <option value="pending">Pending</option>
          <option value="needs_review">Under review</option>
          <option value="approved">Approved</option>
          <option value="rejected">Rejected</option>
        </select>
        <select value={riskFilter} onChange={(e) => setRiskFilter(e.target.value)}>
          <option value="all">All risk levels</option>
          <option value="high">High</option>
          <option value="medium">Medium</option>
          <option value="low">Low</option>
          <option value="unassessed">Unassessed</option>
          <option value="waiting">Waiting for AI</option>
        </select>
      </div>

      <div className="split">
        <table className="table">
          <thead>
            <tr>
              <th>Date</th>
              <th>Sender</th>
              <th>Inmate</th>
              <th>Message</th>
              <th>AI risk</th>
              <th>Status</th>
            </tr>
          </thead>
          <tbody>
            {filtered.map((r) => (
              <tr
                key={r.id}
                className={(r.id === selectedId ? "selected " : "") + (r.risk === "high" && r.status === "needs_review" ? "row-high" : "")}
                onClick={() => setSelectedId(r.id)}
              >
                <td className="nowrap">{fmt(r.createdAt)}</td>
                <td>{r.senderName}</td>
                <td>{r.inmateName}</td>
                <td className="ellipsis">{r.text}</td>
                <td><RiskBadge risk={r.risk} /></td>
                <td>{STATUS_LABEL[r.status] || r.status}</td>
              </tr>
            ))}
            {!filtered.length && (
              <tr><td colSpan={6} className="muted center-text">No messages match.</td></tr>
            )}
          </tbody>
        </table>
        {selected && <Detail key={selected.id} m={selected} onClose={() => setSelectedId(null)} />}
      </div>
    </div>
  );
}

function Detail({ m, onClose }) {
  const [remark, setRemark] = useState(m.adminRemark || "");
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState("");
  const decided = m.status === "approved" || m.status === "rejected";

  async function decide(decision) {
    if (decision === "rejected" && !remark.trim()) {
      setError("Please write a remark explaining the rejection.");
      return;
    }
    if (m.risk === "high" && decision === "approved" &&
        !window.confirm("The AI marked this message HIGH risk. Approve anyway?")) return;
    setBusy(true);
    setError("");
    try {
      const admin = auth.currentUser;
      const batch = writeBatch(db);
      batch.update(doc(db, "messages", m.id), {
        status: decision,
        adminRemark: remark.trim(),
        decidedAt: serverTimestamp(),
        decidedBy: admin.uid,
      });
      batch.set(doc(db, "decisions", m.id), {
        messageId: m.id,
        adminId: admin.uid,
        adminEmail: admin.email,
        decision,
        remark: remark.trim(),
        aiRiskAtDecision: m.risk,
        createdAt: serverTimestamp(),
      });
      await batch.commit();
      await logAction(decision === "approved" ? "approve_message" : "reject_message", m.id, remark.trim());
    } catch (e) {
      setError(friendlyError(e));
    } finally {
      setBusy(false);
    }
  }

  async function runAi() {
    setBusy(true);
    setError("");
    try {
      const settings = await getDoc(doc(db, "settings", "ai_rules"));
      const r = await analyseInBrowser(m.text, settings.data()?.rules, settings.data()?.model);
      await setDoc(doc(db, "ai_analysis", m.id), {
        messageId: m.id,
        riskLevel: r.risk_level,
        categories: r.categories,
        reason: r.reason,
        model: "browser-fallback",
        createdAt: serverTimestamp(),
      });
      if (m.status === "pending") await updateDoc(doc(db, "messages", m.id), { status: "needs_review" });
      await logAction("ai_screened_browser", m.id, `risk=${r.risk_level}`);
    } catch (e) {
      setError("AI check failed: " + friendlyError(e) + " - review the message manually.");
    } finally {
      setBusy(false);
    }
  }

  return (
    <div className="card detail">
      <div className="detail-head">
        <h3>Message</h3>
        <button className="btn secondary small-btn" onClick={onClose}>Close</button>
      </div>
      <p><b>From:</b> {m.senderName} <span className="muted">({m.senderEmail})</span></p>
      <p><b>To inmate:</b> {m.inmateName} <span className="muted">({m.inmateId})</span></p>
      <p><b>Sent:</b> {fmt(m.createdAt)}</p>
      <p><b>Status:</b> {STATUS_LABEL[m.status] || m.status}</p>
      <div className="message-text">{m.text}</div>
      {m.imageUrl && (
        <div>
          <p className="small muted">Attached image (check it yourself, the AI does not check images):</p>
          <a href={m.imageUrl} target="_blank" rel="noreferrer"><img src={m.imageUrl} alt="attachment" className="attachment" /></a>
        </div>
      )}
      <div className={"ai-box " + m.risk}>
        <div><b>AI risk:</b> <RiskBadge risk={m.risk} /></div>
        {m.categories.length > 0 && <div className="small"><b>Categories:</b> {m.categories.join(", ")}</div>}
        <div className="small">{m.reason || (m.risk === "waiting" ? "Waiting for the AI Agent..." : "")}</div>
        <div className="small muted">The AI only gives advice. You make the final decision.</div>
        {browserAiAvailable && !decided && (
          <button className="btn secondary small-btn" disabled={busy} onClick={runAi}>Run AI check</button>
        )}
      </div>
      <label>
        Remark {decided ? "" : "(required when rejecting)"}
        <textarea rows={3} value={remark} disabled={decided} onChange={(e) => setRemark(e.target.value)} />
      </label>
      {error && <p className="error">{error}</p>}
      {decided ? (
        <p className="muted">Decision made on {fmt(m.decidedAt)}.</p>
      ) : (
        <div className="actions">
          <button className="btn ok" disabled={busy} onClick={() => decide("approved")}>Approve</button>
          <button className="btn danger" disabled={busy} onClick={() => decide("rejected")}>Reject</button>
        </div>
      )}
    </div>
  );
}

function Stat({ label, value, tone, onClick }) {
  return (
    <div className={"stat " + (tone || "")} onClick={onClick}>
      <div className="stat-value">{value}</div>
      <div className="stat-label">{label}</div>
    </div>
  );
}

export function RiskBadge({ risk }) {
  const label = { waiting: "Waiting", unassessed: "Unassessed" }[risk] || risk;
  return <span className={"badge " + risk}>{label}</span>;
}

export function fmt(ts) {
  if (!ts?.toDate) return "...";
  return ts.toDate().toLocaleString("en-GB", { day: "numeric", month: "short", hour: "2-digit", minute: "2-digit" });
}
