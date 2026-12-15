import type { CSSProperties } from 'react';

export function CpuChart() {
  const points = '0,78 18,71 36,76 54,55 72,63 90,49 108,58 126,41 144,50 162,30 180,38 198,26 216,40 234,22 252,35 270,17 288,25 306,13 324,21 342,8 360,18';
  return <div className="chart-wrap"><div className="chart-labels"><span>100%</span><span>50%</span><span>0%</span></div><svg className="cpu-chart" viewBox="0 0 360 100" preserveAspectRatio="none" role="img" aria-label="Sample CPU utilization over the last hour, trending around 28 percent"><defs><linearGradient id="cpu-fill" x1="0" x2="0" y1="0" y2="1"><stop offset="0%" stopColor="#a78bfa" stopOpacity=".3" /><stop offset="100%" stopColor="#a78bfa" stopOpacity="0" /></linearGradient></defs><path className="chart-grid" d="M0 10H360M0 50H360M0 90H360" /><polygon points={`0,100 ${points} 360,100`} fill="url(#cpu-fill)" /><polyline points={points} fill="none" stroke="#a78bfa" strokeWidth="2.5" vectorEffect="non-scaling-stroke" /></svg><div className="chart-time"><span>60 min ago</span><span>30 min ago</span><span>Now</span></div></div>;
}

export function Donut({ percent, color = '#a78bfa' }: { percent: number; color?: string }) {
  return <div className="donut" style={{ '--percent': `${percent}%`, '--donut-color': color } as CSSProperties}><div className="donut-inner"><strong>{percent}<small>%</small></strong><span>used</span></div></div>;
}
