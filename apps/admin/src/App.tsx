import type { ReactNode } from 'react';
import { BrowserRouter, Navigate, Route, Routes } from 'react-router-dom';
import { QueryClient, QueryClientProvider } from '@tanstack/react-query';
import { AuthProvider, useAuth } from './context/AuthProvider';
import DashboardPage from './pages/DashboardPage';
import LoginPage from './pages/LoginPage';
import MlOpsPage from './pages/MlOpsPage';
import UsersTripsPage from './pages/UsersTripsPage';
import './index.css';

const qc = new QueryClient();

function PrivateRoute({ children }: { children: ReactNode }) {
  const { loggedIn, ready } = useAuth();
  if (!ready) return <p>Loading…</p>;
  return loggedIn ? <>{children}</> : <Navigate to="/login" replace />;
}

export default function App() {
  return (
    <QueryClientProvider client={qc}>
      <AuthProvider>
        <BrowserRouter>
          <Routes>
            <Route path="/login" element={<LoginPage />} />
            <Route
              path="/"
              element={(
                <PrivateRoute>
                  <DashboardPage />
                </PrivateRoute>
              )}
            />
            <Route
              path="/ml-ops"
              element={(
                <PrivateRoute>
                  <MlOpsPage />
                </PrivateRoute>
              )}
            />
            <Route
              path="/users-trips"
              element={(
                <PrivateRoute>
                  <UsersTripsPage />
                </PrivateRoute>
              )}
            />
            <Route path="*" element={<Navigate to="/" replace />} />
          </Routes>
        </BrowserRouter>
      </AuthProvider>
    </QueryClientProvider>
  );
}
