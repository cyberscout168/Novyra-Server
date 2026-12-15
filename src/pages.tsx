import type { DashboardSnapshot, NetworkInterface, PageId, ServiceStatus, StorageDevice } from './types';
import { CpuChart, Donut } from './components/Charts';
import { EmptyIcon, Panel, ProgressBar, ReadOnlyTag, SampleTag, StatePanel, StatusPill } from './components/Ui';
import { Icon } from './components/Icon';
import { t, type TranslationKey } from './i18n';

const titles: Record<PageId, { title: TranslationKey; description: TranslationKey }> = {
  overview: { title: 'page.overview.title', description: 'page.overview.description' }, inventory: { title: 'page.inventory.title', description: 'page.inventory.description' },
  storage: { title: 'page.storage.title', description: 'page.storage.description' }, network: { title: 'page.network.title', description: 'page.network.description' }, services: { title: 'page.services.title', description: 'page.services.description' },
};

const unavailable = () => t('state.unavailable');
const display = (value: string | null) => value ?? unavailable();
const formatGiB = (value: number | null) => value === null ? unavailable() : `${value.toLocaleString(undefined, { maximumFractionDigits: 1 })} GiB`;
const formatPercent = (value: number | null) => value === null ? unavailable() : `${Math.round(value)}%`;
const ratio = (used: number | null, total: number | null) => used === null || total === null || total <= 0 ? null : Math.round(used / total * 100);
const sumKnown = (values: (number | null)[]) => values.length === 0 || values.some(value => value === null) ? null : values.reduce<number>((sum, value) => sum + (value ?? 0), 0);

export function PageHeading({ page, mode }: { page: PageId; mode: 'demo' | 'live' }) {
  const item = titles[page];
  return <div className="page-heading"><div><div className="eyebrow">{t('page.eyebrow')} · {t('page.nodeOverview')}</div><h1>{t(item.title)}</h1><p>{t(item.description)}</p></div><div className="heading-meta">{mode === 'demo' ? <SampleTag /> : <span className="live-tag">{t('mode.live')}</span>}<ReadOnlyTag /></div></div>;
}

