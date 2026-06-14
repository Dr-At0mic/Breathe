import { useState } from 'react';
import { Link, useNavigate } from 'react-router-dom';
import { authApi } from '../../api/auth';

export default function RegisterPage() {
  const nav = useNavigate();
  const [step, setStep] = useState<'form' | 'otp'>('form');
  const [email, setEmail] = useState('');
  const [password, setPassword] = useState('');
  const [displayName, setDisplayName] = useState('');
  const [otp, setOtp] = useState('');
  const [err, setErr] = useState('');

  const requestOtp = async (e: React.FormEvent) => {
    e.preventDefault();
    try {
      await authApi.requestOtp(email, password, displayName);
      setStep('otp');
    } catch { setErr('Could not send OTP'); }
  };

  const verify = async (e: React.FormEvent) => {
    e.preventDefault();
    try {
      await authApi.verifyOtp(email, otp);
      nav('/home');
    } catch { setErr('Invalid OTP'); }
  };

  return (
    <div className="auth-page">
      <h1>Register</h1>
      {step === 'form' ? (
        <form onSubmit={requestOtp}>
          <input placeholder="Display name" value={displayName} onChange={(e) => setDisplayName(e.target.value)} required />
          <input type="email" placeholder="Email" value={email} onChange={(e) => setEmail(e.target.value)} required />
          <input type="password" placeholder="Password" value={password} onChange={(e) => setPassword(e.target.value)} required />
          <button type="submit">Send OTP</button>
        </form>
      ) : (
        <form onSubmit={verify}>
          <input placeholder="OTP code" value={otp} onChange={(e) => setOtp(e.target.value)} required />
          <button type="submit">Verify & sign in</button>
        </form>
      )}
      {err && <p className="err">{err}</p>}
      <p><Link to="/login">Back to login</Link></p>
    </div>
  );
}
