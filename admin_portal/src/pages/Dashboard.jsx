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
import { Icon } from "../icons.jsx";

const STATUS_LABEL = {
  pending: "Pending",
  needs_review: "Under review",
  approved: "Approved",
  rejected: "Rejected",
};
const RISK_ORDER = { high: 0, unassessed: 1, medium: 2, low: 3 };
const RISK_COLORS = { low: "#0b4a26", medium: "#22c55e", high: "#dc2626", unassessed: "#7c3aed" };
const JAIL_COLORS = ["#0b4a26", "#116b37", "#22c55e", "#86efac"];
const QUICK_REASONS = [
  "Mentions a meeting or delivery",
  "Contains a phone number",
  "Names another inmate",
  "Coded or unclear language",
  "Threat or abusive language",
];
// Words a supervisor should look at closely. This is a simple keyword list
// to help reading; it is separate from the AI Agent's decision.
const WATCH_WORDS = [
  "parcel", "package", "packet", "deewar", "diwar", "wall", "baje", "tayyar", "ready", "bring", "weapon",
  "pistol", "phone", "mobile", "number", "call", "paise", "money", "escape", "bhaag", "boys", "job",
  "white stuff", "same place", "maal", "saman", "guard", "raat", "night",
];
const WATCH_RE = new RegExp(`(\\b(?:${WATCH_WORDS.join("|")})\\w*|\\d{7,})`, "gi");

const startOfDay = (d) => new Date(d.getFullYear(), d.getMonth(), d.getDate());
const secs = (ts) => ts?.seconds || 0;

