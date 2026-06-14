import { api, clearSession, getUserProfile, setUserProfile } from './client';

export interface AdminUser {
  id: string;
  email: string;
  displayName: string;
  avatarUrl?: string;
  badges?: string[];
  role: 'user' | 'admin';
}

export interface AuthResponse {
  expiresIn: number;
  user: AdminUser;
}

export const authApi = {
  async bootstrap(): Promise<boolean> {
    try {
      const { data } = await api.get<AdminUser>('/users/me', { _skipAuthRedirect: true });
      if (data.role !== 'admin') {
        clearSession();
        return false;
      }
      setUserProfile(data);
      return true;
    } catch {
      clearSession();
      return false;
    }
  },
  async login(email: string, password: string) {
    const { data } = await api.post<AuthResponse>('/auth/login', { email, password });
    if (data.user.role !== 'admin') {
      throw new Error('This account does not have admin access.');
    }
    setUserProfile(data.user);
    return data;
  },
  async logout() {
    try { await api.post('/auth/logout'); } catch { /* ignore */ }
    clearSession();
  },
  user(): AdminUser | null {
    return getUserProfile<AdminUser>();
  },
  isLoggedIn() {
    const u = authApi.user();
    return u?.role === 'admin';
  },
};
