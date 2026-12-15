import type { DemoSnapshot } from '../types';

// Fictional sample values for the frontend prototype. No host information is read.
export const demoSnapshot: DemoSnapshot = {
  system: {
    hostname: 'novyra-node-01',
    distribution: 'Debian GNU/Linux',
    release: '13 (trixie)',
    kernel: 'Linux 6.12.18-amd64',
    architecture: 'x86_64',
    uptime: '34 days, 7 hours',
  },
  cpu: {
    model: 'AMD EPYC 7313P 16-Core Processor',
    architecture: 'x86_64',
    logicalProcessors: 32,
    utilization: 28,
    loadAverage: '1.42  1.38  1.26',
  },
  memory: { totalGiB: 128, usedGiB: 82, availableGiB: 46 },
  storage: [
    { name: 'nvme0n1', model: 'Samsung PM9A3', capacityGiB: 1907, filesystem: 'ext4', usedGiB: 856, availableGiB: 1051, mountPoint: '/', type: 'NVMe' },
    { name: 'sda', model: 'Seagate IronWolf', capacityGiB: 7630, filesystem: 'xfs', usedGiB: 4912, availableGiB: 2718, mountPoint: '/srv/data', type: 'HDD' },
    { name: 'sdb', model: 'Seagate IronWolf', capacityGiB: 7630, filesystem: 'xfs', usedGiB: 3160, availableGiB: 4470, mountPoint: '/srv/backup', type: 'HDD' },
  ],
  interfaces: [
    { name: 'enp5s0', macAddress: '3C:EC:EF:4A:91:20', address: '192.168.10.24/24', type: 'Ethernet', state: 'Connected', speed: '2.5 Gbps', rx: '1.24 TB', tx: '846 GB' },
    { name: 'enp6s0', macAddress: '3C:EC:EF:4A:91:21', address: '—', type: 'Ethernet', state: 'Disconnected', speed: '—', rx: '0 B', tx: '0 B' },
    { name: 'lo', macAddress: '00:00:00:00:00:00', address: '127.0.0.1/8', type: 'Loopback', state: 'Connected', speed: '—', rx: '—', tx: '—' },
  ],
  services: [
    { name: 'smbd', description: 'Windows file sharing', status: 'Running', category: 'Storage', uptime: '12d 4h' },
    { name: 'ssh', description: 'Secure remote access', status: 'Running', category: 'Core', uptime: '34d 7h' },
    { name: 'docker', description: 'Container runtime', status: 'Running', category: 'Applications', uptime: '12d 4h' },
    { name: 'systemd-timesyncd', description: 'Network time synchronization', status: 'Running', category: 'Core', uptime: '34d 7h' },
    { name: 'smartd', description: 'Disk health monitoring', status: 'Attention', category: 'Storage', uptime: '34d 7h' },
    { name: 'nftables', description: 'Host firewall service', status: 'Running', category: 'Network', uptime: '34d 7h' },
  ],
};
