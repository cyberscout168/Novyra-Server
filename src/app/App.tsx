import { useEffect, useState } from 'react';
import { Icon } from '../components/Icon';
import { StatePanel } from '../components/Ui';
import { createDemoSnapshot } from '../data/demo';
import { InventoryPage, NetworkPage, OverviewPage, PageHeading, ServicesPage, StoragePage } from '../pages';
import type { PageId, ResourceState } from '../types';
import { DEFAULT_LOCALE, t, type TranslationKey } from '../i18n';

const demoSnapshot = createDemoSnapshot();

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

export default function App() {
  const [page, setPage] = useState<PageId>(pageFromHash);
  const [mobileOpen, setMobileOpen] = useState(false);
  const [resource, setResource] = useState<ResourceState<typeof demoSnapshot>>({ status: 'loading' });

  useEffect(() => {
    const handleHash = () => { setPage(pageFromHash()); setMobileOpen(false); };
    window.addEventListener('hashchange', handleHash);
    const timer = window.setTimeout(() => setResource({ status: 'ready', data: demoSnapshot }), 420);
    return () => { window.removeEventListener('hashchange', handleHash); window.clearTimeout(timer); };
  }, []);

  const navigate = (next: PageId) => {
    if (next === page) { setMobileOpen(false); return; }
    window.location.hash = `/${next}`;
    setMobileOpen(false);
  };

  return <div className="app-shell" lang={DEFAULT_LOCALE}>
    {mobileOpen && <button className="nav-backdrop" aria-label={t('nav.close')} onClick={() => setMobileOpen(false)} />}
    <aside className={`sidebar${mobileOpen ? ' sidebar--open' : ''}`}>
      <a className="brand" href="#/overview" onClick={() => setMobileOpen(false)} aria-label={t('brand.home')}><span className="brand-mark"><span>N</span><i /></span><span className="brand-copy"><strong>NOVYRA</strong><small>{t('brand.descriptor')}</small></span></a>
      <div className="workspace-label">{t('brand.workspace')}</div>
      <div className="node-switcher"><span className="node-icon"><Icon name="server" size={16} /></span><span className="node-copy"><strong>novyra-node-01</strong><small>{t('brand.standalone')}</small></span><span className="node-dot" /></div>
      <nav className="main-nav" aria-label={t('nav.main')}>
        <span className="nav-section-label">{t('brand.management')}</span>
        {navigation.map(item => <a key={item.id} href={`#/${item.id}`} className={`nav-link${page === item.id ? ' nav-link--active' : ''}`} aria-current={page === item.id ? 'page' : undefined} onClick={(event) => { event.preventDefault(); navigate(item.id); }}><Icon name={item.icon} size={18} /><span>{t(item.labelKey)}</span>{page === item.id && <span className="nav-active-indicator" />}</a>)}
      </nav>
      <div className="sidebar-bottom"><div className="sidebar-version"><span className="version-mark">N</span><div><strong>NOVYRA Server</strong><span>{t('brand.version')}</span></div><span className="version-sample">{t('brand.demo')}</span></div><div className="sidebar-note"><span className="note-light" />{t('brand.prototype')}</div></div>
    </aside>

    <div className="main-column">
      <header className="topbar"><button className="mobile-menu-button" aria-label={mobileOpen ? t('nav.close') : t('nav.open')} aria-expanded={mobileOpen} onClick={() => setMobileOpen(open => !open)}><Icon name={mobileOpen ? 'close' : 'menu'} size={20} /></button><div className="topbar-crumb"><span>{t('brand.workspace')}</span><Icon name="chevron" size={14} /><strong>{t(navigation.find(item => item.id === page)?.labelKey ?? 'nav.overview')}</strong></div><div className="topbar-right"><span className="connection-indicator"><i />{t('status.demoMode')}</span><span className="topbar-separator" /><span className="topbar-readonly"><Icon name="check" size={13} />{t('status.readOnly')}</span><span className="topbar-separator" /><span className="user-avatar" aria-label="NOVYRA">N</span></div></header>
      <main className="main-content">
        <PageHeading page={page} />
        {resource.status === 'loading' ? <StatePanel state="loading" resource={t('state.sampleSystem')} /> : resource.status === 'error' ? <StatePanel state="error" resource={t('state.sampleSystem')} /> : resource.status === 'empty' ? <StatePanel state="empty" resource={t('state.systemData')} /> : <div className="page-content" key={page}>
          {page === 'overview' && <OverviewPage data={resource.data} navigate={navigate} />}
          {page === 'inventory' && <InventoryPage data={resource.data} />}
          {page === 'storage' && <StoragePage devices={resource.data.storage} />}
          {page === 'network' && <NetworkPage interfaces={resource.data.interfaces} />}
          {page === 'services' && <ServicesPage services={resource.data.services} />}
        </div>}
        <footer className="page-footer"><span>{t('footer.copyright')}</span><span><span className="footer-dot" />{t('footer.noLive')} <i>·</i> {t('footer.allSample')}</span></footer>
      </main>
    </div>
  </div>;
}
