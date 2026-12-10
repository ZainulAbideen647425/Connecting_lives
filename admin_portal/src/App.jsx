import { useEffect, useState } from "react";
import { BrowserRouter, NavLink, Navigate, Route, Routes } from "react-router-dom";
import { onAuthStateChanged, signInWithEmailAndPassword, signOut } from "firebase/auth";
import { doc, getDoc } from "firebase/firestore";
import { auth, db, isConfigured, logAction, friendlyError } from "./firebase";
import Dashboard from "./pages/Dashboard.jsx";
import Inmates from "./pages/Inmates.jsx";
import Users from "./pages/Users.jsx";
import Logs from "./pages/Logs.jsx";
import AiRules from "./pages/AiRules.jsx";

export default function App() {
  const [user, setUser] = useState(undefined); // undefined = loading
  const [isAdmin, setIsAdmin] = useState(false);

  useEffect(() => {
    if (!isConfigured) return;
    return onAuthStateChanged(auth, async (u) => {
      if (!u) {
        setUser(null);
        setIsAdmin(false);
        return;
      }
      const profile = await getDoc(doc(db, "users", u.uid)).catch(() => null);
      setIsAdmin(profile?.exists() && profile.data().role === "admin");
      setUser(u);
    });
  }, []);

  if (!isConfigured) return <NotConfigured />;
  if (user === undefined) return <div className="center">Loading...</div>;
  if (!user) return <Login />;
  if (!isAdmin) return <NotAdmin user={user} />;

  return (
    <BrowserRouter>
      <div className="layout">
        <aside className="sidebar">
          <h2>Connecting Lives</h2>
          <p className="muted small">Admin / Supervisor Portal</p>
          <nav>
            <NavLink to="/" end>Dashboard</NavLink>
            <NavLink to="/inmates">Inmates</NavLink>
            <NavLink to="/users">Users</NavLink>
            <NavLink to="/logs">Activity logs</NavLink>
            <NavLink to="/ai-rules">AI rules</NavLink>
          </nav>
          <div className="sidebar-footer">
            <div className="small">{user.email}</div>
            <button
              className="btn secondary"
              onClick={async () => {
                await logAction("logout", user.uid);
                await signOut(auth);
              }}
            >
              Log out
            </button>
          </div>
        </aside>
        <main className="content">
          <Routes>
            <Route path="/" element={<Dashboard />} />
            <Route path="/inmates" element={<Inmates />} />
            <Route path="/users" element={<Users />} />
            <Route path="/logs" element={<Logs />} />
            <Route path="/ai-rules" element={<AiRules />} />
            <Route path="*" element={<Navigate to="/" />} />
          </Routes>
        </main>
      </div>
    </BrowserRouter>
  );
}

function Login() {
  const [email, setEmail] = useState("");
  const [password, setPassword] = useState("");
  const [error, setError] = useState("");
  const [busy, setBusy] = useState(false);

  async function submit(e) {
    e.preventDefault();
    setBusy(true);
    setError("");
    try {
      const cred = await signInWithEmailAndPassword(auth, email.trim(), password);
      await logAction("admin_login", cred.user.uid);
    } catch (err) {
      setError(friendlyError(err));
    } finally {
      setBusy(false);
    }
  }

  return (
    <div className="center">
      <form className="card login" onSubmit={submit}>
        <h1>Connecting Lives</h1>
        <p className="muted">Admin / Supervisor Portal</p>
        <label>Email<input value={email} onChange={(e) => setEmail(e.target.value)} type="email" required /></label>
        <label>Password<input value={password} onChange={(e) => setPassword(e.target.value)} type="password" required /></label>
        {error && <p className="error">{error}</p>}
        <button className="btn" disabled={busy}>{busy ? "Logging in..." : "Log in"}</button>
      </form>
    </div>
  );
}

function NotAdmin({ user }) {
  return (
    <div className="center">
      <div className="card login">
        <h2>Not an admin account</h2>
        <p>
          <b>{user.email}</b> is logged in, but its role is not <code>admin</code>.
        </p>
        <p className="small">
          To make this account an admin: Firebase console &gt; Firestore Database &gt; users &gt;
          document <code>{user.uid}</code> &gt; set field <code>role</code> to <code>admin</code>.
          If the document does not exist, create it with fields <code>role = admin</code>,{" "}
          <code>email</code> and <code>name</code>. Then reload this page.
        </p>
        <button className="btn secondary" onClick={() => signOut(auth)}>Log out</button>
      </div>
    </div>
  );
}

function NotConfigured() {
  return (
    <div className="center">
      <div className="card login">
        <h2>Firebase is not configured</h2>
        <p>
          Open <code>admin_portal/src/firebaseConfig.js</code> and paste your Firebase web app
          config. See README.md, Step 5.
        </p>
      </div>
    </div>
  );
}
