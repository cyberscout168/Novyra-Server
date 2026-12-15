import type { DemoSnapshot, NetworkInterface, PageId, ServiceStatus, StorageDevice } from './types';
import { CpuChart, Donut } from './components/Charts';
import { EmptyIcon, Panel, ProgressBar, ReadOnlyTag, SampleTag, StatePanel, StatusPill } from './components/Ui';
import { Icon } from './components/Icon';

const titles: Record<PageId, { title: string; description: string }> = {
  overview: { title: 'Overview', description: 'A clear view of your server at a glance.' },
  inventory: { title: 'System inventory', description: 'Hardware and operating system details for this node.' },
  storage: { title: 'Storage', description: 'Capacity and filesystem usage across attached volumes.' },
  network: { title: 'Network interfaces', description: 'Read-only view of detected interface details.' },
  services: { title: 'Services', description: 'A sample view of services that may run on a NOVYRA server.' },
};

export function PageHeading({ page }: { page: PageId }) {
  const item = titles[page];
  return <div className="page-heading"><div><div className="eyebrow">CONTROL CENTER <span>·</span> NODE OVERVIEW</div><h1>{item.title}</h1><p>{item.description}</p></div><div className="heading-meta"><SampleTag /><ReadOnlyTag /></div></div>;
}

export function OverviewPage({ data, navigate }: { data: DemoSnapshot; navigate: (page: PageId) => void }) {
  const memoryPercent = Math.round((data.memory.usedGiB / data.memory.totalGiB) * 100);
  const storageTotal = data.storage.reduce((sum, disk) => sum + disk.capacityGiB, 0);
  const storageUsed = data.storage.reduce((sum, disk) => sum + disk.usedGiB, 0);
  const storagePercent = Math.round((storageUsed / storageTotal) * 100);
  const metrics = [
    { label: 'CPU utilization', value: `${data.cpu.utilization}%`, caption: `${data.cpu.logicalProcessors} logical processors`, tone: 'violet', icon: 'cpu' as const, percent: data.cpu.utilization },
    { label: 'Memory usage', value: `${memoryPercent}%`, caption: `${data.memory.usedGiB} of ${data.memory.totalGiB} GiB`, tone: 'blue', icon: 'server' as const, percent: memoryPercent },
    { label: 'Storage used', value: `${storagePercent}%`, caption: `${formatCapacity(storageUsed)} of ${formatCapacity(storageTotal)}`, tone: 'green', icon: 'drive' as const, percent: storagePercent },
  ];
  return <>
    <div className="metric-grid">
      {metrics.map((metric) => <article className="metric-card" key={metric.label}><div className="metric-top"><span>{metric.label}</span><span className={`metric-icon metric-icon--${metric.tone}`}><Icon name={metric.icon} size={17} /></span></div><div className="metric-value">{metric.value}</div><div className="metric-caption">{metric.caption}</div><ProgressBar value={metric.percent} tone={metric.tone === 'blue' ? 'blue' : metric.tone === 'green' ? 'green' : 'violet'} /></article>)}
      <article className="metric-card uptime-card"><div className="metric-top"><span>System uptime</span><span className="metric-icon metric-icon--amber"><Icon name="clock" size={17} /></span></div><div className="uptime-value">{data.system.uptime.split(',')[0]}</div><div className="metric-caption">since last restart <span className="tiny-separator">·</span> {data.system.uptime.split(',')[1]?.trim()}</div><div className="uptime-foot"><span className="uptime-pulse" />System running <span className="sample-note">sample</span></div></article>
    </div>

    <div className="content-grid content-grid--overview">
      <Panel title="CPU performance" subtitle="Utilization over the last hour" action={<span className="chart-current"><i />{data.cpu.utilization}% now</span>} className="cpu-panel">
        <CpuChart />
        <div className="cpu-foot"><div><span>Processor</span><strong>{data.cpu.model}</strong></div><div><span>Load average</span><strong className="mono">{data.cpu.loadAverage}</strong></div></div>
      </Panel>
      <Panel title="Memory" subtitle="Current allocation" className="memory-panel">
        <div className="memory-content"><Donut percent={memoryPercent} /><div className="memory-legend"><div><i className="legend-dot legend-dot--violet" /><span>In use</span><strong>{data.memory.usedGiB} GiB</strong></div><div><i className="legend-dot legend-dot--muted" /><span>Available</span><strong>{data.memory.availableGiB} GiB</strong></div><div className="memory-total">Total memory <strong>{data.memory.totalGiB} GiB</strong></div></div></div>
        <div className="memory-footer"><span>Memory pressure</span><strong className="status-text-good">Normal <span>· sample</span></strong></div>
      </Panel>
      <Panel title="Network interfaces" subtitle="Interface status at a glance" action={<button className="text-action" onClick={() => navigate('network')}>View all <Icon name="arrow" size={14} /></button>} className="interfaces-panel">
        <div className="interface-list">{data.interfaces.slice(0, 2).map((iface) => <InterfaceRow key={iface.name} item={iface} />)}</div>
      </Panel>
      <Panel title="System information" subtitle="Host and operating system" action={<button className="icon-action" aria-label="Open system inventory" onClick={() => navigate('inventory')}><Icon name="arrow" size={16} /></button>} className="system-panel">
        <div className="system-info-grid"><InfoItem label="Hostname" value={data.system.hostname} mono /><InfoItem label="Operating system" value={`${data.system.distribution} ${data.system.release}`} /><InfoItem label="Kernel" value={data.system.kernel} mono /><InfoItem label="Architecture" value={data.system.architecture} mono /></div>
        <div className="system-hardware"><span className="hardware-avatar"><Icon name="cpu" size={17} /></span><div><strong>{data.cpu.model}</strong><span>{data.cpu.logicalProcessors} cores <i>·</i> {data.memory.totalGiB} GiB memory</span></div><span className="sample-mini">DEMO</span></div>
      </Panel>
    </div>
    <div className="overview-bottom"><span><span className="sample-dot" />Demo environment — no live server is connected.</span><button className="text-action" onClick={() => navigate('services')}>Browse sample services <Icon name="arrow" size={14} /></button></div>
  </>;
}

