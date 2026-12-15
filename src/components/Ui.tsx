import type { ReactNode } from 'react';
import { Icon } from './Icon';
import { t } from '../i18n';

export function Panel({ title, subtitle, action, children, className = '' }: { title: string; subtitle?: string; action?: ReactNode; children: ReactNode; className?: string }) {
  return <section className={`panel ${className}`}><div className="panel-heading"><div><h2>{title}</h2>{subtitle && <p>{subtitle}</p>}</div>{action}</div>{children}</section>;
}

export function SampleTag({ compact = false }: { compact?: boolean }) {
  return <span className={`sample-tag${compact ? ' sample-tag--compact' : ''}`}><span className="sample-dot" />{t('status.sample')}</span>;
}

export function ReadOnlyTag() {
  return <span className="read-only-tag"><Icon name="check" size={13} />{t('status.readOnly')}</span>;
}

export function StatePanel({ state, resource }: { state: 'loading' | 'empty' | 'error'; resource: string }) {
  if (state === 'loading') return <div className="state-panel" role="status"><span className="spinner" />{t('state.loading', { resource })}</div>;
  if (state === 'error') return <div className="state-panel state-panel--error" role="alert">{t('state.error', { resource })}</div>;
  return <div className="state-panel">{t('state.empty', { resource })}</div>;
}

export function ProgressBar({ value, tone = 'violet' }: { value: number; tone?: 'violet' | 'green' | 'blue' | 'amber' }) {
  return <div className="progress-track" role="meter" aria-valuemin={0} aria-valuemax={100} aria-valuenow={value} aria-label={t('meter.used', { value })}><span className={`progress-fill progress-fill--${tone}`} style={{ width: `${Math.max(0, Math.min(value, 100))}%` }} /></div>;
}

export function StatusPill({ status }: { status: 'Running' | 'Stopped' | 'Attention' | 'Connected' | 'Disconnected' | 'Unknown' }) {
  const tone = status === 'Running' || status === 'Connected' ? 'good' : status === 'Attention' ? 'warning' : status === 'Unknown' ? 'neutral' : 'muted';
  const labels = { Running: 'status.running', Stopped: 'status.stopped', Attention: 'status.attention', Connected: 'status.connected', Disconnected: 'status.disconnected', Unknown: 'status.unknown' } as const;
  return <span className={`status-pill status-pill--${tone}`}><span />{t(labels[status])}</span>;
}

export function EmptyIcon({ children }: { children: ReactNode }) {
  return <div className="empty-visual">{children}</div>;
}
