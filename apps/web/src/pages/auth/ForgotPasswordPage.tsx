import { useState } from 'react';
import { Link, useNavigate } from 'react-router-dom';
import { authApi } from '../../api/auth';

export default function ForgotPasswordPage() {
  const nav = useNavigate();
  const [step, setStep] = useState<'email' | 'reset' | 'done'>('email');
  const [email, setEmail] = useState('');
  const [otp, setOtp] = useState('');
  const [newPassword, setNewPassword] = useState('');
  const [confirmPassword, setConfirmPassword] = useState('');
  const [err, setErr] = useState('');
  const [loading, setLoading] = useState(false);

  const requestOtp = async (e: React.FormEvent) => {
    e.preventDefault();
    setLoading(true);
    setErr('');
    try {
      await authApi.requestPasswordReset(email);
      setStep('reset');
    } catch {
      setErr('Could not send reset code. Check the email and try again.');
    } finally {
      setLoading(false);
    }
  };

  const resetPassword = async (e: React.FormEvent) => {
    e.preventDefault();
    if (newPassword !== confirmPassword) {
      setErr('Passwords do not match.');
      return;
    }
    if (newPassword.length < 8) {
      setErr('Password must be at least 8 characters.');
      return;
    }
    setLoading(true);
    setErr('');
    try {
      await authApi.verifyPasswordReset(email, otp, newPassword);
      setStep('done');
    } catch {
      setErr('Invalid or expired code. Request a new one and try again.');
    } finally {
      setLoading(false);
    }
  };

  return (
    <div className="auth-page">
      <h1>Reset password</h1>
      {step === 'email' && (
        <>
          <p className="sub muted">Enter your account email and we&apos;ll send a reset code.</p>
          <form onSubmit={requestOtp}>
            <input
              type="email"
              placeholder="Email"
              value={email}
              onChange={(e) => setEmail(e.target.value)}
              required
            />
            {err && <p className="err">{err}</p>}
            <button type="submit" disabled={loading}>
              {loading ? 'Sending…' : 'Send reset code'}
            </button>
          </form>
        </>
      )}
      {step === 'reset' && (
        <>
          <p className="sub muted">Enter the code sent to {email} and choose a new password.</p>
          <form onSubmit={resetPassword}>
            <input
              placeholder="Reset code"
              value={otp}
              onChange={(e) => setOtp(e.target.value)}
              required
            />
            <input
              type="password"
              placeholder="New password"
              value={newPassword}
              onChange={(e) => setNewPassword(e.target.value)}
              required
              minLength={8}
            />
            <input
              type="password"
              placeholder="Confirm new password"
              value={confirmPassword}
              onChange={(e) => setConfirmPassword(e.target.value)}
              required
              minLength={8}
            />
            {err && <p className="err">{err}</p>}
            <button type="submit" disabled={loading}>
              {loading ? 'Updating…' : 'Update password'}
            </button>
          </form>
          <p>
            <button type="button" className="link-btn" onClick={() => { setStep('email'); setErr(''); }}>
              Use a different email
            </button>
          </p>
        </>
      )}
      {step === 'done' && (
        <>
          <p className="sub">Your password has been updated.</p>
          <button type="button" className="primary-btn" onClick={() => nav('/login')}>
            Sign in
          </button>
        </>
      )}
      {step !== 'done' && (
        <p><Link to="/login">Back to login</Link></p>
      )}
    </div>
  );
}