export function InventoryPage({ data }: { data: DemoSnapshot }) {
  return <div className="inventory-layout">
    <Panel title="Operating system" subtitle="Distribution and kernel details" className="inventory-panel">
      <div className="detail-grid"><InfoItem label="Distribution" value={data.system.distribution} /><InfoItem label="Release" value={data.system.release} /><InfoItem label="Hostname" value={data.system.hostname} mono /><InfoItem label="Kernel" value={data.system.kernel} mono /><InfoItem label="Architecture" value={data.system.architecture} mono /><InfoItem label="Uptime" value={data.system.uptime} /></div>
    </Panel>
    <Panel title="Processor" subtitle="CPU information" className="inventory-panel">
      <div className="inventory-feature"><span className="feature-icon feature-icon--violet"><Icon name="cpu" size={22} /></span><div><span>Model</span><strong>{data.cpu.model}</strong></div></div>
      <div className="detail-grid detail-grid--compact"><InfoItem label="Logical processors" value={`${data.cpu.logicalProcessors}`} /><InfoItem label="Architecture" value={data.cpu.architecture} mono /><InfoItem label="Sample utilization" value={`${data.cpu.utilization}%`} /></div>
    </Panel>
    <Panel title="Memory" subtitle="System memory allocation" className="inventory-panel">
      <div className="memory-summary"><div><span>Used</span><strong>{data.memory.usedGiB} <small>GiB</small></strong></div><div><span>Available</span><strong>{data.memory.availableGiB} <small>GiB</small></strong></div><div><span>Total</span><strong>{data.memory.totalGiB} <small>GiB</small></strong></div></div>
      <ProgressBar value={Math.round(data.memory.usedGiB / data.memory.totalGiB * 100)} />
    </Panel>
    <Panel title="Storage devices" subtitle="Attached sample devices" className="inventory-panel inventory-wide">
      <div className="simple-device-list">{data.storage.map(disk => <div className="simple-device" key={disk.name}><span className="device-icon"><Icon name="drive" size={17} /></span><div><strong>{disk.name}</strong><span>{disk.model}</span></div><span className="device-type">{disk.type}</span><strong className="device-capacity">{formatCapacity(disk.capacityGiB)}</strong></div>)}</div>
    </Panel>
    <Panel title="Graphics" subtitle="Display adapter" className="inventory-panel">
      <div className="graphics-empty"><EmptyIcon><span>GFX</span></EmptyIcon><div><strong>Demo graphics adapter</strong><span>Graphics details vary by hardware. No host scan is available in this prototype.</span></div></div>
    </Panel>
  </div>;
}

export function StoragePage({ devices }: { devices: StorageDevice[] }) {
  if (devices.length === 0) return <StatePanel state="empty" resource="storage devices" />;
  const total = devices.reduce((sum, d) => sum + d.capacityGiB, 0);
  const used = devices.reduce((sum, d) => sum + d.usedGiB, 0);
  return <>
    <div className="storage-summary-grid"><article className="summary-card"><span>Total capacity</span><strong>{formatCapacity(total)}</strong><small>Across {devices.length} demo volumes</small></article><article className="summary-card"><span>Used</span><strong>{formatCapacity(used)}</strong><small>{Math.round(used / total * 100)}% of total capacity</small></article><article className="summary-card"><span>Available</span><strong>{formatCapacity(total - used)}</strong><small>Sample free space</small></article></div>
    <Panel title="Volumes" subtitle="Usage by device" className="volume-panel"><div className="volume-list">{devices.map(disk => <StorageRow key={disk.name} item={disk} />)}</div></Panel>
    <div className="safe-note"><span className="safe-note-icon"><Icon name="check" size={15} /></span><div><strong>Read-only view</strong><span>Disk formatting, mounting, partitioning, and deletion are not available in this prototype.</span></div></div>
  </>;
}