export function OverviewPage({ data, navigate }: { data: DashboardSnapshot; navigate: (page: PageId) => void }) {
  const memoryPercent = data.memory.utilizationPercent ?? ratio(data.memory.usedGiB, data.memory.totalGiB);
  const storageTotal = sumKnown(data.storage.map(disk => disk.capacityGiB));
  const storageUsed = sumKnown(data.storage.map(disk => disk.usedGiB));
  const storagePercent = ratio(storageUsed, storageTotal);
  const metrics = [
    { label: t('overview.cpuUsage'), value: formatPercent(data.cpu.utilization), caption: data.cpu.logicalProcessors === null ? t('live.metricUnavailable') : t('overview.logicalProcessors', { count: data.cpu.logicalProcessors }), tone: 'violet', icon: 'cpu' as const, percent: data.cpu.utilization },
    { label: t('overview.memoryUsage'), value: formatPercent(memoryPercent), caption: data.memory.usedGiB === null || data.memory.totalGiB === null ? t('live.metricUnavailable') : t('overview.memoryOf', { used: data.memory.usedGiB, total: data.memory.totalGiB }), tone: 'blue', icon: 'server' as const, percent: memoryPercent },
    { label: t('overview.storageUsed'), value: formatPercent(storagePercent), caption: storageUsed === null || storageTotal === null ? t('live.metricUnavailable') : t('overview.storageOf', { used: formatCapacity(storageUsed), total: formatCapacity(storageTotal) }), tone: 'green', icon: 'drive' as const, percent: storagePercent },
  ];
  return <>
    <div className="metric-grid">
      {metrics.map(metric => <article className="metric-card" key={metric.label}><div className="metric-top"><span>{metric.label}</span><span className={`metric-icon metric-icon--${metric.tone}`}><Icon name={metric.icon} size={17} /></span></div><div className="metric-value">{metric.value}</div><div className="metric-caption">{metric.caption}</div>{metric.percent !== null && <ProgressBar value={metric.percent} tone={metric.tone === 'blue' ? 'blue' : metric.tone === 'green' ? 'green' : 'violet'} />}</article>)}
      <article className="metric-card uptime-card"><div className="metric-top"><span>{t('overview.uptime')}</span><span className="metric-icon metric-icon--amber"><Icon name="clock" size={17} /></span></div><div className="uptime-value">{data.system.uptime?.split(',')[0] ?? unavailable()}</div><div className="metric-caption">{data.system.uptime ? `${t('overview.sinceRestart')} · ${data.system.uptime.split(',')[1]?.trim() ?? ''}` : t('live.metricUnavailable')}</div><div className="uptime-foot">{data.source === 'demo' && <>{t('overview.systemRunning')} <span className="sample-note">{t('overview.sample')}</span></>}</div></article>
    </div>
    <div className="content-grid content-grid--overview">
      <Panel title={t('overview.cpuPerformance')} subtitle={data.source === 'demo' ? t('overview.cpuLastHour') : t('live.noHistory')} action={<span className="chart-current"><i />{formatPercent(data.cpu.utilization)} {t('overview.now')}</span>} className="cpu-panel">
        {data.source === 'demo' ? <CpuChart /> : <div className="live-current-reading">{formatPercent(data.cpu.utilization)}<span>{t('overview.cpuCurrentOnly')}</span></div>}
        <div className="cpu-foot"><div><span>{t('overview.processor')}</span><strong>{display(data.cpu.model)}</strong></div><div><span>{t('overview.loadAverage')}</span><strong className="mono">{display(data.cpu.loadAverage)}</strong></div></div>
      </Panel>
      <Panel title={t('overview.memory')} subtitle={t('overview.currentAllocation')} className="memory-panel">
        <div className="memory-content">{memoryPercent === null ? <span>{t('live.metricUnavailable')}</span> : <Donut percent={memoryPercent} />}<div className="memory-legend"><div><i className="legend-dot legend-dot--violet" /><span>{t('overview.inUse')}</span><strong>{formatGiB(data.memory.usedGiB)}</strong></div><div><i className="legend-dot legend-dot--muted" /><span>{t('overview.available')}</span><strong>{formatGiB(data.memory.availableGiB)}</strong></div><div className="memory-total">{t('overview.totalMemory')} <strong>{formatGiB(data.memory.totalGiB)}</strong></div></div></div>
        <div className="memory-footer"><span>{t('overview.memoryPressure')}</span><strong className="status-text-good">{data.source === 'demo' ? <>{t('overview.normal')} · {t('overview.sample')}</> : t('live.metricUnavailable')}</strong></div>
      </Panel>
      <Panel title={t('overview.networkInterfaces')} subtitle={t('overview.interfaceAtGlance')} action={<button className="text-action" onClick={() => navigate('network')}>{t('action.viewAll')} <Icon name="arrow" size={14} /></button>} className="interfaces-panel"><div className="interface-list">{data.interfaces.slice(0, 2).map(iface => <InterfaceRow key={iface.name} item={iface} />)}</div></Panel>
      <Panel title={t('overview.systemInfo')} subtitle={t('overview.hostOs')} action={<button className="icon-action" aria-label={t('nav.inventory')} onClick={() => navigate('inventory')}><Icon name="arrow" size={16} /></button>} className="system-panel">
        <div className="system-info-grid"><InfoItem label={t('label.hostname')} value={data.system.hostname} mono /><InfoItem label={t('label.operatingSystem')} value={[data.system.distribution, data.system.release].filter(Boolean).join(' ') || null} /><InfoItem label={t('label.kernel')} value={data.system.kernel} mono /><InfoItem label={t('label.architecture')} value={data.system.architecture} mono /></div>
        <div className="system-hardware"><span className="hardware-avatar"><Icon name="cpu" size={17} /></span><div><strong>{display(data.cpu.model)}</strong><span>{data.cpu.logicalProcessors === null || data.memory.totalGiB === null ? t('live.metricUnavailable') : t('overview.coresMemory', { count: data.cpu.logicalProcessors, memory: data.memory.totalGiB })}</span></div>{data.source === 'demo' && <span className="sample-mini">{t('brand.demo')}</span>}</div>
      </Panel>
    </div>
    <div className="overview-bottom"><span>{data.source === 'demo' && <span className="sample-dot" />}{t(data.source === 'demo' ? 'overview.demoNotice' : 'overview.liveNotice')}</span><button className="text-action" onClick={() => navigate('services')}>{t('overview.browseServices')} <Icon name="arrow" size={14} /></button></div>
  </>;
}

