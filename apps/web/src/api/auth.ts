import { api, clearSession, getUserProfile, setUserProfile } from './client';
import { userApi } from './user';
import type { AuthResponse, UserBrief } from '../types';

export const authApi = {
  async bootstrap(): Promise<boolean> {
    if (getUserProfile<UserBrief>()) return true;
    try {
      const u = await userApi.me();
      setUserProfile(u);
      return true;
    } catch {
      return false;
    }
  },
  async login(email: string, password: string) {
    const { data } = await api.post<AuthResponse>('/auth/login', { email, password });
    setUserProfile(data.user);
    return data;
  },
  async requestOtp(email: string, password: string, displayName: string) {
    const { data } = await api.post('/auth/register/request-otp', { email, password, displayName });
    return data;
  },
  async verifyOtp(email: string, otp: string) {
    const { data } = await api.post<AuthResponse>('/auth/register/verify', { email, otp });
    setUserProfile(data.user);
    return data;
  },
  async requestPasswordReset(email: string) {
    const { data } = await api.post('/auth/password-reset/request-otp', { email });
    return data;
  },
  async verifyPasswordReset(email: string, otp: string, newPassword: string) {
    const { data } = await api.post('/auth/password-reset/verify', { email, otp, newPassword });
    return data;
  },
  async logout() {
    try { await api.post('/auth/logout'); } catch { /* ignore */ }
    clearSession();
  },
  user(): UserBrief | null {
    return getUserProfile<UserBrief>();
  },
  isLoggedIn() {
    return !!getUserProfile<UserBrief>();
  },
};
