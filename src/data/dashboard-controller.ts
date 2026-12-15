import type { DashboardSnapshot, DashboardState, DemoSnapshot, LiveFailure, LiveSnapshot } from '../types.ts';

export type LoadLive = (signal: AbortSignal) => Promise<LiveSnapshot>;

export class DashboardController {
  private state: DashboardState;
  private listeners = new Set<() => void>();
  private request: AbortController | null = null;
  private generation = 0;
  private readonly demo: DemoSnapshot;
  private readonly loadLive: LoadLive;

  constructor(demo: DemoSnapshot, loadLive: LoadLive) {
    this.demo = demo;
    this.loadLive = loadLive;
    this.state = { mode: 'demo', data: demo, loading: false, refreshing: false, error: null, lastSuccessfulAt: null };
  }

  getSnapshot = (): DashboardState => this.state;
  subscribe = (listener: () => void) => { this.listeners.add(listener); return () => this.listeners.delete(listener); };

  private publish(next: DashboardState) {
    this.state = next;
    this.listeners.forEach(listener => listener());
  }

  async setMode(mode: 'demo' | 'live') {
    if (mode === this.state.mode) return;
    this.request?.abort();
    this.generation += 1;
    if (mode === 'demo') {
      this.publish({ mode, data: this.demo, loading: false, refreshing: false, error: null, lastSuccessfulAt: null });
      return;
    }
    this.publish({ mode, data: null, loading: true, refreshing: false, error: null, lastSuccessfulAt: null });
    await this.refresh();
  }

  async refresh() {
    if (this.state.mode !== 'live') return;
    this.request?.abort();
    const request = new AbortController();
    this.request = request;
    const generation = ++this.generation;
    const previousData = this.state.data?.source === 'live' ? this.state.data : null;
    this.publish({ ...this.state, loading: previousData === null, refreshing: previousData !== null, error: null });
    try {
      const data = await this.loadLive(request.signal);
      if (generation !== this.generation || request.signal.aborted) return;
      const success = data.collectionStatus === 'unavailable' ? this.state.lastSuccessfulAt : data.collectedAt;
      this.publish({ mode: 'live', data, loading: false, refreshing: false, error: null, lastSuccessfulAt: success });
    } catch (error) {
      if (generation !== this.generation || request.signal.aborted) return;
      const kind = (error as { kind?: LiveFailure }).kind;
      const failure: LiveFailure = kind === 'timeout' || kind === 'invalid' ? kind : 'unavailable';
      this.publish({ ...this.state, loading: false, refreshing: false, error: failure });
    }
  }

  dispose() {
    this.request?.abort();
    this.generation += 1;
    this.listeners.clear();
  }
}

export function isSnapshot(value: DashboardSnapshot | null): value is DashboardSnapshot {
  return value !== null;
}
