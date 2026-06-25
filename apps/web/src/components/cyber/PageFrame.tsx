import type { ReactNode } from 'react';

type PageFrameProps = {
  title: string;
  titleDataText?: string;
  subtitle?: string;
  children: ReactNode;
  className?: string;
};

export function PageFrame({
  title,
  titleDataText,
  subtitle,
  children,
  className = '',
}: PageFrameProps) {
  return (
    <div className={`app-page ${className}`.trim()}>
      <header className="app-page__header">
        <h1
          className="cyber-hero-title cyber-glitch app-page__title"
          data-text={titleDataText ?? title.toUpperCase()}
        >
          {title}
        </h1>
        {subtitle && (
          <p className="app-page__subtitle">
            <span className="cyber-typewriter">{subtitle}</span>
          </p>
        )}
      </header>
      {children}
    </div>
  );
}