export default function Dashboard() {
  const [messages, setMessages] = useState([]);
  const [analysis, setAnalysis] = useState({});
  const [inmates, setInmates] = useState({});
  const [logs, setLogs] = useState([]);
  const [statusFilter, setStatusFilter] = useState("open");
  const [riskFilter, setRiskFilter] = useState("all");
  const [search, setSearch] = useState("");
  const [selectedId, setSelectedId] = useState(null);
  const [alert, setAlert] = useState("");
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
    const un3 = onSnapshot(collection(db, "inmates"), (s) => {
      const map = {};
      s.docs.forEach((d) => (map[d.id] = d.data()));
      setInmates(map);
    }, () => {});
    const q4 = query(collection(db, "activity_logs"), orderBy("createdAt", "desc"), limit(5));
    const un4 = onSnapshot(q4, (s) => setLogs(s.docs.map((d) => ({ id: d.id, ...d.data() }))), () => {});
    return () => {
      un1();
      un2();
      un3();
      un4();
    };
  }, []);

  useEffect(() => {
    if (!toast) return;
    const t = setTimeout(() => setToast(""), 3500);
    return () => clearTimeout(t);
  }, [toast]);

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
          jail: inmates[m.inmateId]?.jail || "",
        };
      }),
    [messages, analysis, inmates]
  );

  // Alert the admin when a NEW high-risk message arrives.
  useEffect(() => {
    const highOpen = rows.filter((r) => r.risk === "high" && r.status === "needs_review");
    const ids = new Set(highOpen.map((r) => r.id));
    if (seenHigh.current) {
      const fresh = highOpen.filter((r) => !seenHigh.current.has(r.id));
      if (fresh.length) setAlert(`HIGH RISK: new message from ${fresh[0].senderName} to ${fresh[0].inmateName}`);
    }
    seenHigh.current = ids;
  }, [rows]);

  const counts = useMemo(() => {
    const c = { pending: 0, needs_review: 0, approved: 0, rejected: 0, flagged: 0, high: 0, open: 0 };
    const today = startOfDay(new Date()).getTime() / 1000;
    const yesterday = today - 86400;
    const day = { approvedToday: 0, approvedYesterday: 0, rejectedToday: 0, rejectedYesterday: 0 };
    let oldestOpen = null;
    rows.forEach((r) => {
      c[r.status] = (c[r.status] || 0) + 1;
      const open = r.status === "needs_review" || r.status === "pending";
      if (open) {
        c.open++;
        if (!oldestOpen || secs(r.createdAt) < oldestOpen) oldestOpen = secs(r.createdAt);
      }
      if (open && (r.risk === "medium" || r.risk === "high" || r.risk === "unassessed")) c.flagged++;
      if (open && r.risk === "high") c.high++;
      const d = secs(r.decidedAt);
      if (r.status === "approved" || r.status === "rejected") {
        const key = r.status === "approved" ? "approved" : "rejected";
        if (d >= today) day[key + "Today"]++;
        else if (d >= yesterday) day[key + "Yesterday"]++;
      }
    });
    const waitHours = oldestOpen ? Math.max(0, Math.round((Date.now() / 1000 - oldestOpen) / 3600)) : 0;
    return { ...c, ...day, waitHours };
  }, [rows]);

  const riskMix = useMemo(() => {
    const since = Date.now() / 1000 - 7 * 86400;
    const mix = { low: 0, medium: 0, high: 0, unassessed: 0 };
    rows.forEach((r) => {
      if (secs(r.createdAt) >= since && mix[r.risk] !== undefined) mix[r.risk]++;
    });
    return mix;
  }, [rows]);

  const months = useMemo(() => {
    const now = new Date();
    const list = [];
    for (let i = 5; i >= 0; i--) {
      const d = new Date(now.getFullYear(), now.getMonth() - i, 1);
      list.push({ key: `${d.getFullYear()}-${d.getMonth()}`, label: d.toLocaleString("en-GB", { month: "short" }), received: 0, approved: 0 });
    }
    const byKey = Object.fromEntries(list.map((m) => [m.key, m]));
    rows.forEach((r) => {
      if (!r.createdAt?.toDate) return;
      const d = r.createdAt.toDate();
      const m = byKey[`${d.getFullYear()}-${d.getMonth()}`];
      if (!m) return;
      m.received++;
      if (r.status === "approved") m.approved++;
    });
    return list;
  }, [rows]);

  const jails = useMemo(() => {
    const map = {};
    rows.forEach((r) => {
      const j = r.jail || "Unknown jail";
      map[j] = (map[j] || 0) + 1;
    });
    const total = rows.length || 1;
    return Object.entries(map)
      .sort((a, b) => b[1] - a[1])
      .slice(0, 4)
      .map(([name, n], i) => ({ name, pct: Math.round((n / total) * 100), color: JAIL_COLORS[i] }));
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
        return secs(b.createdAt) - secs(a.createdAt);
      });
  }, [rows, statusFilter, riskFilter, search]);

  const selected = rows.find((r) => r.id === selectedId);

  function afterDecision(m, decision) {
    setToast(`${decision === "approved" ? "Approved" : "Rejected"}: message from ${m.senderName}.`);
    const next = filtered.find((r) => r.id !== m.id && (r.status === "pending" || r.status === "needs_review"));
    setSelectedId(next ? next.id : null);
  }

  const delta = (a, b) => {
    const d = a - b;
    return { text: `${d >= 0 ? "+" : ""}${d} vs yesterday`, d };
  };
  const ap = delta(counts.approvedToday, counts.approvedYesterday);
  const rj = delta(counts.rejectedToday, counts.rejectedYesterday);

  return (
    <>
      <div className="page-head">
        <h1>Review Report</h1>
        <div className="muted">Messages from families, checked by the AI Agent, decided by you.</div>
      </div>
      {alert && (
        <div className="alert high" onClick={() => setAlert("")}>
          {alert} <span className="small">(click to dismiss)</span>
        </div>
      )}

      <div className="top-grid">
        <div className="stats">
          <Stat dark icon="clock" label="Open for review" value={counts.open}
            pill={counts.open ? `Oldest ${counts.waitHours} h` : "All clear"} note={`${counts.pending} waiting for AI`}
            onClick={() => { setStatusFilter("open"); setRiskFilter("all"); }} />
          <Stat icon="check" label="Approved today" value={counts.approvedToday} pill={ap.text} red={ap.d < 0}
            note={`${counts.approved} approved in total`} onClick={() => setStatusFilter("approved")} />
          <Stat icon="x" label="Rejected today" value={counts.rejectedToday} pill={rj.text} red={rj.d > 0}
            note={`${counts.rejected} rejected in total`} onClick={() => setStatusFilter("rejected")} />
          <Stat icon="alert" label="High risk open" value={counts.high} pill={counts.high ? "Act now" : "None"} red={counts.high > 0}
            note={`${counts.flagged} flagged in total`} onClick={() => { setStatusFilter("open"); setRiskFilter("high"); }} />
        </div>
        <RiskCard mix={riskMix} />
      </div>

      <div className="chart-grid">
        <MonthChart months={months} />
        <JailCard jails={jails} />
      </div>

      <div className="split">
        <div className="card">
          <h3>Review Queue</h3>
          <div className="card-sub">{filtered.length} messages shown. Click one to review it.</div>
          <div className="filters">
            <input placeholder="Search sender, inmate or text..." value={search} onChange={(e) => setSearch(e.target.value)} />
            <select value={statusFilter} onChange={(e) => setStatusFilter(e.target.value)} aria-label="Status">
              <option value="open">Open (pending + under review)</option>
              <option value="all">All statuses</option>
              <option value="pending">Pending</option>
              <option value="needs_review">Under review</option>
              <option value="approved">Approved</option>
              <option value="rejected">Rejected</option>
            </select>
          </div>
          <div className="filters" role="group" aria-label="Risk level">
            {["all", "high", "medium", "low", "unassessed", "waiting"].map((r) => (
              <button key={r} className={"chip" + (riskFilter === r ? " on" : "")} onClick={() => setRiskFilter(r)}>
                {r === "all" ? "All risks" : r === "waiting" ? "Waiting for AI" : r[0].toUpperCase() + r.slice(1)}
              </button>
            ))}
          </div>
          <div className="table-wrap">
            <table className="table">
              <thead>
                <tr>
                  <th>Sender</th>
                  <th>Inmate</th>
                  <th>Message · AI risk · status</th>
                </tr>
              </thead>
              <tbody>
                {filtered.map((r) => (
                  <tr
                    key={r.id}
                    className={(r.id === selectedId ? "selected " : "") + (r.risk === "high" && r.status === "needs_review" ? "row-high" : "")}
                    onClick={() => setSelectedId(r.id)}
                  >
                    <td className="nowrap">{r.senderName}<div className="small muted">{fmt(r.createdAt)}</div></td>
                    <td className="nowrap">{r.inmateName}<div className="small muted">{r.inmateId}</div></td>
                    <td>
                      <div className="ellipsis">{r.text}</div>
                      <div style={{ display: "flex", gap: 6, marginTop: 6, flexWrap: "wrap" }}>
                        <RiskBadge risk={r.risk} />
                        <span className={"badge " + r.status}>{STATUS_LABEL[r.status] || r.status}</span>
                      </div>
                    </td>
                  </tr>
                ))}
                {!filtered.length && (
                  <tr><td colSpan={3} className="muted center-text">No messages match.</td></tr>
                )}
              </tbody>
            </table>
          </div>
          {logs.length > 0 && (
            <>
              <h3 style={{ fontSize: 15, marginTop: 20 }}>Latest activity</h3>
              <ul className="timeline">
                {logs.map((l) => (
                  <li key={l.id}>
                    <span className="dot" style={{ background: logColor(l.action) }} />
                    <span><b>{l.actorEmail || l.actorId}</b> {String(l.action || "").replaceAll("_", " ")} {l.targetId && <span className="muted">{l.targetId}</span>}</span>
                    <span className="when">{fmt(l.createdAt)}</span>
                  </li>
                ))}
              </ul>
            </>
          )}
        </div>
        {selected && (
          <Detail key={selected.id} m={selected} onClose={() => setSelectedId(null)} onDecided={afterDecision} />
        )}
      </div>
      {toast && <div className="toast" role="status">{toast}</div>}
    </>
  );
}