export function InventoryPage({ data }: { data: DashboardSnapshot }) {
  return <div className="inventory-layout">
    <Panel title={t('label.operatingSystem')} subtitle={t('inventory.osDetails')} className="inventory-panel"><div className="detail-grid"><InfoItem label={t('inventory.distribution')} value={data.system.distribution} /><InfoItem label={t('inventory.release')} value={data.system.release} /><InfoItem label={t('label.hostname')} value={data.system.hostname} mono /><InfoItem label={t('label.kernel')} value={data.system.kernel} mono /><InfoItem label={t('label.architecture')} value={data.system.architecture} mono /><InfoItem label={t('overview.uptime')} value={data.system.uptime} /></div></Panel>
    <Panel title={t('inventory.processor')} subtitle={t('inventory.cpuInfo')} className="inventory-panel"><div className="inventory-feature"><span className="feature-icon feature-icon--violet"><Icon name="cpu" size={22} /></span><div><span>{t('inventory.model')}</span><strong>{display(data.cpu.model)}</strong></div></div><div className="detail-grid detail-grid--compact"><InfoItem label={t('inventory.processorCount')} value={data.cpu.logicalProcessors === null ? null : String(data.cpu.logicalProcessors)} /><InfoItem label={t('label.architecture')} value={data.cpu.architecture} mono /><InfoItem label={t('inventory.sampleUtilization')} value={data.cpu.utilization === null ? null : `${data.cpu.utilization}%`} /></div></Panel>
    <Panel title={t('overview.memory')} subtitle={t('inventory.memoryAllocation')} className="inventory-panel"><div className="memory-summary"><div><span>{t('inventory.used')}</span><strong>{formatGiB(data.memory.usedGiB)}</strong></div><div><span>{t('overview.available')}</span><strong>{formatGiB(data.memory.availableGiB)}</strong></div><div><span>{t('inventory.total')}</span><strong>{formatGiB(data.memory.totalGiB)}</strong></div></div>{data.memory.utilizationPercent !== null && <ProgressBar value={data.memory.utilizationPercent} />}</Panel>
    <Panel title={t('inventory.storageDevices')} subtitle={t('inventory.attachedSampleDevices')} className="inventory-panel inventory-wide"><div className="simple-device-list">{data.hardwareDevices.map((disk, index) => <div className="simple-device" key={`${disk.name ?? 'device'}-${index}`}><span className="device-icon"><Icon name="drive" size={17} /></span><div><strong>{display(disk.name)}</strong><span>{display(disk.model)}</span></div><span className="device-type">{disk.type}</span><strong className="device-capacity">{formatCapacity(disk.capacityGiB)}</strong></div>)}</div></Panel>
    <Panel title={t('inventory.graphics')} subtitle={t('inventory.displayAdapter')} className="inventory-panel"><div className="graphics-empty"><EmptyIcon><span>GPU</span></EmptyIcon><div><strong>{t(data.source === 'demo' ? 'inventory.demoGraphics' : 'live.graphicsUnavailable')}</strong><span>{t(data.source === 'demo' ? 'inventory.noGraphics' : 'live.metricUnavailable')}</span></div></div></Panel>
  </div>;
}

