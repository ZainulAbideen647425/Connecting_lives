import { useEffect, useState } from "react";
import { collection, onSnapshot } from "firebase/firestore";
import { db } from "../firebase";

export default function Users() {
  const [users, setUsers] = useState([]);
  const [role, setRole] = useState("all");
  const [search, setSearch] = useState("");

  useEffect(
    () => onSnapshot(collection(db, "users"), (s) => setUsers(s.docs.map((d) => ({ id: d.id, ...d.data() })))),
    []
  );

  const shown = users
    .filter((u) => role === "all" || u.role === role)
    .filter((u) => [u.name, u.email, u.phone, u.cnic].join(" ").toLowerCase().includes(search.toLowerCase()));

  return (
    <div>
      <h1>Users</h1>
      <div className="filters">
        <input placeholder="Search name, email, phone, CNIC..." value={search} onChange={(e) => setSearch(e.target.value)} />
        <select value={role} onChange={(e) => setRole(e.target.value)}>
          <option value="all">All roles</option>
          <option value="family">Family</option>
          <option value="inmate">Inmate</option>
          <option value="admin">Admin</option>
        </select>
      </div>
      <table className="table">
        <thead>
          <tr><th>Name</th><th>Email</th><th>Role</th><th>Phone</th><th>CNIC</th><th>Inmate ID</th></tr>
        </thead>
        <tbody>
          {shown.map((u) => (
            <tr key={u.id}>
              <td>{u.name}</td>
              <td>{u.email}</td>
              <td><span className={"badge role-" + u.role}>{u.role}</span></td>
              <td>{u.phone || ""}</td>
              <td>{u.cnic || ""}</td>
              <td>{u.inmateId || ""}</td>
            </tr>
          ))}
        </tbody>
      </table>
    </div>
  );
}
