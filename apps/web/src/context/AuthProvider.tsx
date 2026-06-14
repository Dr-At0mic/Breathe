import { createContext, useContext, useEffect, useState, type ReactNode } from 'react';
import { authApi } from '../api/auth';
import { userApi } from '../api/user';
import type { UserBrief } from '../types';

interface AuthCtx {
  user: UserBrief | null;
  loggedIn: boolean;
  ready: boolean;
  login: (email: string, password: string) => Promise<void>;
  logout: () => Promise<void>;
  refreshUser: () => void;
}

const Ctx = createContext<AuthCtx | null>(null);

export function AuthProvider({ children }: { children: ReactNode }) {
  const [user, setUser] = useState<UserBrief | null>(authApi.user());
  const [loggedIn, setLoggedIn] = useState(!!authApi.user());
  const [ready, setReady] = useState(false);

  const refreshUser = async () => {
    try {
      const u = await userApi.me();
      setUser(u);
      setLoggedIn(true);
    } catch {
      setUser(authApi.user());
    }
  };

  const login = async (email: string, password: string) => {
    const d = await authApi.login(email, password);
    setUser(d.user);
    setLoggedIn(true);
  };

  const logout = async () => {
    await authApi.logout();
    setUser(null);
    setLoggedIn(false);
  };

  useEffect(() => {
    authApi.bootstrap().then((ok) => {
      setLoggedIn(ok);
      setUser(authApi.user());
      setReady(true);
    });
  }, []);

  return (
    <Ctx.Provider value={{ user, loggedIn, ready, login, logout, refreshUser }}>
      {children}
    </Ctx.Provider>
  );
}

export function useAuth() {
  const c = useContext(Ctx);
  if (!c) throw new Error('useAuth outside provider');
  return c;
}
