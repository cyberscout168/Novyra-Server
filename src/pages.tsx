import type { DemoSnapshot, NetworkInterface, PageId, ServiceStatus, StorageDevice } from './types';
import { CpuChart, Donut } from './components/Charts';
import { EmptyIcon, Panel, ProgressBar, ReadOnlyTag, SampleTag, StatePanel, StatusPill } from './components/Ui';
import { Icon } from './components/Icon';
import { t, type TranslationKey } from './i18n';

const titles: Record<PageId, { title: TranslationKey; description: TranslationKey }> = {
  overview: { title: 'page.overview.title', description: 'page.overview.description' },
  inventory: { title: 'page.inventory.title', description: 'page.inventory.description' },
  storage: { title: 'page.storage.title', description: 'page.storage.description' },
  network: { title: 'page.network.title', description: 'page.network.description' },
  services: { title: 'page.services.title', description: 'page.services.description' },
};

export function PageHeading({ page }: { page: PageId }) {
  const item = titles[page];
  return <div className="page-heading"><div><div className="eyebrow">{t('page.eyebrow')} <span>·</span> {t('page.nodeOverview')}</div><h1>{t(item.title)}</h1><p>{t(item.description)}</p></div><div className="heading-meta"><SampleTag /><ReadOnlyTag /></div></div>;
}

export function OverviewPage({ data, navigate }: { data: DemoSnapshot; navigate: (page: PageId) => void }) {
  const memoryPercent = Math.round((data.memory.usedGiB / data.memory.totalGiB) * 100);
  const storageTotal = data.storage.reduce((sum, disk) => sum + disk.capacityGiB, 0);
  const storageUsed = data.storage.reduce((sum, disk) => sum + disk.usedGiB, 0);
  const storagePercent = Math.round((storageUsed / storageTotal) * 100);
  const metrics = [
    { label: t('overview.cpuUsage'), value: `${data.cpu.utilization}%`, caption: t('overview.logicalProcessors', { count: data.cpu.logicalProcessors }), tone: 'violet', icon: 'cpu' as const, percent: data.cpu.utilization },
    { label: t('overview.memoryUsage'), value: `${memoryPercent}%`, caption: t('overview.memoryOf', { used: data.memory.usedGiB, total: data.memory.totalGiB }), tone: 'blue', icon: 'server' as const, percent: memoryPercent },
    { label: t('overview.storageUsed'), value: `${storagePercent}%`, caption: t('overview.storageOf', { used: formatCapacity(storageUsed), total: formatCapacity(storageTotal) }), tone: 'green', icon: 'drive' as const, percent: storagePercent },
  ];
  return <>
    <div className="metric-grid">
      {metrics.map((metric) => <article className="metric-card" key={metric.label}><div className="metric-top"><span>{metric.label}</span><span className={`metric-icon metric-icon--${metric.tone}`}><Icon name={metric.icon} size={17} /></span></div><div className="metric-value">{metric.value}</div><div className="metric-caption">{metric.caption}</div><ProgressBar value={metric.percent} tone={metric.tone === 'blue' ? 'blue' : metric.tone === 'green' ? 'green' : 'violet'} /></article>)}
      <article className="metric-card uptime-card"><div className="metric-top"><span>{t('overview.uptime')}</span><span className="metric-icon metric-icon--amber"><Icon name="clock" size={17} /></span></div><div className="uptime-value">{data.system.uptime.split(',')[0]}</div><div className="metric-caption">{t('overview.sinceRestart')} <span className="tiny-separator">·</span> {data.system.uptime.split(',')[1]?.trim()}</div><div className="uptime-foot"><span className="uptime-pulse" />{t('overview.systemRunning')} <span className="sample-note">{t('overview.sample')}</span></div></article>
    </div>

    <div className="content-grid content-grid--overview">
      <Panel title={t('overview.cpuPerformance')} subtitle={t('overview.cpuLastHour')} action={<span className="chart-current"><i />{data.cpu.utilization}% {t('overview.now')}</span>} className="cpu-panel">
        <CpuChart />
        <div className="cpu-foot"><div><span>{t('overview.processor')}</span><strong>{data.cpu.model}</strong></div><div><span>{t('overview.loadAverage')}</span><strong className="mono">{data.cpu.loadAverage}</strong></div></div>
      </Panel>
      <Panel title={t('overview.memory')} subtitle={t('overview.currentAllocation')} className="memory-panel">
        <div className="memory-content"><Donut percent={memoryPercent} /><div className="memory-legend"><div><i className="legend-dot legend-dot--violet" /><span>{t('overview.inUse')}</span><strong>{data.memory.usedGiB} GiB</strong></div><div><i className="legend-dot legend-dot--muted" /><span>{t('overview.available')}</span><strong>{data.memory.availableGiB} GiB</strong></div><div className="memory-total">{t('overview.totalMemory')} <strong>{data.memory.totalGiB} GiB</strong></div></div></div>
        <div className="memory-footer"><span>{t('overview.memoryPressure')}</span><strong className="status-text-good">{t('overview.normal')} <span>· {t('overview.sample')}</span></strong></div>
      </Panel>
      <Panel title={t('overview.networkInterfaces')} subtitle={t('overview.interfaceAtGlance')} action={<button className="text-action" onClick={() => navigate('network')}>{t('action.viewAll')} <Icon name="arrow" size={14} /></button>} className="interfaces-panel">
        <div className="interface-list">{data.interfaces.slice(0, 2).map((iface) => <InterfaceRow key={iface.name} item={iface} />)}</div>
      </Panel>
      <Panel title={t('overview.systemInfo')} subtitle={t('overview.hostOs')} action={<button className="icon-action" aria-label={t('nav.inventory')} onClick={() => navigate('inventory')}><Icon name="arrow" size={16} /></button>} className="system-panel">
        <div className="system-info-grid"><InfoItem label={t('label.hostname')} value={data.system.hostname} mono /><InfoItem label={t('label.operatingSystem')} value={`${data.system.distribution} ${data.system.release}`} /><InfoItem label={t('label.kernel')} value={data.system.kernel} mono /><InfoItem label={t('label.architecture')} value={data.system.architecture} mono /></div>
        <div className="system-hardware"><span className="hardware-avatar"><Icon name="cpu" size={17} /></span><div><strong>{data.cpu.model}</strong><span>{t('overview.coresMemory', { count: data.cpu.logicalProcessors, memory: data.memory.totalGiB })}</span></div><span className="sample-mini">{t('brand.demo')}</span></div>
      </Panel>
    </div>
    <div className="overview-bottom"><span><span className="sample-dot" />{t('overview.demoNotice')}</span><button className="text-action" onClick={() => navigate('services')}>{t('overview.browseServices')} <Icon name="arrow" size={14} /></button></div>
  </>;
}

