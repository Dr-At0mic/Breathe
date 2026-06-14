import { wantsCookieAuth, stripTokensForCookieClient } from './auth-cookies';

describe('auth-cookies', () => {
  it('detects cookie auth mode header', () => {
    expect(
      wantsCookieAuth({ headers: { 'x-auth-mode': 'cookie' } } as never),
    ).toBe(true);
    expect(
      wantsCookieAuth({ headers: { 'x-auth-mode': 'bearer' } } as never),
    ).toBe(false);
    expect(wantsCookieAuth({ headers: {} } as never)).toBe(false);
  });

  it('strips tokens for cookie clients', () => {
    const req = { headers: { 'x-auth-mode': 'cookie' } } as never;
    const result = {
      accessToken: 'at',
      refreshToken: 'rt',
      user: { id: '1' },
    };
    expect(stripTokensForCookieClient(result, req)).toEqual({ user: { id: '1' } });
  });

  it('keeps tokens for bearer clients', () => {
    const req = { headers: {} } as never;
    const result = { accessToken: 'at', refreshToken: 'rt' };
    expect(stripTokensForCookieClient(result, req)).toBe(result);
  });
});
