import { NavLink, Outlet, useNavigate } from 'react-router-dom';
import { useAuth } from '../context/AuthProvider';
import { useGeo } from '../context/GeoProvider';
import { CyberAtmosphere } from '../components/cyber';
import './shell.css';

const NAV_MAIN = [
  { to: '/home', label: 'Home', icon: '⌂' },
  { to: '/home/metrics', label: 'Metrics', icon: '◆' },
  { to: '/home/forecast', label: 'Forecast', icon: '◈' },
  { to: '/trips', label: 'Trips', icon: '➤' },
  { to: '/profile', label: 'Profile', icon: '◎' },
] as const;

const NAV_SECONDARY = [
  { to: '/notifications', label: 'Alerts', icon: '◉' },
  { to: '/help', label: 'Help', icon: '?' },
] as const;

export function MainShell() {
  const { logout, user } = useAuth();
  const { label } = useGeo();
  const nav = useNavigate();

  return (
    <div className="dash">
      <CyberAtmosphere />

      <aside className="dash-sidebar cyber-chamfer" aria-label="Main navigation">
        <div className="dash-sidebar__brand">
          <span
            className="dash-sidebar__logo cyber-glitch"
            data-text="BREATHE"
          >
            Breathe
          </span>
          <span className="dash-sidebar__tag">AQI // GRID</span>
        </div>

        <nav className="dash-sidebar__nav">
          <p className="dash-sidebar__section">Modules</p>
          {NAV_MAIN.map((item) => (
            <NavLink
              key={item.to}
              to={item.to}
              className={({ isActive }) =>
                `dash-nav-link${isActive ? ' dash-nav-link--active' : ''}`
              }
              end={item.to === '/home'}
            >
              <span className="dash-nav-link__diamond" aria-hidden="true">
                <span>{item.icon}</span>
              </span>
              <span>{item.label}</span>
            </NavLink>
          ))}

          <p className="dash-sidebar__section">System</p>
          {NAV_SECONDARY.map((item) => (
            <NavLink
              key={item.to}
              to={item.to}
              className={({ isActive }) =>
                `dash-nav-link${isActive ? ' dash-nav-link--active' : ''}`
              }
            >
              <span className="dash-nav-link__diamond" aria-hidden="true">
                <span>{item.icon}</span>
              </span>
              <span>{item.label}</span>
            </NavLink>
          ))}
        </nav>

        <div className="dash-sidebar__footer">
          <div className="dash-sidebar__user">
            <span className="dash-sidebar__user-dot" aria-hidden="true" />
            <div>
              <p className="dash-sidebar__user-name">
                {user?.displayName || user?.email || 'Operator'}
              </p>
              <p className="dash-sidebar__user-loc">{label}</p>
            </div>
          </div>
          <button
            type="button"
            className="dash-sidebar__logout"
            onClick={async () => {
              await logout();
              nav('/login');
            }}
          >
            Logout
          </button>
        </div>
      </aside>

      <div className="dash-main">
        <header className="dash-topbar cyber-chamfer-sm">
          <div>
            <p className="dash-topbar__eyebrow">LIVE MONITOR</p>
            <p className="dash-topbar__loc">{label}</p>
          </div>
          <button
            type="button"
            className="dash-topbar__notify"
            onClick={() => nav('/notifications')}
            title="Notifications"
          >
            <span className="dash-topbar__notify-icon" aria-hidden="true">◉</span>
            Alerts
          </button>
        </header>

        <main className="dash-content">
          <Outlet />
        </main>
      </div>
    </div>
  );
}