function Detail({ m, onClose, onDecided }) {
  const [remark, setRemark] = useState(m.adminRemark || "");
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState("");
  const decided = m.status === "approved" || m.status === "rejected";
  const decideRef = useRef(null);

  async function decide(decision) {
    if (decision === "rejected" && !remark.trim()) {
      setError("Please pick a reason or write a remark explaining the rejection.");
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
      onDecided(m, decision);
    } catch (e) {
      setError(friendlyError(e));
    } finally {
      setBusy(false);
    }
  }
  decideRef.current = decide;

  // Keyboard shortcuts: A = approve, R = reject, Esc = close (not while typing).
  useEffect(() => {
    if (decided) return;
    const onKey = (e) => {
      const tag = (e.target?.tagName || "").toLowerCase();
      if (tag === "input" || tag === "textarea" || tag === "select" || e.ctrlKey || e.metaKey || e.altKey) return;
      const k = e.key.toLowerCase();
      if (k === "a") decideRef.current("approved");
      else if (k === "r") decideRef.current("rejected");
      else if (k === "escape") onClose();
    };
    window.addEventListener("keydown", onKey);
    return () => window.removeEventListener("keydown", onKey);
  }, [decided, onClose]);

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

  const parts = String(m.text || "").split(WATCH_RE);

  return (
    <div className="card detail">
      <div className="detail-head">
        <div>
          <div className="small muted">{fmt(m.createdAt)} · {STATUS_LABEL[m.status] || m.status}</div>
          <h3>{m.senderName} → {m.inmateName}</h3>
          <div className="small muted">{m.senderEmail} · {m.inmateId}{m.jail && ` · ${m.jail}`}</div>
        </div>
        <button className="btn secondary small-btn" onClick={onClose}>Close</button>
      </div>
      <div className="message-text">
        {parts.map((p, i) => (i % 2 === 1 ? <mark key={i}>{p}</mark> : <span key={i}>{p}</span>))}
      </div>
      <p className="small muted">Highlighted words are from a watch list to help you read; they are not the AI's decision.</p>
      {m.imageUrl && (
        <div>
          <p className="small muted">Attached image (check it yourself, the AI does not check images):</p>
          <a href={m.imageUrl} target="_blank" rel="noreferrer"><img src={m.imageUrl} alt="attachment" className="attachment" /></a>
        </div>
      )}
      <div className="ai-box">
        <div className="ai-title"><Icon name="star" size={16} /> AI assessment <RiskBadge risk={m.risk} /></div>
        {m.categories.length > 0 && <div className="small"><b>Categories:</b> {m.categories.join(", ").replaceAll("_", " ")}</div>}
        <div style={{ fontSize: 14, lineHeight: 1.55 }}>{m.reason || (m.risk === "waiting" ? "Waiting for the AI Agent..." : "")}</div>
        <div className="small muted">The AI only gives advice. You make the final decision.</div>
        {browserAiAvailable && !decided && (
          <button className="btn secondary small-btn" disabled={busy} onClick={runAi}>Run AI check</button>
        )}
      </div>
      {!decided && (
        <div>
          <div className="small muted" style={{ fontWeight: 600 }}>Quick rejection reasons</div>
          <div className="reasons">
            {QUICK_REASONS.map((r) => (
              <button key={r} className={"chip reason" + (remark === r ? " on" : "")} onClick={() => setRemark(remark === r ? "" : r)}>{r}</button>
            ))}
          </div>
        </div>
      )}
      <label>
        Remark {decided ? "" : "(required when rejecting, the family sees it)"}
        <textarea rows={3} value={remark} disabled={decided} onChange={(e) => setRemark(e.target.value)} />
      </label>
      {error && <p className="error">{error}</p>}
      {decided ? (
        <p className="muted">Decision made on {fmt(m.decidedAt)}.</p>
      ) : (
        <>
          <div className="actions">
            <button className="btn ok" disabled={busy} onClick={() => decide("approved")}>Approve <kbd>A</kbd></button>
            <button className="btn danger" disabled={busy} onClick={() => decide("rejected")}>Reject <kbd>R</kbd></button>
          </div>
          <p className="small muted">Shortcuts: A approve, R reject, Esc close.</p>
        </>
      )}
    </div>
  );
}

