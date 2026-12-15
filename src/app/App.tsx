import { useEffect, useMemo, useState, useSyncExternalStore } from 'react';
import { Icon } from '../components/Icon';
import { StatePanel } from '../components/Ui';
import { fetchInventory } from '../api/client';
import { mapInventory } from '../api/mapInventory';
import { DashboardController } from '../data/dashboard-controller';
import { createDemoSnapshot } from '../data/demo';
import { InventoryPage, NetworkPage, OverviewPage, PageHeading, ServicesPage, StoragePage } from '../pages';
import type { DataMode, PageId } from '../types';
import { DEFAULT_LOCALE, t, type TranslationKey } from '../i18n';

const navigation: { id: PageId; labelKey: TranslationKey; icon: 'grid' | 'cpu' | 'drive' | 'network' | 'server' }[] = [
  { id: 'overview', labelKey: 'nav.overview', icon: 'grid' },
  { id: 'inventory', labelKey: 'nav.inventory', icon: 'cpu' },
  { id: 'storage', labelKey: 'nav.storage', icon: 'drive' },
  { id: 'network', labelKey: 'nav.network', icon: 'network' },
  { id: 'services', labelKey: 'nav.services', icon: 'server' },
];

function pageFromHash(): PageId {
  const value = window.location.hash.replace(/^#\/?/, '');
  return navigation.some(item => item.id === value) ? value as PageId : 'overview';
}

function failureMessage(error: 'unavailable' | 'timeout' | 'invalid') {
  return t(error === 'timeout' ? 'live.requestTimeout' : error === 'invalid' ? 'live.invalidResponse' : 'live.requestUnavailable');
}

export default function App() {
  const [page, setPage] = useState<PageId>(pageFromHash);
  const [mobileOpen, setMobileOpen] = useState(false);
  const controller = useMemo(() => new DashboardController(createDemoSnapshot(), async signal => mapInventory(await fetchInventory(signal))), []);
  const state = useSyncExternalStore(controller.subscribe, controller.getSnapshot, controller.getSnapshot);

  useEffect(() => {
    const handleHash = () => { setPage(pageFromHash()); setMobileOpen(false); };
    window.addEventListener('hashchange', handleHash);
    return () => { window.removeEventListener('hashchange', handleHash); controller.dispose(); };
  }, [controller]);

  const navigate = (next: PageId) => {
    if (next === page) { setMobileOpen(false); return; }
    window.location.hash = `/${next}`;
    setMobileOpen(false);
  };
  const changeMode = (mode: DataMode) => { void controller.setMode(mode); };
  const connectionKey = state.mode === 'demo' ? 'connection.demo'
    : state.loading ? 'connection.connecting'
      : state.refreshing ? 'connection.refreshing'
        : state.error === 'timeout' ? 'connection.timeout'
          : state.error || !state.data ? 'connection.unavailable'
            : state.data.collectionStatus === 'unavailable' ? 'connection.unavailableData'
              : state.data.collectionStatus === 'partial' ? 'connection.partial' : 'connection.connected';
  const host = state.data?.system.hostname ?? (state.mode === 'demo' ? 'novyra-node-01' : t('state.unavailable'));
  const lastCollected = state.lastSuccessfulAt
    ? new Intl.DateTimeFormat(DEFAULT_LOCALE === 'km' ? 'km-KH' : 'en', { dateStyle: 'medium', timeStyle: 'short' }).format(new Date(state.lastSuccessfulAt))
    : null;

  return <div className="app-shell" lang={DEFAULT_LOCALE}>
    {mobileOpen && <button className="nav-backdrop" aria-label={t('nav.close')} onClick={() => setMobileOpen(false)} />}
    <aside className={`sidebar${mobileOpen ? ' sidebar--open' : ''}`}>
      <a className="brand" href="#/overview" onClick={() => setMobileOpen(false)} aria-label={t('brand.home')}><span className="brand-mark"><span>N</span><i /></span><span className="brand-copy"><strong>NOVYRA</strong><small>{t('brand.descriptor')}</small></span></a>
      <div className="workspace-label">{t('brand.workspace')}</div>
      <div className="node-switcher"><span className="node-icon"><Icon name="server" size={16} /></span><span className="node-copy"><strong>{host}</strong><small>{t('brand.standalone')}</small></span><span className="node-dot" /></div>
      <nav className="main-nav" aria-label={t('nav.main')}>
        <span className="nav-section-label">{t('brand.management')}</span>
        {navigation.map(item => <a key={item.id} href={`#/${item.id}`} className={`nav-link${page === item.id ? ' nav-link--active' : ''}`} aria-current={page === item.id ? 'page' : undefined} onClick={(event) => { event.preventDefault(); navigate(item.id); }}><Icon name={item.icon} size={18} /><span>{t(item.labelKey)}</span>{page === item.id && <span className="nav-active-indicator" />}</a>)}
      </nav>
      <div className="sidebar-bottom"><div className="sidebar-version"><span className="version-mark">N</span><div><strong>NOVYRA Server</strong><span>{t('brand.version')}</span></div><span className="version-sample">{t(state.mode === 'demo' ? 'mode.demo' : 'mode.live')}</span></div><div className="sidebar-note"><span className="note-light" />{t('brand.prototype')}</div></div>
    </aside>

    <div className="main-column">
      <header className="topbar"><button className="mobile-menu-button" aria-label={mobileOpen ? t('nav.close') : t('nav.open')} aria-expanded={mobileOpen} onClick={() => setMobileOpen(open => !open)}><Icon name={mobileOpen ? 'close' : 'menu'} size={20} /></button><div className="topbar-crumb"><span>{t('brand.workspace')}</span><Icon name="chevron" size={14} /><strong>{t(navigation.find(item => item.id === page)?.labelKey ?? 'nav.overview')}</strong></div><div className="topbar-right">
        <label className="mode-control"><span className="sr-only">{t('mode.label')}</span><select aria-label={t('mode.switcher')} value={state.mode} onChange={event => changeMode(event.target.value as DataMode)}><option value="demo">{t('mode.demo')}</option><option value="live">{t('mode.live')}</option></select></label>
        <span className={`connection-indicator${state.mode === 'live' && state.data && state.data.collectionStatus === 'complete' && !state.error ? ' connection-indicator--live' : ''}`} role="status"><i />{t(connectionKey)}</span>
        {state.mode === 'live' && <button className="refresh-button" aria-label={t('live.refresh')} title={t('live.refresh')} onClick={() => void controller.refresh()} disabled={state.loading || state.refreshing}><Icon name="refresh" size={15} />{state.refreshing ? t('live.refreshing') : t('live.refresh')}</button>}
        <span className="topbar-separator" /><span className="topbar-readonly"><Icon name="check" size={13} />{t('status.readOnly')}</span><span className="topbar-separator" /><span className="user-avatar" aria-label="NOVYRA">N</span></div></header>
      <main className="main-content">
        <PageHeading page={page} mode={state.mode} />
        {state.error && state.data && <div className="live-alert" role="alert">{t('live.staleData')} <span>{failureMessage(state.error)}</span></div>}
        {state.mode === 'live' && state.loading ? <StatePanel state="loading" resource={t('state.systemData')} />
          : state.mode === 'live' && !state.data ? <div className="live-error-panel" role="alert"><p>{failureMessage(state.error ?? 'unavailable')}</p><button className="text-action" onClick={() => void controller.refresh()}>{t('live.retry')} <Icon name="arrow" size={14} /></button></div>
            : state.mode === 'live' && state.data?.collectionStatus === 'unavailable' ? <div className="live-alert" role="status">{t('live.collectionUnavailable')}</div>
              : <div className="page-content" key={`${page}-${state.mode}`}>
                {state.mode === 'live' && state.data?.collectionStatus === 'partial' && <div className="live-alert" role="status">{t('live.collectionPartial')}</div>}
                {page === 'overview' && state.data && <OverviewPage data={state.data} navigate={navigate} />}
                {page === 'inventory' && state.data && <InventoryPage data={state.data} />}
                {page === 'storage' && state.data && <StoragePage devices={state.data.storage} />}
                {page === 'network' && state.data && <NetworkPage interfaces={state.data.interfaces} />}
                {page === 'services' && state.data && <ServicesPage services={state.data.services} />}
              </div>}
        {state.mode === 'live' && <div className="collection-stamp">{t('live.lastSuccessful')}: {lastCollected ?? t('live.noSuccessfulCollection')}</div>}
        <footer className="page-footer"><span>{t('footer.copyright')}</span><span><span className="footer-dot" />{state.mode === 'demo' ? t('footer.allSample') : t('overview.liveNotice')}</span></footer>
      </main>
    </div>
  </div>;
}
