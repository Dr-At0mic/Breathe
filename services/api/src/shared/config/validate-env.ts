/** Fail fast when production is misconfigured. */
const INSECURE_JWT_VALUES = new Set([
  'default-secret',
  'default-secret-change-me',
  'change-me-in-production',
  'local-dev-only-change-before-prod',
  'your-super-secret-jwt-key-change-in-production',
]);

export function validateEnvironment(): void {
  const isProd = process.env.NODE_ENV === 'production';

  const jwt = process.env.JWT_SECRET || '';
  const refresh = process.env.JWT_REFRESH_SECRET || '';

  if (isProd) {
    if (!jwt || INSECURE_JWT_VALUES.has(jwt)) {
      throw new Error(
        'JWT_SECRET must be set to a strong random value in production',
      );
    }
    if (!refresh || INSECURE_JWT_VALUES.has(refresh)) {
      throw new Error(
        'JWT_REFRESH_SECRET must be set to a strong random value in production',
      );
    }
    if (jwt === refresh) {
      throw new Error('JWT_REFRESH_SECRET must differ from JWT_SECRET');
    }
    const cors = (process.env.CORS_ORIGINS || '').trim();
    if (!cors) {
      throw new Error(
        'CORS_ORIGINS must be set to an explicit allowlist in production',
      );
    }
  }

  if (process.env.ML_SERVICE_URL && isProd && !process.env.ML_SERVICE_API_KEY?.trim()) {
    throw new Error(
      'ML_SERVICE_API_KEY is required in production when ML_SERVICE_URL is set',
    );
  }
}