export function StoragePage({ devices }: { devices: StorageDevice[] }) {
  if (devices.length === 0) return <StatePanel state="empty" resource={t('state.storageDevices')} />;
  const total = sumKnown(devices.map(d => d.capacityGiB));
  const used = sumKnown(devices.map(d => d.usedGiB));
  const available = sumKnown(devices.map(d => d.availableGiB));
  const percent = ratio(used, total);
  return <><div className="storage-summary-grid"><article className="summary-card"><span>{t('storage.totalCapacity')}</span><strong>{formatCapacity(total)}</strong><small>{t('storage.acrossVolumes', { count: devices.length })}</small></article><article className="summary-card"><span>{t('inventory.used')}</span><strong>{formatCapacity(used)}</strong><small>{percent === null ? t('live.metricUnavailable') : t('storage.percentTotal', { percent })}</small></article><article className="summary-card"><span>{t('overview.available')}</span><strong>{formatCapacity(available)}</strong><small>{t('storage.sampleFree')}</small></article></div><Panel title={t('storage.volumes')} subtitle={t('storage.usageByDevice')} className="volume-panel"><div className="volume-list">{devices.map((disk, index) => <StorageRow key={`${disk.name}-${index}`} item={disk} />)}</div></Panel><div className="safe-note"><span className="safe-note-icon"><Icon name="check" size={15} /></span><div><strong>{t('storage.readOnlyTitle')}</strong><span>{t('storage.readOnlyDescription')}</span></div></div></>;
}

export function NetworkPage({ interfaces }: { interfaces: NetworkInterface[] }) {
  if (interfaces.length === 0) return <StatePanel state="empty" resource={t('state.interfaces')} />;
  return <><div className="network-summary"><div className="network-summary-icon"><Icon name="network" size={20} /></div><div><strong>{t('network.interfaceCount', { count: interfaces.length })}</strong><span>{t('network.sampleLink')} · {t('status.readOnly')}</span></div></div><div className="network-card-grid">{interfaces.map((iface, index) => <NetworkCard item={iface} key={`${iface.name}-${index}`} />)}</div><div className="safe-note"><span className="safe-note-icon"><Icon name="check" size={15} /></span><div><strong>{t('network.disabledTitle')}</strong><span>{t('network.disabledDescription')}</span></div></div></>;
}

export function ServicesPage({ services }: { services: ServiceStatus[] | null }) {
  if (services === null) return <div className="live-unavailable-panel" role="status"><EmptyIcon><Icon name="server" size={20} /></EmptyIcon><p>{t('live.serviceUnavailable')}</p></div>;
  if (services.length === 0) return <StatePanel state="empty" resource={t('state.services')} />;
  const running = services.filter(s => s.status === 'Running').length;
  return <><div className="services-callout"><span className="callout-icon"><Icon name="server" size={18} /></span><div><strong>{t('services.illustrativeTitle')}</strong><span>{t('services.illustrativeDescription')}</span></div><SampleTag compact /></div><div className="service-summary-row"><div className="service-summary-item"><span>{t('services.shown')}</span><strong>{services.length}</strong></div><div className="service-summary-item"><span>{t('services.sampleRunning')}</span><strong className="status-text-good">{running}</strong></div><div className="service-summary-item"><span>{t('services.attention')}</span><strong className="status-text-warning">{services.filter(s => s.status === 'Attention').length}</strong></div><ReadOnlyTag /></div><Panel title={t('page.services.title')} subtitle={t('services.illustrativeTitle')} className="services-panel"><div className="table-scroll"><table className="data-table service-table"><thead><tr><th>{t('services.service')}</th><th>{t('services.category')}</th><th>{t('services.status')}</th><th>{t('services.uptime')}</th></tr></thead><tbody>{services.map(service => <ServiceRow key={service.name} item={service} />)}</tbody></table></div></Panel><div className="safe-note"><span className="safe-note-icon"><Icon name="check" size={15} /></span><div><strong>{t('services.controlsTitle')}</strong><span>{t('services.controlsDescription')}</span></div></div></>;
}

