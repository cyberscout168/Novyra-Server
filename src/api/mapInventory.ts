import { t } from '../i18n.ts';
import type { HardwareDevice, LiveSnapshot, NetworkInterface, StorageDevice, StorageKind } from '../types.ts';
import { bytesToGiB, type ApiInventoryEnvelope } from './client.ts';

function formatDuration(seconds: number | null): string | null {
  if (seconds === null) return null;
  const days = Math.floor(seconds / 86400);
  const hours = Math.floor((seconds % 86400) / 3600);
  const minutes = Math.floor((seconds % 3600) / 60);
  if (days > 0) return `${t('time.days', { count: days })}, ${t('time.hours', { count: hours })}`;
  if (hours > 0) return `${t('time.hours', { count: hours })}, ${t('time.minutes', { count: minutes })}`;
  if (minutes > 0) return t('time.minutes', { count: minutes });
  return t('time.seconds', { count: Math.floor(seconds) });
}

function formatNumber(value: number | null): string {
  return value === null ? '—' : value.toFixed(2);
}

function storageKind(kind: string): StorageKind {
  if (kind === 'nvme') return 'NVMe';
  if (kind === 'ssd') return 'SSD';
  if (kind === 'hdd') return 'HDD';
  if (kind === 'other') return 'Other';
  return 'Unknown';
}

function findDevice(name: string | null, devices: ApiInventoryEnvelope['data']['storage']['devices']) {
  if (!name) return undefined;
  return devices.find(device => device.name !== null && (name === device.name || name.startsWith(`${device.name}p`) || name.startsWith(device.name)));
}

function mapHardware(devices: ApiInventoryEnvelope['data']['storage']['devices']): HardwareDevice[] {
  return devices.map(device => ({
    name: device.name,
    model: device.model,
    capacityGiB: bytesToGiB(device.capacity_bytes),
    type: storageKind(device.kind),
  }));
}

function mapStorage(envelope: ApiInventoryEnvelope): StorageDevice[] {
  const devices = envelope.data.storage.devices;
  return envelope.data.storage.filesystems.map((filesystem, index) => {
    const device = findDevice(filesystem.device, devices);
    return {
      name: filesystem.device ?? filesystem.mount_point ?? `filesystem-${index + 1}`,
      model: device?.model ?? null,
      capacityGiB: bytesToGiB(filesystem.total_bytes),
      filesystem: filesystem.filesystem,
      usedGiB: bytesToGiB(filesystem.used_bytes),
      availableGiB: bytesToGiB(filesystem.available_bytes),
      mountPoint: filesystem.mount_point,
      type: device ? storageKind(device.kind) : 'Unknown',
    };
  });
}

function mapNetwork(envelope: ApiInventoryEnvelope): NetworkInterface[] {
  return envelope.data.network.interfaces.map((item): NetworkInterface => ({
    name: item.name,
    macAddress: item.mac_address,
    address: item.addresses.length ? item.addresses.map(address => `${address.address}/${address.prefix_length}`).join(' · ') : null,
    type: item.kind === 'ethernet' ? 'Ethernet' : item.kind === 'bridge' ? 'Bridge' : item.kind === 'loopback' ? 'Loopback' : item.kind === 'other' ? 'Other' : 'Unknown',
    state: item.state === 'up' ? 'Connected' : item.state === 'down' ? 'Disconnected' : 'Unknown',
    speed: item.link_speed_mbps === null ? null : `${item.link_speed_mbps} Mbps`,
    rx: formatByteCount(item.rx_bytes),
    tx: formatByteCount(item.tx_bytes),
  }));
}

export function formatByteCount(value: number | null): string | null {
  if (value === null) return null;
  const units = ['B', 'KiB', 'MiB', 'GiB', 'TiB'];
  let scaled = value;
  let unit = 0;
  while (scaled >= 1024 && unit < units.length - 1) {
    scaled /= 1024;
    unit += 1;
  }
  return `${scaled >= 100 || unit === 0 ? Math.round(scaled) : scaled.toFixed(1)} ${units[unit]}`;
}

export function mapInventory(envelope: ApiInventoryEnvelope): LiveSnapshot {
  const { data } = envelope;
  const loads = [data.cpu.load_average_1m, data.cpu.load_average_5m, data.cpu.load_average_15m];
  return {
    source: 'live',
    collectionStatus: data.collection_status,
    collectedAt: envelope.meta.collected_at,
    collectionStartedAt: data.collection_started_at,
    collectionFinishedAt: data.collection_finished_at,
    system: {
      hostname: data.system.hostname,
      distribution: data.system.distribution,
      release: data.system.release,
      kernel: data.system.kernel,
      architecture: data.system.architecture,
      uptime: formatDuration(data.system.uptime_seconds),
    },
    cpu: {
      model: data.cpu.model,
      architecture: data.cpu.architecture,
      logicalProcessors: data.cpu.logical_processors,
      utilization: data.cpu.utilization_percent,
      loadAverage: loads.some(value => value !== null) ? loads.map(formatNumber).join('  ') : null,
    },
    memory: {
      totalGiB: bytesToGiB(data.memory.total_bytes),
      usedGiB: bytesToGiB(data.memory.used_bytes),
      availableGiB: bytesToGiB(data.memory.available_bytes),
      utilizationPercent: data.memory.utilization_percent,
    },
    storage: mapStorage(envelope),
    hardwareDevices: mapHardware(data.storage.devices),
    interfaces: mapNetwork(envelope),
    services: null,
  };
}