function Stat({ label, value, note, pill, red, dark, icon, onClick }) {
  return (
    <button className={"stat" + (dark ? " dark" : "")} onClick={onClick}>
      <div className="stat-top">
        <div className="stat-icon"><Icon name={icon} size={20} /></div>
        {pill && <span className={"pill" + (red ? " red" : "")}>{pill}</span>}
      </div>
      <div className="stat-label">{label}</div>
      <div style={{ display: "flex", alignItems: "flex-end", gap: 14 }}>
        <span className="stat-value">{value}</span>
        <span className="stat-note">{note}</span>
      </div>
    </button>
  );
}

function RiskCard({ mix }) {
  const entries = Object.entries(mix).filter(([, n]) => n > 0);
  const total = entries.reduce((s, [, n]) => s + n, 0);
  let acc = 0;
  const stops = entries.map(([k, n]) => {
    const a = acc;
    acc += (n / total) * 360;
    return `${RISK_COLORS[k]} ${a}deg ${acc}deg`;
  });
  const bg = total ? `conic-gradient(${stops.join(", ")})` : "var(--border)";
  return (
    <div className="card mint-card" style={{ marginBottom: 0 }}>
      <h3>Risk Statistic</h3>
      <div className="card-sub">AI risk of messages in the last 7 days</div>
      <div className="pie" style={{ background: bg }} role="img"
        aria-label={`Risk mix: ${Object.entries(mix).map(([k, n]) => `${k} ${n}`).join(", ")}`} />
      {Object.entries(mix).map(([k, n]) => (
        <div className="legend-row" key={k}>
          <span className="sw" style={{ background: RISK_COLORS[k] }} />
          <span className="lbl">{k[0].toUpperCase() + k.slice(1)} risk</span>
          <span>{n}</span>
          <span className={"pill" + (k === "high" && n > 0 ? " red" : "")}>{total ? Math.round((n / total) * 100) : 0}%</span>
        </div>
      ))}
    </div>
  );
}

