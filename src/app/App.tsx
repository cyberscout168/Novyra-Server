import { useEffect, useState } from 'react';
import { Icon } from '../components/Icon';
import { StatePanel } from '../components/Ui';
import { demoSnapshot } from '../data/demo';
import { InventoryPage, NetworkPage, OverviewPage, PageHeading, ServicesPage, StoragePage } from '../pages';
import type { PageId, ResourceState } from '../types';

const navigation: { id: PageId; label: string; icon: 'grid' | 'cpu' | 'drive' | 'network' | 'server' }[] = [
  { id: 'overview', label: 'Overview', icon: 'grid' },
  { id: 'inventory', label: 'System inventory', icon: 'cpu' },
  { id: 'storage', label: 'Storage', icon: 'drive' },
  { id: 'network', label: 'Network', icon: 'network' },
  { id: 'services', label: 'Services', icon: 'server' },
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

  return <div className="app-shell">
    {mobileOpen && <button className="nav-backdrop" aria-label="Close navigation" onClick={() => setMobileOpen(false)} />}
    <aside className={`sidebar${mobileOpen ? ' sidebar--open' : ''}`}>
      <a className="brand" href="#/overview" onClick={() => setMobileOpen(false)} aria-label="NOVYRA Control Center home"><span className="brand-mark"><span>N</span><i /></span><span className="brand-copy"><strong>NOVYRA</strong><small>SERVER CONTROL</small></span></a>
      <div className="workspace-label">WORKSPACE</div>
      <div className="node-switcher"><span className="node-icon"><Icon name="server" size={16} /></span><span className="node-copy"><strong>novyra-node-01</strong><small>Standalone server</small></span><span className="node-dot" /></div>
      <nav className="main-nav" aria-label="Main navigation">
        <span className="nav-section-label">MANAGEMENT</span>
        {navigation.map(item => <a key={item.id} href={`#/${item.id}`} className={`nav-link${page === item.id ? ' nav-link--active' : ''}`} aria-current={page === item.id ? 'page' : undefined} onClick={(event) => { event.preventDefault(); navigate(item.id); }}><Icon name={item.icon} size={18} /><span>{item.label}</span>{page === item.id && <span className="nav-active-indicator" />}</a>)}
      </nav>
      <div className="sidebar-bottom"><div className="sidebar-version"><span className="version-mark">N</span><div><strong>NOVYRA Server</strong><span>Control Center <i>·</i> v0.1 demo</span></div><span className="version-sample">DEMO</span></div><div className="sidebar-note"><span className="note-light" />Prototype environment</div></div>
    </aside>

    <div className="main-column">
      <header className="topbar"><button className="mobile-menu-button" aria-label={mobileOpen ? 'Close navigation' : 'Open navigation'} aria-expanded={mobileOpen} onClick={() => setMobileOpen(open => !open)}><Icon name={mobileOpen ? 'close' : 'menu'} size={20} /></button><div className="topbar-crumb"><span>Workspace</span><Icon name="chevron" size={14} /><strong>{navigation.find(item => item.id === page)?.label}</strong></div><div className="topbar-right"><span className="connection-indicator"><i />Demo mode</span><span className="topbar-separator" /><span className="topbar-readonly"><Icon name="check" size={13} />Read only</span><span className="topbar-separator" /><span className="user-avatar">N</span></div></header>
      <main className="main-content">
        <PageHeading page={page} />
        {resource.status === 'loading' ? <StatePanel state="loading" resource="sample system data" /> : resource.status === 'error' ? <StatePanel state="error" resource="sample system data" /> : resource.status === 'empty' ? <StatePanel state="empty" resource="system data" /> : <div className="page-content" key={page}>
          {page === 'overview' && <OverviewPage data={resource.data} navigate={navigate} />}
          {page === 'inventory' && <InventoryPage data={resource.data} />}
          {page === 'storage' && <StoragePage devices={resource.data.storage} />}
          {page === 'network' && <NetworkPage interfaces={resource.data.interfaces} />}
          {page === 'services' && <ServicesPage services={resource.data.services} />}
        </div>}
        <footer className="page-footer"><span>© 2026 NOVYRA Technologies</span><span><span className="footer-dot" />No live host connection <i>·</i> All values are sample data</span></footer>
      </main>
    </div>
  </div>;
}