export function InventoryPage({ data }: { data: DemoSnapshot }) {
  return <div className="inventory-layout">
    <Panel title={t('label.operatingSystem')} subtitle={t('inventory.osDetails')} className="inventory-panel">
      <div className="detail-grid"><InfoItem label={t('inventory.distribution')} value={data.system.distribution} /><InfoItem label={t('inventory.release')} value={data.system.release} /><InfoItem label={t('label.hostname')} value={data.system.hostname} mono /><InfoItem label={t('label.kernel')} value={data.system.kernel} mono /><InfoItem label={t('label.architecture')} value={data.system.architecture} mono /><InfoItem label={t('overview.uptime')} value={data.system.uptime} /></div>
    </Panel>
    <Panel title={t('inventory.processor')} subtitle={t('inventory.cpuInfo')} className="inventory-panel">
      <div className="inventory-feature"><span className="feature-icon feature-icon--violet"><Icon name="cpu" size={22} /></span><div><span>{t('inventory.model')}</span><strong>{data.cpu.model}</strong></div></div>
      <div className="detail-grid detail-grid--compact"><InfoItem label={t('inventory.processorCount')} value={`${data.cpu.logicalProcessors}`} /><InfoItem label={t('label.architecture')} value={data.cpu.architecture} mono /><InfoItem label={t('inventory.sampleUtilization')} value={`${data.cpu.utilization}%`} /></div>
    </Panel>
    <Panel title={t('overview.memory')} subtitle={t('inventory.memoryAllocation')} className="inventory-panel">
      <div className="memory-summary"><div><span>{t('inventory.used')}</span><strong>{data.memory.usedGiB} <small>GiB</small></strong></div><div><span>{t('overview.available')}</span><strong>{data.memory.availableGiB} <small>GiB</small></strong></div><div><span>{t('inventory.total')}</span><strong>{data.memory.totalGiB} <small>GiB</small></strong></div></div>
      <ProgressBar value={Math.round(data.memory.usedGiB / data.memory.totalGiB * 100)} />
    </Panel>
    <Panel title={t('inventory.storageDevices')} subtitle={t('inventory.attachedSampleDevices')} className="inventory-panel inventory-wide">
      <div className="simple-device-list">{data.storage.map(disk => <div className="simple-device" key={disk.name}><span className="device-icon"><Icon name="drive" size={17} /></span><div><strong>{disk.name}</strong><span>{disk.model}</span></div><span className="device-type">{disk.type}</span><strong className="device-capacity">{formatCapacity(disk.capacityGiB)}</strong></div>)}</div>
    </Panel>
    <Panel title={t('inventory.graphics')} subtitle={t('inventory.displayAdapter')} className="inventory-panel">
      <div className="graphics-empty"><EmptyIcon><span>GPU</span></EmptyIcon><div><strong>{t('inventory.demoGraphics')}</strong><span>{t('inventory.noGraphics')}</span></div></div>
    </Panel>
  </div>;
}

