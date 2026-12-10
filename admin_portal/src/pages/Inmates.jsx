import { useEffect, useState } from "react";
import {
  collection,
  doc,
  onSnapshot,
  orderBy,
  query,
  serverTimestamp,
  setDoc,
  updateDoc,
  arrayUnion,
  arrayRemove,
  getDoc,
} from "firebase/firestore";
import { db, logAction, createLoginWithoutSwitching, friendlyError } from "../firebase";

export default function Inmates() {
  const [inmates, setInmates] = useState([]);
  const [form, setForm] = useState({ inmateNumber: "", name: "", jail: "", block: "" });
  const [error, setError] = useState("");
  const [search, setSearch] = useState("");

  useEffect(
    () =>
      onSnapshot(query(collection(db, "inmates"), orderBy("inmateNumber")), (s) =>
        setInmates(s.docs.map((d) => ({ id: d.id, ...d.data() })))
      ),
    []
  );

  async function addInmate(e) {
    e.preventDefault();
    setError("");
    const id = form.inmateNumber.trim().toUpperCase().replace(/[^A-Z0-9-]/g, "");
    if (!id) return setError("Inmate number is required (letters, numbers and - only).");
    try {
      if ((await getDoc(doc(db, "inmates", id))).exists()) return setError("This inmate number already exists.");
      await setDoc(doc(db, "inmates", id), {
        inmateNumber: id,
        name: form.name.trim(),
        jail: form.jail.trim(),
        block: form.block.trim(),
        authorisedFamilyEmails: [],
        userId: null,
        createdAt: serverTimestamp(),
      });
      await logAction("add_inmate", id, form.name);
      setForm({ inmateNumber: "", name: "", jail: form.jail, block: "" });
    } catch (err) {
      setError(friendlyError(err));
    }
  }

  const shown = inmates.filter((i) =>
    [i.inmateNumber, i.name, i.jail].join(" ").toLowerCase().includes(search.toLowerCase())
  );

  return (
    <div>
      <h1>Inmates</h1>
      <form className="card form-row" onSubmit={addInmate}>
        <h3>Add inmate</h3>
        <input placeholder="Inmate number e.g. INM-001" value={form.inmateNumber} onChange={(e) => setForm({ ...form, inmateNumber: e.target.value })} required />
        <input placeholder="Full name" value={form.name} onChange={(e) => setForm({ ...form, name: e.target.value })} required />
        <input placeholder="Jail e.g. Camp Jail Lahore" value={form.jail} onChange={(e) => setForm({ ...form, jail: e.target.value })} required />
        <input placeholder="Block / barrack" value={form.block} onChange={(e) => setForm({ ...form, block: e.target.value })} />
        <button className="btn">Add</button>
        {error && <p className="error">{error}</p>}
      </form>
      <input className="search" placeholder="Search inmates..." value={search} onChange={(e) => setSearch(e.target.value)} />
      {shown.map((i) => <InmateCard key={i.id} inmate={i} />)}
      {!shown.length && <p className="muted">No inmates yet.</p>}
    </div>
  );
}

function InmateCard({ inmate }) {
  const [email, setEmail] = useState("");
  const [login, setLogin] = useState({ email: "", password: "" });
  const [msg, setMsg] = useState("");
  const [busy, setBusy] = useState(false);
  const ref = doc(db, "inmates", inmate.id);

  async function addFamily(e) {
    e.preventDefault();
    const em = email.trim().toLowerCase();
    if (!em) return;
    await updateDoc(ref, { authorisedFamilyEmails: arrayUnion(em) });
    await logAction("authorise_family", inmate.id, em);
    setEmail("");
  }

  async function removeFamily(em) {
    if (!window.confirm(`Remove ${em} from authorised contacts?`)) return;
    await updateDoc(ref, { authorisedFamilyEmails: arrayRemove(em) });
    await logAction("remove_family", inmate.id, em);
  }

  async function createTabletLogin(e) {
    e.preventDefault();
    setBusy(true);
    setMsg("");
    try {
      const uid = await createLoginWithoutSwitching(login.email.trim(), login.password);
      await setDoc(doc(db, "users", uid), {
        name: inmate.name,
        email: login.email.trim().toLowerCase(),
        role: "inmate",
        inmateId: inmate.id,
        fcmTokens: [],
        createdAt: serverTimestamp(),
      });
      await updateDoc(ref, { userId: uid });
      await logAction("create_inmate_login", inmate.id, login.email);
      setMsg("Tablet login created. Give these details to the jail staff for the tablet.");
      setLogin({ email: "", password: "" });
    } catch (err) {
      setMsg(friendlyError(err));
    } finally {
      setBusy(false);
    }
  }

  return (
    <div className="card">
      <h3>
        {inmate.name} <span className="muted">· {inmate.inmateNumber}</span>
      </h3>
      <p className="small">{inmate.jail} {inmate.block && `· ${inmate.block}`}</p>
      <div className="two-col">
        <div>
          <b>Authorised family contacts</b>
          <ul className="chips">
            {(inmate.authorisedFamilyEmails || []).map((em) => (
              <li key={em}>
                {em} <button className="link" onClick={() => removeFamily(em)}>remove</button>
              </li>
            ))}
            {!(inmate.authorisedFamilyEmails || []).length && <li className="muted">None yet</li>}
          </ul>
          <form onSubmit={addFamily} className="inline">
            <input type="email" placeholder="family member's email" value={email} onChange={(e) => setEmail(e.target.value)} />
            <button className="btn secondary">Authorise</button>
          </form>
        </div>
        <div>
          <b>Inmate tablet login</b>
          {inmate.userId ? (
            <p className="small">Login created ✓</p>
          ) : (
            <form onSubmit={createTabletLogin} className="inline">
              <input type="email" placeholder="login email" value={login.email} onChange={(e) => setLogin({ ...login, email: e.target.value })} required />
              <input type="text" placeholder="password (min 6)" value={login.password} onChange={(e) => setLogin({ ...login, password: e.target.value })} required minLength={6} />
              <button className="btn secondary" disabled={busy}>Create</button>
            </form>
          )}
          {msg && <p className="small">{msg}</p>}
        </div>
      </div>
    </div>
  );
}
