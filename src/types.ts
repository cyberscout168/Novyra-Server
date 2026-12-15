export type PageId = 'overview' | 'inventory' | 'storage' | 'network' | 'services';
export type DataMode = 'demo' | 'live';
export type CollectionStatus = 'complete' | 'partial' | 'unavailable';

export interface SystemInfo {
  hostname: string | null;
  distribution: string | null;
  release: string | null;
  kernel: string | null;
  architecture: string | null;
  uptime: string | null;
}

export interface CpuInfo {
  model: string | null;
  architecture: string | null;
  logicalProcessors: number | null;
  utilization: number | null;
  loadAverage: string | null;
}

export interface MemoryInfo {
  totalGiB: number | null;
  usedGiB: number | null;
  availableGiB: number | null;
  utilizationPercent: number | null;
}

export type StorageKind = 'NVMe' | 'SSD' | 'HDD' | 'Other' | 'Unknown';

export interface HardwareDevice {
  name: string | null;
  model: string | null;
  capacityGiB: number | null;
  type: StorageKind;
}

export interface StorageDevice {
  name: string;
  model: string | null;
  capacityGiB: number | null;
  filesystem: string | null;
  usedGiB: number | null;
  availableGiB: number | null;
  mountPoint: string | null;
  type: StorageKind;
}

export interface NetworkInterface {
  name: string;
  macAddress: string | null;
  address: string | null;
  type: 'Ethernet' | 'Bridge' | 'Loopback' | 'Other' | 'Unknown';
  state: 'Connected' | 'Disconnected' | 'Unknown';
  speed: string | null;
  rx: string | null;
  tx: string | null;
}

export interface ServiceStatus {
  name: string;
  description: string;
  status: 'Running' | 'Stopped' | 'Attention';
  category: 'Core' | 'Storage' | 'Network' | 'Applications';
  uptime: string;
}

export interface DashboardSnapshot {
  source: DataMode;
  collectionStatus: CollectionStatus;
  collectedAt: string | null;
  collectionStartedAt: string | null;
  collectionFinishedAt: string | null;
  system: SystemInfo;
  cpu: CpuInfo;
  memory: MemoryInfo;
  storage: StorageDevice[];
  hardwareDevices: HardwareDevice[];
  interfaces: NetworkInterface[];
  services: ServiceStatus[] | null;
}

export interface DemoSnapshot extends DashboardSnapshot {
  source: 'demo';
  services: ServiceStatus[];
}

export interface LiveSnapshot extends DashboardSnapshot {
  source: 'live';
  services: null;
}

export type LiveFailure = 'unavailable' | 'timeout' | 'invalid';

export interface DashboardState {
  mode: DataMode;
  data: DashboardSnapshot | null;
  loading: boolean;
  refreshing: boolean;
  error: LiveFailure | null;
  lastSuccessfulAt: string | null;
}

export type ResourceState<T> =
  | { status: 'loading' }
  | { status: 'error'; message: string }
  | { status: 'empty' }
  | { status: 'ready'; data: T };
