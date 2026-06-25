import type { ReactNode } from 'react';
import { BrowserRouter, Navigate, Route, Routes } from 'react-router-dom';
import { QueryClient, QueryClientProvider } from '@tanstack/react-query';
import { AuthProvider, useAuth } from './context/AuthProvider';
import { GeoProvider } from './context/GeoProvider';
import { MainShell } from './layout/MainShell';
import LoginPage from './pages/auth/LoginPage';
import RegisterPage from './pages/auth/RegisterPage';
import ForgotPasswordPage from './pages/auth/ForgotPasswordPage';
import HomePage from './pages/home/HomePage';
import ForecastInsightsPage from './pages/home/ForecastInsightsPage';
import MetricsDetailPage from './pages/home/MetricsDetailPage';
import TripsPage from './pages/trips/TripsPage';
import PlanAheadPage from './pages/trips/PlanAheadPage';
import TripDetailsPage from './pages/trips/TripDetailsPage';
import EditTripDraftPage from './pages/trips/EditTripDraftPage';
import ProfilePage from './pages/profile/ProfilePage';
import HealthPreferencesPage from './pages/profile/HealthPreferencesPage';
import SavedLocationsPage from './pages/profile/SavedLocationsPage';
import AddLocationPage from './pages/profile/AddLocationPage';
import ArchiveJourneyPage from './pages/profile/ArchiveJourneyPage';
import NotificationsPage from './pages/NotificationsPage';
import HelpPage from './pages/HelpPage';

const qc = new QueryClient();

function PrivateRoute({ children }: { children: ReactNode }) {
  const { loggedIn, ready } = useAuth();
  if (!ready) return <p className="auth-loading">Initializing…</p>;
  return loggedIn ? <>{children}</> : <Navigate to="/login" replace />;
}

export default function App() {
  return (
    <QueryClientProvider client={qc}>
      <AuthProvider>
        <GeoProvider>
          <BrowserRouter>
            <Routes>
              <Route path="/login" element={<LoginPage />} />
              <Route path="/register" element={<RegisterPage />} />
              <Route path="/forgot-password" element={<ForgotPasswordPage />} />
              <Route element={<PrivateRoute><MainShell /></PrivateRoute>}>
                <Route path="/home" element={<HomePage />} />
                <Route path="/home/forecast" element={<ForecastInsightsPage />} />
                <Route path="/home/metrics" element={<MetricsDetailPage />} />
                <Route path="/trips" element={<TripsPage />} />
                <Route path="/trips/plan" element={<PlanAheadPage />} />
                <Route path="/trips/:id" element={<TripDetailsPage />} />
                <Route path="/trips/drafts/:id/edit" element={<EditTripDraftPage />} />
                <Route path="/profile" element={<ProfilePage />} />
                <Route path="/profile/health" element={<HealthPreferencesPage />} />
                <Route path="/profile/locations" element={<SavedLocationsPage />} />
                <Route path="/profile/locations/add" element={<AddLocationPage />} />
                <Route path="/archive/:id" element={<ArchiveJourneyPage />} />
                <Route path="/notifications" element={<NotificationsPage />} />
                <Route path="/help" element={<HelpPage />} />
                <Route path="/" element={<Navigate to="/home" replace />} />
              </Route>
            </Routes>
          </BrowserRouter>
        </GeoProvider>
      </AuthProvider>
    </QueryClientProvider>
  );
}