export function NetworkPage({ interfaces }: { interfaces: NetworkInterface[] }) {
  if (interfaces.length === 0) return <StatePanel state="empty" resource="network interfaces" />;
  return <>
    <div className="network-summary"><div className="network-summary-icon"><Icon name="network" size={20} /></div><div><strong>{interfaces.length} interfaces</strong><span>Sample link information <i>·</i> Read only</span></div><span className="network-sample-badge">DEMO SNAPSHOT</span></div>
    <div className="network-card-grid">{interfaces.map(iface => <NetworkCard item={iface} key={iface.name} />)}</div>
    <div className="safe-note"><span className="safe-note-icon"><Icon name="check" size={15} /></span><div><strong>Network changes are disabled</strong><span>This page does not configure routing, bridge mode, NAT, DHCP, firewall rules, or port forwarding.</span></div></div>
  </>;
}

export function ServicesPage({ services }: { services: ServiceStatus[] }) {
  if (services.length === 0) return <StatePanel state="empty" resource="services" />;
  const running = services.filter(s => s.status === 'Running').length;
  return <>
    <div className="services-callout"><span className="callout-icon"><Icon name="server" size={18} /></span><div><strong>Illustrative service list</strong><span>These names and states are sample data. No real services are queried or controlled.</span></div><SampleTag compact /></div>
    <div className="service-summary-row"><div className="service-summary-item"><span>Services shown</span><strong>{services.length}</strong></div><div className="service-summary-item"><span>Sample running</span><strong className="status-text-good">{running}</strong></div><div className="service-summary-item"><span>Requires attention</span><strong className="status-text-warning">{services.filter(s => s.status === 'Attention').length}</strong></div><ReadOnlyTag /></div>
    <Panel title="Service overview" subtitle="Sample service inventory" className="services-panel">
      <div className="table-scroll"><table className="data-table service-table"><thead><tr><th>Service</th><th>Category</th><th>Status</th><th>Uptime</th></tr></thead><tbody>{services.map(service => <ServiceRow key={service.name} item={service} />)}</tbody></table></div>
    </Panel>
    <div className="safe-note"><span className="safe-note-icon"><Icon name="check" size={15} /></span><div><strong>Service controls are unavailable</strong><span>Starting, stopping, restarting, or modifying system services is outside the scope of this UI demo.</span></div></div>
  </>;
}

function InterfaceRow({ item }: { item: NetworkInterface }) {
  return <div className="interface-row"><span className="interface-avatar"><Icon name="network" size={16} /></span><div className="interface-main"><strong>{item.name}</strong><span>{item.address}</span></div><div className="interface-right"><StatusPill status={item.state} /><span>{item.speed}</span></div></div>;
}

function NetworkCard({ item }: { item: NetworkInterface }) {
  return <article className="network-card"><div className="network-card-top"><span className={`network-icon${item.state === 'Disconnected' ? ' network-icon--muted' : ''}`}><Icon name={item.type === 'Loopback' ? 'server' : 'network'} size={19} /></span><StatusPill status={item.state} /></div><div className="network-card-title"><h2>{item.name}</h2><span>{item.type}</span></div><div className="network-detail-grid"><InfoItem label="IP address" value={item.address} mono /><InfoItem label="Link speed" value={item.speed} /><InfoItem label="MAC address" value={item.macAddress} mono /></div><div className="traffic-row"><div><span className="traffic-arrow traffic-arrow--down">↓</span>Received <strong>{item.rx}</strong></div><div><span className="traffic-arrow traffic-arrow--up">↑</span>Sent <strong>{item.tx}</strong></div></div></article>;
}

function StorageRow({ item }: { item: StorageDevice }) {
  const usedPercent = Math.round(item.usedGiB / item.capacityGiB * 100);
  return <article className="volume-row"><div className="volume-main"><span className="volume-icon"><Icon name="drive" size={20} /></span><div className="volume-name"><strong>{item.mountPoint}</strong><span>{item.name} <i>·</i> {item.model}</span></div><span className="filesystem-pill">{item.filesystem}</span></div><div className="volume-usage"><div className="volume-usage-label"><span><strong>{formatCapacity(item.usedGiB)}</strong> used <i>·</i> {formatCapacity(item.availableGiB)} available</span><strong>{usedPercent}%</strong></div><ProgressBar value={usedPercent} tone={usedPercent > 85 ? 'amber' : 'violet'} /></div><div className="volume-capacity"><strong>{formatCapacity(item.capacityGiB)}</strong><span>Capacity</span></div></article>;
}

function ServiceRow({ item }: { item: ServiceStatus }) {
  return <tr><td><div className="service-name-cell"><span className={`service-led service-led--${item.status.toLowerCase()}`} /><div><strong>{item.name}</strong><span>{item.description}</span></div></div></td><td><span className="category-pill">{item.category}</span></td><td><StatusPill status={item.status} /></td><td className="uptime-cell">{item.uptime} <span className="sample-mini">DEMO</span></td></tr>;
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
