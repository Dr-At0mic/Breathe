import type { ReactNode } from 'react';
import { CyberAtmosphere } from './CyberAtmosphere';

interface AuthLayoutProps {
  title: string;
  titleDataText?: string;
  subtitle: string;
  terminalTitle: string;
  terminalLines: string[];
  terminalStatus?: string;
  children: ReactNode;
  footer?: ReactNode;
  badges?: ReactNode;
}

export function AuthLayout({
  title,
  titleDataText,
  subtitle,
  terminalTitle,
  terminalLines,
  terminalStatus = 'SECURE CHANNEL // ENCRYPTED',
  children,
  footer,
  badges,
}: AuthLayoutProps) {
  const glitchText = titleDataText ?? title;

  return (
    <div className="auth-layout">
      <CyberAtmosphere />

      <div className="auth-layout__content">
        <header className="auth-layout__hero">
          <h1
            className="cyber-hero-title cyber-glitch"
            data-text={glitchText}
          >
            {title}
          </h1>
          <p className="auth-layout__subtitle">
            <span className="cyber-typewriter">{subtitle}</span>
          </p>
        </header>

        {badges}

        <div className="auth-layout__terminal">
          <div className="cyber-terminal cyber-chamfer">
            <div className="cyber-terminal-bar">
              <span className="cyber-terminal-dot cyber-terminal-dot--close" />
              <span className="cyber-terminal-dot cyber-terminal-dot--min" />
              <span className="cyber-terminal-dot cyber-terminal-dot--max" />
              <span className="cyber-terminal-title">{terminalTitle}</span>
            </div>
            <div className="cyber-terminal-body">
              {terminalLines.map((line) => (
                <div key={line} className="cyber-terminal-line">
                  <span className="cyber-terminal-prefix" aria-hidden="true">›</span>
                  <span>{line}</span>
                </div>
              ))}
              <span className="cyber-terminal-cursor" aria-hidden="true" />
            </div>
            <div className="cyber-terminal-status">{terminalStatus}</div>
          </div>
        </div>

        {children}

        {footer && <div className="auth-layout__links">{footer}</div>}
      </div>
    </div>
  );
}
