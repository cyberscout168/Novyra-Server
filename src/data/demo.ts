import type { DemoSnapshot } from '../types.ts';
import { DEFAULT_LOCALE, t, type Locale } from '../i18n.ts';

// Fictional sample values for the frontend prototype. No host information is read.
export function createDemoSnapshot(locale: Locale = DEFAULT_LOCALE): DemoSnapshot {
  return {
    source: 'demo',
    collectionStatus: 'complete',
    collectedAt: null,
    collectionStartedAt: null,
    collectionFinishedAt: null,
    system: {
      hostname: 'novyra-node-01',
      distribution: 'Debian GNU/Linux',
      release: '13 (trixie)',
      kernel: 'Linux 6.12.18-amd64',
      architecture: 'x86_64',
      uptime: t('demo.uptime', {}, locale),
    },
    cpu: {
      model: 'AMD EPYC 7313P 16-Core Processor',
      architecture: 'x86_64',
      logicalProcessors: 32,
      utilization: 28,
      loadAverage: '1.42  1.38  1.26',
    },
    memory: { totalGiB: 128, usedGiB: 82, availableGiB: 46, utilizationPercent: 64.1 },
    storage: [
      { name: 'nvme0n1', model: 'Samsung PM9A3', capacityGiB: 1907, filesystem: 'ext4', usedGiB: 856, availableGiB: 1051, mountPoint: '/', type: 'NVMe' },
      { name: 'sda', model: 'Seagate IronWolf', capacityGiB: 7630, filesystem: 'xfs', usedGiB: 4912, availableGiB: 2718, mountPoint: '/srv/data', type: 'HDD' },
      { name: 'sdb', model: 'Seagate IronWolf', capacityGiB: 7630, filesystem: 'xfs', usedGiB: 3160, availableGiB: 4470, mountPoint: '/srv/backup', type: 'HDD' },
    ],
    hardwareDevices: [
      { name: 'nvme0n1', model: 'Samsung PM9A3', capacityGiB: 1907, type: 'NVMe' },
      { name: 'sda', model: 'Seagate IronWolf', capacityGiB: 7630, type: 'HDD' },
      { name: 'sdb', model: 'Seagate IronWolf', capacityGiB: 7630, type: 'HDD' },
    ],
    interfaces: [
      { name: 'enp5s0', macAddress: '3C:EC:EF:4A:91:20', address: '192.168.10.24/24', type: 'Ethernet', state: 'Connected', speed: '2.5 Gbps', rx: '1.24 TB', tx: '846 GB' },
      { name: 'enp6s0', macAddress: '3C:EC:EF:4A:91:21', address: t('demo.disconnected', {}, locale), type: 'Ethernet', state: 'Disconnected', speed: '—', rx: '0 B', tx: '0 B' },
      { name: 'lo', macAddress: '00:00:00:00:00:00', address: '127.0.0.1/8', type: 'Loopback', state: 'Connected', speed: '—', rx: '—', tx: '—' },
    ],
    services: [
      { name: 'smbd', description: t('demo.serviceSmb', {}, locale), status: 'Running', category: 'Storage', uptime: t('demo.serviceSmbUptime', {}, locale) },
      { name: 'ssh', description: t('demo.serviceSsh', {}, locale), status: 'Running', category: 'Core', uptime: t('demo.serviceSshUptime', {}, locale) },
      { name: 'docker', description: t('demo.serviceContainer', {}, locale), status: 'Running', category: 'Applications', uptime: t('demo.serviceContainerUptime', {}, locale) },
      { name: 'systemd-timesyncd', description: t('demo.serviceTime', {}, locale), status: 'Running', category: 'Core', uptime: t('demo.serviceTimeUptime', {}, locale) },
      { name: 'smartd', description: t('demo.serviceDisk', {}, locale), status: 'Attention', category: 'Storage', uptime: t('demo.serviceDiskUptime', {}, locale) },
      { name: 'nftables', description: t('demo.serviceFirewall', {}, locale), status: 'Running', category: 'Network', uptime: t('demo.serviceFirewallUptime', {}, locale) },
    ],
  };
}
