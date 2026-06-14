import axios, { type AxiosInstance, type InternalAxiosRequestConfig } from 'axios';

declare module 'axios' {
  export interface AxiosRequestConfig {
    _retry?: boolean;
    _skipAuthRedirect?: boolean;
  }
}

const API_BASE = import.meta.env.VITE_API_BASE_URL || 'http://localhost:3000/v1';
const PUBLIC_AUTH_PATHS = ['/login', '/register', '/forgot-password'];

function isOnPublicAuthPage() {
  return PUBLIC_AUTH_PATHS.some((p) => window.location.pathname === p || window.location.pathname.startsWith(`${p}/`));
}

function redirectToLogin() {
  if (isOnPublicAuthPage()) return;
  clearSession();
  window.location.assign('/login');
}
const USER_KEY = 'user';
const store = sessionStorage;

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
  timeout: 120_000,
  withCredentials: true,
});

api.interceptors.request.use((config: InternalAxiosRequestConfig) => {
  config.headers['X-Auth-Mode'] = 'cookie';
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
