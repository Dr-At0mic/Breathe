import type { ReactNode } from 'react';
import { Link, useLocation } from 'react-router-dom';
import { useAuth } from '../context/AuthProvider';
import './admin-layout.css';

const NAV = [
  { to: '/', label: 'ML Dashboard' },
  { to: '/ml-ops', label: 'Drift & Versions' },
  { to: '/users-trips', label: 'Users & Trips' },
];

export default function AdminLayout({ children }: { children: ReactNode }) {
  const { user, logout } = useAuth();
  const location = useLocation();

  return (
    <div className="admin">
      <header className="admin-header">
        <h1>Breathe Admin</h1>
        <nav className="admin-nav">
          {NAV.map((item) => (
            <Link
              key={item.to}
              to={item.to}
              className={location.pathname === item.to ? 'active' : ''}
            >
              {item.label}
            </Link>
          ))}
        </nav>
        <span className="admin-user">{user?.email}</span>
        <button type="button" className="logout-btn" onClick={() => logout()}>
          Sign out
        </button>
      </header>
      {children}
    </div>
  );
}