function MonthChart({ months }) {
  const [hover, setHover] = useState(-1);
  const max = Math.max(4, ...months.map((m) => m.received));
  const step = Math.ceil(max / 4);
  const top = step * 4;
  const cols = { gridTemplateColumns: `repeat(${months.length}, minmax(0, 1fr))` };
  const h = hover >= 0 ? months[hover] : null;
  return (
    <div className="card" style={{ marginBottom: 0 }}>
      <div style={{ display: "flex", justifyContent: "space-between", flexWrap: "wrap", gap: 8 }}>
        <div>
          <h3 style={{ marginBottom: 4 }}>Messages per Month</h3>
          <div className="small muted">{h ? `${h.label}: ${h.received} received, ${h.approved} approved` : "Received vs approved, last 6 months"}</div>
        </div>
        <div className="chart-legend">
          <span><span className="dot" style={{ background: "#22c55e" }} />Received</span>
          <span><span className="dot" style={{ background: "#0b4a26" }} />Approved</span>
        </div>
      </div>
      <div className="bars" style={{ marginTop: 16 }}>
        <div className="bars-axis">{[4, 3, 2, 1, 0].map((i) => <span key={i}>{step * i}</span>)}</div>
        <div className="bars-plot" style={cols}>
          {months.map((m, i) => (
            <div key={m.key} className="bar-col" onMouseEnter={() => setHover(i)} onMouseLeave={() => setHover(-1)}>
              <div className="bar" style={{ height: `${(m.received / top) * 100}%`, background: "#22c55e" }} />
              <div className="bar" style={{ height: `${(m.approved / top) * 100}%`, background: "#0b4a26" }} />
            </div>
          ))}
        </div>
      </div>
      <div className="bars-labels" style={cols}>{months.map((m) => <span key={m.key}>{m.label}</span>)}</div>
    </div>
  );
}

function JailCard({ jails }) {
  const spots = [
    { left: 0, top: 14, size: 104, font: 20 },
    { left: 84, top: 52, size: 66, font: 15 },
    { left: 70, top: 0, size: 46, font: 13 },
    { left: 34, top: 106, size: 42, font: 12 },
  ];
  return (
    <div className="card" style={{ marginBottom: 0 }}>
      <h3>Messages by Jail</h3>
      <div className="card-sub">Share of all messages</div>
      {jails.length === 0 ? (
        <p className="muted">No messages yet.</p>
      ) : (
        <>
          <div className="bubbles" aria-hidden="true">
            {jails.map((j, i) => (
              <div key={j.name} className="bubble" style={{
                left: spots[i].left, top: spots[i].top, width: spots[i].size, height: spots[i].size, fontSize: spots[i].font,
                background: j.color, color: i >= 2 ? "#052e16" : "#fff",
              }}>{j.pct}%</div>
            ))}
          </div>
          {jails.map((j) => (
            <div className="jail-row" key={j.name}>
              <div className="top"><span>{j.name}</span><span className="muted">{j.pct}%</span></div>
              <div className="track"><div style={{ width: `${j.pct}%`, background: j.color }} /></div>
            </div>
          ))}
        </>
      )}
    </div>
  );
}

function logColor(action = "") {
  if (action.includes("approve")) return "#22c55e";
  if (action.includes("reject")) return "#dc2626";
  if (action.includes("ai")) return "#d97706";
  return "#0b4a26";
}

export function RiskBadge({ risk }) {
  const label = { waiting: "Waiting for AI", unassessed: "Unassessed" }[risk] || `${risk} risk`;
  return <span className={"badge " + risk}>{label}</span>;
}

export function fmt(ts) {
  if (!ts?.toDate) return "...";
  return ts.toDate().toLocaleString("en-GB", { day: "numeric", month: "short", hour: "2-digit", minute: "2-digit" });
}
