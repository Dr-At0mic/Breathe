/**
 * Breathe transactional email — uses the same palette as the Flutter app
 * (`mobile_app/lib/core/theme/app_colors.dart`).
 * Table layout + inline styles for common email clients.
 */

export type OtpEmailPurpose = 'register' | 'password_reset';

function escapeHtml(raw: string): string {
  return raw
    .replace(/&/g, '&amp;')
    .replace(/</g, '&lt;')
    .replace(/>/g, '&gt;')
    .replace(/"/g, '&quot;')
    .replace(/'/g, '&#39;');
}

/** Design tokens (aligned with AppColors). */
const C = {
  primary: '#1C6D25',
  primaryDim: '#096119',
  onPrimary: '#EAFFE2',
  primaryContainer: '#9DF197',
  onPrimaryContainer: '#005C15',
  background: '#F8FAFB',
  surface: '#FFFFFF',
  onSurface: '#2C3436',
  onSurfaceVariant: '#596063',
  outlineVariant: '#ACB3B6',
  surfaceContainerHigh: '#E3E9EB',
  secondary: '#00649B',
} as const;

export function buildOtpEmailPlainText(
  otp: string,
  purpose: OtpEmailPurpose,
): string {
  const title =
    purpose === 'register'
      ? 'Verify your Breathe account'
      : 'Reset your Breathe password';
  const line =
    purpose === 'register'
      ? 'Enter this code in the app to finish signing up.'
      : 'Enter this code in the app to choose a new password.';
  return [
    title,
    '',
    line,
    '',
    otp,
    '',
    'This code expires in 10 minutes. If you did not request it, you can ignore this email.',
    '',
    '— Breathe',
  ].join('\n');
}

export function buildOtpEmailHtml(otp: string, purpose: OtpEmailPurpose): string {
  const safeOtp = escapeHtml(otp);
  const headline =
    purpose === 'register'
      ? 'Verify your email'
      : 'Reset your password';
  const sub =
    purpose === 'register'
      ? 'Finish setting up your Breathe account with the code below.'
      : 'Use the code below to confirm it’s you, then choose a new password in the app.';

  return `<!DOCTYPE html>
<html lang="en">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1.0"/>
<meta http-equiv="x-ua-compatible" content="ie=edge"/>
<title>${escapeHtml(headline)}</title>
</head>
<body style="margin:0;padding:0;background-color:${C.background};-webkit-text-size-adjust:100%;">
  <table role="presentation" width="100%" cellspacing="0" cellpadding="0" style="border-collapse:collapse;background-color:${C.background};">
    <tr>
      <td align="center" style="padding:32px 16px;font-family:-apple-system,BlinkMacSystemFont,'Segoe UI',Roboto,'Helvetica Neue',Arial,sans-serif;">
        <table role="presentation" width="100%" cellspacing="0" cellpadding="0" style="border-collapse:collapse;max-width:480px;background-color:${C.surface};border-radius:16px;border:1px solid ${C.surfaceContainerHigh};overflow:hidden;box-shadow:0 4px 24px rgba(44,52,54,0.06);">
          <tr>
            <td style="background:linear-gradient(135deg,${C.primary} 0%,${C.primaryDim} 100%);background-color:${C.primary};padding:22px 24px;">
              <table role="presentation" width="100%" cellspacing="0" cellpadding="0" style="border-collapse:collapse;">
                <tr>
                  <td style="font-size:20px;font-weight:800;letter-spacing:0.5px;color:${C.onPrimary};line-height:1.2;">Breathe</td>
                  <td align="right" style="font-size:11px;font-weight:700;letter-spacing:1.8px;text-transform:uppercase;color:${C.onPrimary};opacity:0.92;">Air &amp; travel</td>
                </tr>
              </table>
            </td>
          </tr>
          <tr>
            <td style="padding:28px 24px 8px 24px;">
              <h1 style="margin:0 0 8px 0;font-size:22px;font-weight:800;line-height:1.25;color:${C.onSurface};">${escapeHtml(headline)}</h1>
              <p style="margin:0;font-size:15px;line-height:1.55;color:${C.onSurfaceVariant};">${escapeHtml(sub)}</p>
            </td>
          </tr>
          <tr>
            <td style="padding:20px 24px 8px 24px;">
              <p style="margin:0 0 10px 0;font-size:11px;font-weight:800;letter-spacing:1.4px;text-transform:uppercase;color:${C.onSurfaceVariant};">Your verification code</p>
              <table role="presentation" width="100%" cellspacing="0" cellpadding="0" style="border-collapse:collapse;background-color:#F2FBF0;border:1px solid ${C.primaryContainer};border-radius:12px;">
                <tr>
                  <td align="center" style="padding:20px 16px;">
                    <span style="font-size:32px;font-weight:800;letter-spacing:8px;color:${C.onPrimaryContainer};font-variant-numeric:tabular-nums;">${safeOtp}</span>
                  </td>
                </tr>
              </table>
            </td>
          </tr>
          <tr>
            <td style="padding:8px 24px 24px 24px;">
              <p style="margin:0;font-size:14px;line-height:1.5;color:${C.onSurfaceVariant};">
                This code expires in <strong style="color:${C.onSurface};font-weight:700;">10 minutes</strong>. If you didn’t request this, you can safely ignore this message.
              </p>
            </td>
          </tr>
          <tr>
            <td style="padding:0 24px 24px 24px;">
              <table role="presentation" width="100%" cellspacing="0" cellpadding="0" style="border-collapse:collapse;border-top:1px solid ${C.outlineVariant};">
                <tr>
                  <td style="padding-top:16px;font-size:12px;line-height:1.5;color:${C.outlineVariant};">
                    Sent by <strong style="color:${C.secondary};font-weight:700;">Breathe</strong> · clearer air, smarter journeys
                  </td>
                </tr>
              </table>
            </td>
          </tr>
        </table>
      </td>
    </tr>
  </table>
</body>
</html>`;
}
