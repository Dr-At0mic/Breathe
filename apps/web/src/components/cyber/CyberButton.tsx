import type { ButtonHTMLAttributes, ReactNode } from 'react';

type CyberButtonVariant = 'primary' | 'secondary' | 'signal' | 'ghost';

interface CyberButtonProps extends ButtonHTMLAttributes<HTMLButtonElement> {
  variant?: CyberButtonVariant;
  /** @deprecated Glitch text is not used on buttons — causes hover artifacts */
  glitch?: boolean;
  skew?: boolean;
  fullWidth?: boolean;
  children: ReactNode;
}

const variantClass: Record<CyberButtonVariant, string> = {
  primary: 'cyber-btn-primary',
  secondary: 'cyber-btn-secondary',
  signal: 'cyber-btn-signal',
  ghost: 'cyber-btn-ghost',
};

export function CyberButton({
  variant = 'primary',
  skew = true,
  fullWidth = true,
  children,
  className,
  type = 'button',
  ...props
}: CyberButtonProps) {
  const button = (
    <button
      type={type}
      className={[
        'cyber-btn',
        'cyber-chamfer-sm',
        variantClass[variant],
        fullWidth ? 'cyber-btn--full' : '',
        className ?? '',
      ].filter(Boolean).join(' ')}
      {...props}
    >
      <span className={skew ? 'cyber-btn-label' : undefined}>{children}</span>
    </button>
  );

  if (!skew) return button;

  return (
    <div className={`cyber-btn-outer cyber-btn-outer--skew${fullWidth ? ' cyber-btn-outer--full' : ''}`}>
      {button}
    </div>
  );
}
