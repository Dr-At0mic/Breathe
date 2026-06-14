import { createContext, useContext, useEffect, useState, type ReactNode } from 'react';
import { authApi, type AdminUser } from '../api/auth';

interface AuthCtx {
  user: AdminUser | null;
  loggedIn: boolean;
  ready: boolean;
  login: (email: string, password: string) => Promise<void>;
  logout: () => Promise<void>;
}

const Ctx = createContext<AuthCtx | null>(null);

export function AuthProvider({ children }: { children: ReactNode }) {
  const [user, setUser] = useState<AdminUser | null>(authApi.user());
  const [loggedIn, setLoggedIn] = useState(authApi.isLoggedIn());
  const [ready, setReady] = useState(false);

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
    <Ctx.Provider value={{ user, loggedIn, ready, login, logout }}>
      {children}
    </Ctx.Provider>
  );
}

export function useAuth() {
  const c = useContext(Ctx);
  if (!c) throw new Error('useAuth outside provider');
  return c;
}
