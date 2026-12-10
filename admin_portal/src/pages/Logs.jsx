import { useEffect, useState } from "react";
import { collection, limit, onSnapshot, orderBy, query } from "firebase/firestore";
import { db } from "../firebase";
import { fmt } from "./Dashboard.jsx";

export default function Logs() {
  const [logs, setLogs] = useState([]);
  const [search, setSearch] = useState("");

  useEffect(
    () =>
      onSnapshot(query(collection(db, "activity_logs"), orderBy("createdAt", "desc"), limit(300)), (s) =>
        setLogs(s.docs.map((d) => ({ id: d.id, ...d.data() })))
      ),
    []
  );

  const shown = logs.filter((l) =>
    [l.actorEmail, l.action, l.targetId, l.details, l.source].join(" ").toLowerCase().includes(search.toLowerCase())
  );

  return (
    <div>
      <h1>Activity logs</h1>
      <p className="muted small">Add-only record of every action. Nobody can edit or delete these (Firestore rules).</p>
      <input className="search" placeholder="Search logs..." value={search} onChange={(e) => setSearch(e.target.value)} />
      <table className="table">
        <thead>
          <tr><th>Time</th><th>Who</th><th>Action</th><th>Target</th><th>Details</th><th>Source</th></tr>
        </thead>
        <tbody>
          {shown.map((l) => (
            <tr key={l.id}>
              <td className="nowrap">{fmt(l.createdAt)}</td>
              <td>{l.actorEmail}</td>
              <td><code>{l.action}</code></td>
              <td className="small">{l.targetId}</td>
              <td className="small">{l.details}</td>
              <td className="small">{l.source}</td>
            </tr>
          ))}
        </tbody>
      </table>
    </div>
  );
}
