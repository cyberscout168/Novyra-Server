export type PageId = 'overview' | 'inventory' | 'storage' | 'network' | 'services';

export interface SystemInfo {
  hostname: string;
  distribution: string;
  release: string;
  kernel: string;
  architecture: string;
  uptime: string;
}

export interface CpuInfo {
  model: string;
  architecture: string;
  logicalProcessors: number;
  utilization: number;
  loadAverage: string;
}

export interface MemoryInfo {
  totalGiB: number;
  usedGiB: number;
  availableGiB: number;
}

export interface StorageDevice {
  name: string;
  model: string;
  capacityGiB: number;
  filesystem: string;
  usedGiB: number;
  availableGiB: number;
  mountPoint: string;
  type: 'NVMe' | 'SSD' | 'HDD';
}

export interface NetworkInterface {
  name: string;
  macAddress: string;
  address: string;
  type: 'Ethernet' | 'Bridge' | 'Loopback';
  state: 'Connected' | 'Disconnected' | 'Unknown';
  speed: string;
  rx: string;
  tx: string;
}

export interface ServiceStatus {
  name: string;
  description: string;
  status: 'Running' | 'Stopped' | 'Attention';
  category: 'Core' | 'Storage' | 'Network' | 'Applications';
  uptime: string;
}

export interface DemoSnapshot {
  system: SystemInfo;
  cpu: CpuInfo;
  memory: MemoryInfo;
  storage: StorageDevice[];
  interfaces: NetworkInterface[];
  services: ServiceStatus[];
}

export type ResourceState<T> =
  | { status: 'loading' }
  | { status: 'error'; message: string }
  | { status: 'empty' }
  | { status: 'ready'; data: T };
