import axios, { type AxiosInstance, type InternalAxiosRequestConfig } from 'axios';
import { isDummyDataEnabled } from '../config/dummyMode';

declare module 'axios' {
  export interface AxiosRequestConfig {
    _retry?: boolean;
    /** When true, 401/403 does not hard-redirect (used during session bootstrap). */
    _skipAuthRedirect?: boolean;
  }
}

const API_BASE = import.meta.env.VITE_API_BASE_URL || 'http://localhost:3000/v1';
const PUBLIC_AUTH_PATHS = ['/login', '/register', '/forgot-password'];

function isOnPublicAuthPage() {
  return PUBLIC_AUTH_PATHS.some((p) => window.location.pathname === p || window.location.pathname.startsWith(`${p}/`));
}

function redirectToLogin() {
  if (isDummyDataEnabled || isOnPublicAuthPage()) return;
  clearSession();
  window.location.assign('/login');
}
const USER_KEY = 'user';
const store = sessionStorage;

/** HttpOnly cookies hold tokens; only user profile cached client-side. */
export function clearSession() {
  store.removeItem(USER_KEY);
}

export function setUserProfile(user: unknown) {
  store.setItem(USER_KEY, JSON.stringify(user));
}

export function getUserProfile<T>(): T | null {
  const raw = store.getItem(USER_KEY);
  return raw ? (JSON.parse(raw) as T) : null;
}

export const api: AxiosInstance = axios.create({
  baseURL: API_BASE,
  timeout: 60000,
  withCredentials: true,
});

api.interceptors.request.use((config: InternalAxiosRequestConfig) => {
  config.headers['X-Auth-Mode'] = 'cookie';
  const geo = JSON.parse(localStorage.getItem('geo') || '{}');
  if (geo.lat != null) config.headers['X-Client-Latitude'] = String(geo.lat);
  if (geo.lon != null) config.headers['X-Client-Longitude'] = String(geo.lon);
  if (geo.label) config.headers['X-Client-Location-Label'] = encodeURIComponent(geo.label);
  if (geo.source) config.headers['X-Client-Location-Source'] = geo.source;
  return config;
});

let refreshing: Promise<boolean> | null = null;

api.interceptors.response.use(
  (r) => r,
  async (err) => {
    if (err.response?.status === 403) {
      if (!err.config?._skipAuthRedirect) redirectToLogin();
      else clearSession();
      return Promise.reject(err);
    }
    const original = err.config;
    if (err.response?.status === 401 && original && !original._retry) {
      if (original._skipAuthRedirect) {
        clearSession();
        return Promise.reject(err);
      }
      original._retry = true;
      if (!refreshing) {
        refreshing = axios
          .post(`${API_BASE}/auth/refresh`, {}, { withCredentials: true, headers: { 'X-Auth-Mode': 'cookie' } })
          .then(() => true)
          .catch(() => {
            redirectToLogin();
            return false;
          })
          .finally(() => { refreshing = null; });
      }
      const ok = await refreshing;
      if (ok) return api(original);
    }
    return Promise.reject(err);
  },
);
