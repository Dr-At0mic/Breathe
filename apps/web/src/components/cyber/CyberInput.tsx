import type { InputHTMLAttributes } from 'react';

interface CyberInputProps extends InputHTMLAttributes<HTMLInputElement> {
  label: string;
}

export function CyberInput({ label, id, className, ...props }: CyberInputProps) {
  const inputId = id ?? props.name ?? label.toLowerCase().replace(/\s+/g, '-');

  return (
    <div className={`cyber-field ${className ?? ''}`}>
      <label className="cyber-label" htmlFor={inputId}>{label}</label>
      <div className="cyber-input-wrap">
        <span className="cyber-input-prefix" aria-hidden="true">›</span>
        <input
          id={inputId}
          className="cyber-input cyber-chamfer-sm"
          {...props}
        />
      </div>
    </div>
  );
}
