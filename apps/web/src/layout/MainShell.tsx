import { NavLink, Outlet, useNavigate } from 'react-router-dom';
import { useAuth } from '../context/AuthProvider';
import { useGeo } from '../context/GeoProvider';
import './shell.css';

export function MainShell() {
  const { logout } = useAuth();
  const { label } = useGeo();
  const nav = useNavigate();

  return (
    <div className="shell">
      <header className="shell-top">
        <span className="brand">Breathe</span>
        <span className="loc">{label}</span>
        <button type="button" className="icon-btn" onClick={() => nav('/notifications')} title="Notifications">🔔</button>
      </header>
      <main className="shell-main">
        <Outlet />
      </main>
      <nav className="shell-nav">
        <NavLink to="/home" className={({ isActive }) => isActive ? 'active' : ''}>Home</NavLink>
        <NavLink to="/trips" className={({ isActive }) => isActive ? 'active' : ''}>Trips</NavLink>
        <NavLink to="/profile" className={({ isActive }) => isActive ? 'active' : ''}>Profile</NavLink>
      </nav>
      <button type="button" className="logout-fab" onClick={async () => { await logout(); nav('/login'); }}>Logout</button>
    </div>
  );
}