function InterfaceRow({ item }: { item: NetworkInterface }) { return <div className="interface-row"><span className="interface-avatar"><Icon name="network" size={16} /></span><div className="interface-main"><strong>{item.name}</strong><span>{display(item.address)}</span></div><div className="interface-right"><StatusPill status={item.state} /><span>{display(item.speed)}</span></div></div>; }
function NetworkCard({ item }: { item: NetworkInterface }) {
  const typeKey: Record<NetworkInterface['type'], TranslationKey> = { Ethernet: 'network.typeEthernet', Bridge: 'network.typeBridge', Loopback: 'network.typeLoopback', Other: 'network.typeOther', Unknown: 'network.typeUnknown' };
  return <article className="network-card"><div className="network-card-top"><span className={`network-icon${item.state === 'Disconnected' ? ' network-icon--muted' : ''}`}><Icon name={item.type === 'Loopback' ? 'server' : 'network'} size={19} /></span><StatusPill status={item.state} /></div><div className="network-card-title"><h2>{item.name}</h2><span>{t(typeKey[item.type])}</span></div><div className="network-detail-grid"><InfoItem label={t('network.ipAddress')} value={item.address} mono /><InfoItem label={t('network.linkSpeed')} value={item.speed} /><InfoItem label={t('network.macAddress')} value={item.macAddress} mono /></div><div className="traffic-row"><div><span className="traffic-arrow traffic-arrow--down">↓</span>{t('network.received')} <strong>{display(item.rx)}</strong></div><div><span className="traffic-arrow traffic-arrow--up">↑</span>{t('network.sent')} <strong>{display(item.tx)}</strong></div></div></article>;
}
function StorageRow({ item }: { item: StorageDevice }) {
  const usedPercent = ratio(item.usedGiB, item.capacityGiB);
  return <article className="volume-row"><div className="volume-main"><span className="volume-icon"><Icon name="drive" size={20} /></span><div className="volume-name"><strong>{display(item.mountPoint)}</strong><span>{display(item.name)} · {display(item.model)}</span></div><span className="filesystem-pill">{display(item.filesystem)}</span></div><div className="volume-usage"><div className="volume-usage-label"><span><strong>{formatCapacity(item.usedGiB)}</strong> {t('storage.usedWord')} · {formatCapacity(item.availableGiB)} {t('overview.available')}</span><strong>{formatPercent(usedPercent)}</strong></div>{usedPercent !== null && <ProgressBar value={usedPercent} tone={usedPercent > 85 ? 'amber' : 'violet'} />}</div><div className="volume-capacity"><strong>{formatCapacity(item.capacityGiB)}</strong><span>{t('storage.capacity')}</span></div></article>;
}
function ServiceRow({ item }: { item: ServiceStatus }) {
  const categoryKey: Record<ServiceStatus['category'], TranslationKey> = { Core: 'category.core', Storage: 'category.storage', Network: 'category.network', Applications: 'category.applications' };
  return <tr><td><div className="service-name-cell"><span className={`service-led service-led--${item.status.toLowerCase()}`} /><div><strong>{item.name}</strong><span>{item.description}</span></div></div></td><td><span className="category-pill">{t(categoryKey[item.category])}</span></td><td><StatusPill status={item.status} /></td><td className="uptime-cell">{item.uptime} <span className="sample-mini">{t('brand.demo')}</span></td></tr>;
}
function InfoItem({ label, value, mono = false }: { label: string; value: string | null; mono?: boolean }) { return <div className="info-item"><span>{label}</span><strong className={mono ? 'mono' : ''}>{display(value)}</strong></div>; }
export function pageMeta(page: PageId) { return titles[page]; }
export function formatCapacity(gib: number | null) {
  if (gib === null) return unavailable();
  if (gib >= 1024) return `${(gib / 1024).toFixed(gib >= 10240 ? 1 : 2)} TiB`;
  return `${Math.round(gib)} GiB`;
}
