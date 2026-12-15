import type { ReactNode } from 'react';
import { Icon } from './Icon';

export function Panel({ title, subtitle, action, children, className = '' }: { title: string; subtitle?: string; action?: ReactNode; children: ReactNode; className?: string }) {
  return <section className={`panel ${className}`}><div className="panel-heading"><div><h2>{title}</h2>{subtitle && <p>{subtitle}</p>}</div>{action}</div>{children}</section>;
}

export function SampleTag({ compact = false }: { compact?: boolean }) {
  return <span className={`sample-tag${compact ? ' sample-tag--compact' : ''}`}><span className="sample-dot" />Sample data</span>;
}

export function ReadOnlyTag() {
  return <span className="read-only-tag"><Icon name="check" size={13} />Read only</span>;
}

export function StatePanel({ state, resource }: { state: 'loading' | 'empty' | 'error'; resource: string }) {
  if (state === 'loading') return <div className="state-panel" role="status"><span className="spinner" />Loading {resource}…</div>;
  if (state === 'error') return <div className="state-panel state-panel--error" role="alert">Unable to load {resource}. This prototype uses sample data only.</div>;
  return <div className="state-panel">No {resource} to display yet.</div>;
}

export function ProgressBar({ value, tone = 'violet' }: { value: number; tone?: 'violet' | 'green' | 'blue' | 'amber' }) {
  return <div className="progress-track" role="meter" aria-valuemin={0} aria-valuemax={100} aria-valuenow={value} aria-label={`${value}% used`}><span className={`progress-fill progress-fill--${tone}`} style={{ width: `${Math.max(0, Math.min(value, 100))}%` }} /></div>;
}

export function StatusPill({ status }: { status: 'Running' | 'Stopped' | 'Attention' | 'Connected' | 'Disconnected' | 'Unknown' }) {
  const tone = status === 'Running' || status === 'Connected' ? 'good' : status === 'Attention' ? 'warning' : status === 'Unknown' ? 'neutral' : 'muted';
  return <span className={`status-pill status-pill--${tone}`}><span />{status}</span>;
}

export function EmptyIcon({ children }: { children: ReactNode }) {
  return <div className="empty-visual">{children}</div>;
}
