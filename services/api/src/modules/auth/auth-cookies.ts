import { Request, Response } from 'express';

export const ACCESS_COOKIE = 'breathe_at';
export const REFRESH_COOKIE = 'breathe_rt';
const API_PREFIX = `/${(process.env.API_PREFIX || 'v1').replace(/^\/+|\/+$/g, '')}`;

export function wantsCookieAuth(req: Request): boolean {
  const h = req.headers['x-auth-mode'];
  return typeof h === 'string' && h.toLowerCase() === 'cookie';
}

function cookieBase() {
  const isProd = process.env.NODE_ENV === 'production';
  return {
    httpOnly: true,
    secure: isProd,
    sameSite: 'lax' as const,
  };
}

export function setAuthCookies(
  res: Response,
  accessToken: string,
  refreshToken: string,
  expiresInSec: number,
) {
  const accessTtl = Math.max(expiresInSec, 60);
  const refreshTtl = parseInt(process.env.JWT_REFRESH_EXPIRES_IN || '604800', 10);

  res.cookie(ACCESS_COOKIE, accessToken, {
    ...cookieBase(),
    path: '/',
    maxAge: accessTtl * 1000,
  });
  res.cookie(REFRESH_COOKIE, refreshToken, {
    ...cookieBase(),
    path: `${API_PREFIX}/auth`,
    maxAge: refreshTtl * 1000,
  });
}

export function clearAuthCookies(res: Response) {
  const base = cookieBase();
  res.clearCookie(ACCESS_COOKIE, { ...base, path: '/' });
  res.clearCookie(REFRESH_COOKIE, { ...base, path: `${API_PREFIX}/auth` });
}

export function readRefreshToken(req: Request, bodyToken?: string): string | undefined {
  return bodyToken || (req.cookies?.[REFRESH_COOKIE] as string | undefined);
}

export function stripTokensForCookieClient<T extends { accessToken?: string; refreshToken?: string }>(
  result: T,
  req: Request,
): Omit<T, 'accessToken' | 'refreshToken'> | T {
  if (!wantsCookieAuth(req)) return result;
  const { accessToken: _a, refreshToken: _r, ...safe } = result;
  return safe;
}