export function StoragePage({ devices }: { devices: StorageDevice[] }) {
  if (devices.length === 0) return <StatePanel state="empty" resource={t('state.storageDevices')} />;
  const total = devices.reduce((sum, d) => sum + d.capacityGiB, 0);
  const used = devices.reduce((sum, d) => sum + d.usedGiB, 0);
  return <>
    <div className="storage-summary-grid"><article className="summary-card"><span>{t('storage.totalCapacity')}</span><strong>{formatCapacity(total)}</strong><small>{t('storage.acrossVolumes', { count: devices.length })}</small></article><article className="summary-card"><span>{t('inventory.used')}</span><strong>{formatCapacity(used)}</strong><small>{t('storage.percentTotal', { percent: Math.round(used / total * 100) })}</small></article><article className="summary-card"><span>{t('overview.available')}</span><strong>{formatCapacity(total - used)}</strong><small>{t('storage.sampleFree')}</small></article></div>
    <Panel title={t('storage.volumes')} subtitle={t('storage.usageByDevice')} className="volume-panel"><div className="volume-list">{devices.map(disk => <StorageRow key={disk.name} item={disk} />)}</div></Panel>
    <div className="safe-note"><span className="safe-note-icon"><Icon name="check" size={15} /></span><div><strong>{t('storage.readOnlyTitle')}</strong><span>{t('storage.readOnlyDescription')}</span></div></div>
  </>;
}

export function NetworkPage({ interfaces }: { interfaces: NetworkInterface[] }) {
  if (interfaces.length === 0) return <StatePanel state="empty" resource={t('state.interfaces')} />;
  return <>
    <div className="network-summary"><div className="network-summary-icon"><Icon name="network" size={20} /></div><div><strong>{t('network.interfaceCount', { count: interfaces.length })}</strong><span>{t('network.sampleLink')} <i>·</i> {t('status.readOnly')}</span></div><span className="network-sample-badge">{t('status.sampleCompact')}</span></div>
    <div className="network-card-grid">{interfaces.map(iface => <NetworkCard item={iface} key={iface.name} />)}</div>
    <div className="safe-note"><span className="safe-note-icon"><Icon name="check" size={15} /></span><div><strong>{t('network.disabledTitle')}</strong><span>{t('network.disabledDescription')}</span></div></div>
  </>;
}

export function ServicesPage({ services }: { services: ServiceStatus[] }) {
  if (services.length === 0) return <StatePanel state="empty" resource={t('state.services')} />;
  const running = services.filter(s => s.status === 'Running').length;
  return <>
    <div className="services-callout"><span className="callout-icon"><Icon name="server" size={18} /></span><div><strong>{t('services.illustrativeTitle')}</strong><span>{t('services.illustrativeDescription')}</span></div><SampleTag compact /></div>
    <div className="service-summary-row"><div className="service-summary-item"><span>{t('services.shown')}</span><strong>{services.length}</strong></div><div className="service-summary-item"><span>{t('services.sampleRunning')}</span><strong className="status-text-good">{running}</strong></div><div className="service-summary-item"><span>{t('services.attention')}</span><strong className="status-text-warning">{services.filter(s => s.status === 'Attention').length}</strong></div><ReadOnlyTag /></div>
    <Panel title={t('page.services.title')} subtitle={t('services.illustrativeTitle')} className="services-panel">
      <div className="table-scroll"><table className="data-table service-table"><thead><tr><th>{t('services.service')}</th><th>{t('services.category')}</th><th>{t('services.status')}</th><th>{t('services.uptime')}</th></tr></thead><tbody>{services.map(service => <ServiceRow key={service.name} item={service} />)}</tbody></table></div>
    </Panel>
    <div className="safe-note"><span className="safe-note-icon"><Icon name="check" size={15} /></span><div><strong>{t('services.controlsTitle')}</strong><span>{t('services.controlsDescription')}</span></div></div>
  </>;
}

