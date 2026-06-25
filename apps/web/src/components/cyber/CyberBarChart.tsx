export type BarChartItem = {
  label: string;
  value: number;
  display?: string;
};

type CyberBarChartProps = {
  items: BarChartItem[];
  maxValue?: number;
  orientation?: 'vertical' | 'horizontal';
  valueSuffix?: string;
  className?: string;
};

function normalize(items: BarChartItem[], maxValue?: number) {
  const max = maxValue ?? Math.max(...items.map((i) => i.value), 1);
  return items.map((item) => ({
    ...item,
    pct: Math.max(0.12, Math.min(1, item.value / max)),
  }));
}

export function CyberBarChart({
  items,
  maxValue,
  orientation = 'vertical',
  valueSuffix = '',
  className = '',
}: CyberBarChartProps) {
  if (!items.length) {
    return <p className="app-muted">No chart data available.</p>;
  }

  const bars = normalize(items, maxValue);

  if (orientation === 'horizontal') {
    return (
      <div className={`cyber-barchart cyber-barchart--horizontal ${className}`.trim()} role="img" aria-label="Bar chart">
        {bars.map((bar) => (
          <div key={bar.label} className="cyber-barchart__row">
            <span className="cyber-barchart__row-label">{bar.label}</span>
            <div className="cyber-barchart__track">
              <div
                className="cyber-barchart__fill cyber-barchart__fill--h"
                style={{ width: `${bar.pct * 100}%` }}
              />
            </div>
            <span className="cyber-barchart__row-value">
              {bar.display ?? `${bar.value}${valueSuffix}`}
            </span>
          </div>
        ))}
      </div>
    );
  }

  return (
    <div className={`cyber-barchart cyber-barchart--vertical ${className}`.trim()} role="img" aria-label="Bar chart">
      {bars.map((bar) => (
        <div key={bar.label} className="cyber-barchart__col">
          <span className="cyber-barchart__col-value">
            {bar.display ?? `${bar.value}${valueSuffix}`}
          </span>
          <div className="cyber-barchart__track cyber-barchart__track--v">
            <div
              className="cyber-barchart__fill cyber-barchart__fill--v"
              style={{ height: `${bar.pct * 100}%` }}
            />
          </div>
          <span className="cyber-barchart__col-label">{bar.label}</span>
        </div>
      ))}
    </div>
  );
}