function InterfaceRow({ item }: { item: NetworkInterface }) {
  return <div className="interface-row"><span className="interface-avatar"><Icon name="network" size={16} /></span><div className="interface-main"><strong>{item.name}</strong><span>{item.address}</span></div><div className="interface-right"><StatusPill status={item.state} /><span>{item.speed}</span></div></div>;
}

function NetworkCard({ item }: { item: NetworkInterface }) {
  const typeKey = { Ethernet: 'network.typeEthernet', Bridge: 'network.typeBridge', Loopback: 'network.typeLoopback' } as const;
  return <article className="network-card"><div className="network-card-top"><span className={`network-icon${item.state === 'Disconnected' ? ' network-icon--muted' : ''}`}><Icon name={item.type === 'Loopback' ? 'server' : 'network'} size={19} /></span><StatusPill status={item.state} /></div><div className="network-card-title"><h2>{item.name}</h2><span>{t(typeKey[item.type])}</span></div><div className="network-detail-grid"><InfoItem label={t('network.ipAddress')} value={item.address} mono /><InfoItem label={t('network.linkSpeed')} value={item.speed} /><InfoItem label={t('network.macAddress')} value={item.macAddress} mono /></div><div className="traffic-row"><div><span className="traffic-arrow traffic-arrow--down">↓</span>{t('network.received')} <strong>{item.rx}</strong></div><div><span className="traffic-arrow traffic-arrow--up">↑</span>{t('network.sent')} <strong>{item.tx}</strong></div></div></article>;
}

function StorageRow({ item }: { item: StorageDevice }) {
  const usedPercent = Math.round(item.usedGiB / item.capacityGiB * 100);
  return <article className="volume-row"><div className="volume-main"><span className="volume-icon"><Icon name="drive" size={20} /></span><div className="volume-name"><strong>{item.mountPoint}</strong><span>{item.name} <i>·</i> {item.model}</span></div><span className="filesystem-pill">{item.filesystem}</span></div><div className="volume-usage"><div className="volume-usage-label"><span><strong>{formatCapacity(item.usedGiB)}</strong> {t('storage.usedWord')} <i>·</i> {formatCapacity(item.availableGiB)} {t('overview.available')}</span><strong>{usedPercent}%</strong></div><ProgressBar value={usedPercent} tone={usedPercent > 85 ? 'amber' : 'violet'} /></div><div className="volume-capacity"><strong>{formatCapacity(item.capacityGiB)}</strong><span>{t('storage.capacity')}</span></div></article>;
}

function ServiceRow({ item }: { item: ServiceStatus }) {
  const categoryKey = { Core: 'category.core', Storage: 'category.storage', Network: 'category.network', Applications: 'category.applications' } as const;
  return <tr><td><div className="service-name-cell"><span className={`service-led service-led--${item.status.toLowerCase()}`} /><div><strong>{item.name}</strong><span>{item.description}</span></div></div></td><td><span className="category-pill">{t(categoryKey[item.category])}</span></td><td><StatusPill status={item.status} /></td><td className="uptime-cell">{item.uptime} <span className="sample-mini">{t('brand.demo')}</span></td></tr>;
}

function InfoItem({ label, value, mono = false }: { label: string; value: string; mono?: boolean }) {
  return <div className="info-item"><span>{label}</span><strong className={mono ? 'mono' : ''}>{value}</strong></div>;
}

export function pageMeta(page: PageId) {
  return titles[page];
}

export function formatCapacity(gib: number) {
  if (gib >= 1024) return `${(gib / 1024).toFixed(gib >= 10240 ? 1 : 2)} TiB`;
  return `${Math.round(gib)} GiB`;
}
