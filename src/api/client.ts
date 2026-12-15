import type { CollectionStatus, LiveFailure, LiveSnapshot } from '../types.ts';

export interface ApiResource {
  collection_status: CollectionStatus;
  unavailable_reason: string | null;
}

export interface ApiInventory {
  collection_status: CollectionStatus;
  collection_started_at: string;
  collection_finished_at: string;
  system: ApiSystem;
  cpu: ApiCpu;
  memory: ApiMemory;
  storage: ApiStorage;
  network: ApiNetwork;
}

export interface ApiSystem extends ApiResource {
  hostname: string | null;
  distribution: string | null;
  release: string | null;
  kernel: string | null;
  architecture: string | null;
  uptime_seconds: number | null;
}

export interface ApiCpu extends ApiResource {
  model: string | null;
  architecture: string | null;
  logical_processors: number | null;
  utilization_percent: number | null;
  load_average_1m: number | null;
  load_average_5m: number | null;
  load_average_15m: number | null;
}

export interface ApiMemory extends ApiResource {
  total_bytes: number | null;
  used_bytes: number | null;
  available_bytes: number | null;
  utilization_percent: number | null;
}

export interface ApiStorageDevice {
  name: string | null;
  model: string | null;
  kind: 'nvme' | 'ssd' | 'hdd' | 'other' | 'unknown';
  capacity_bytes: number | null;
  removable: boolean | null;
}

export interface ApiFilesystem {
  device: string | null;
  filesystem: string | null;
  mount_point: string | null;
  total_bytes: number | null;
  used_bytes: number | null;
  available_bytes: number | null;
}

export interface ApiStorage extends ApiResource {
  devices: ApiStorageDevice[];
  filesystems: ApiFilesystem[];
}

export interface ApiAddress {
  family: 'ipv4' | 'ipv6';
  address: string;
  prefix_length: number;
}

export interface ApiInterface {
  name: string;
  kind: 'ethernet' | 'bridge' | 'loopback' | 'other' | 'unknown';
  state: 'up' | 'down' | 'unknown';
  mac_address: string | null;
  addresses: ApiAddress[];
  link_speed_mbps: number | null;
  rx_bytes: number | null;
  tx_bytes: number | null;
}

export interface ApiNetwork extends ApiResource {
  interfaces: ApiInterface[];
}

export interface ApiInventoryEnvelope {
  data: ApiInventory;
  meta: { api_version: 'v1'; collected_at: string };
}

export class ApiClientError extends Error {
  readonly kind: LiveFailure | 'aborted';

  constructor(kind: LiveFailure | 'aborted') {
    super(kind);
    this.kind = kind;
    this.name = 'ApiClientError';
  }
}

const STATUS = new Set<CollectionStatus>(['complete', 'partial', 'unavailable']);
const STORAGE_KIND = new Set<ApiStorageDevice['kind']>(['nvme', 'ssd', 'hdd', 'other', 'unknown']);
const INTERFACE_KIND = new Set<ApiInterface['kind']>(['ethernet', 'bridge', 'loopback', 'other', 'unknown']);
const INTERFACE_STATE = new Set<ApiInterface['state']>(['up', 'down', 'unknown']);
const GIB = 1024 ** 3;

function invalid(): never {
  throw new ApiClientError('invalid');
}

function record(value: unknown): Record<string, unknown> {
  if (value === null || typeof value !== 'object' || Array.isArray(value)) return invalid();
  return value as Record<string, unknown>;
}

function string(value: unknown, maxLength = 4096): string {
  if (typeof value !== 'string' || value.length > maxLength) return invalid();
  return value;
}

function nullableString(value: unknown, maxLength = 4096): string | null {
  return value === null ? null : string(value, maxLength);
}

function number(value: unknown, options: { integer?: boolean; min?: number; max?: number } = {}): number {
  if (typeof value !== 'number' || !Number.isFinite(value)) return invalid();
  if (options.integer && !Number.isSafeInteger(value)) return invalid();
  if (options.min !== undefined && value < options.min) return invalid();
  if (options.max !== undefined && value > options.max) return invalid();
  return value;
}

function nullableNumber(value: unknown, options: { integer?: boolean; min?: number; max?: number } = {}): number | null {
  return value === null ? null : number(value, options);
}

function timestamp(value: unknown): string {
  const candidate = string(value, 40);
  if (!candidate.endsWith('Z') || !Number.isFinite(Date.parse(candidate))) return invalid();
  return candidate;
}

function resource(value: unknown): ApiResource {
  const source = record(value);
  if (!STATUS.has(source.collection_status as CollectionStatus)) return invalid();
  return {
    collection_status: source.collection_status as CollectionStatus,
    unavailable_reason: nullableString(source.unavailable_reason, 64),
  };
}

function parseSystem(value: unknown): ApiSystem {
  const source = record(value);
  return {
    ...resource(source),
    hostname: nullableString(source.hostname, 253),
    distribution: nullableString(source.distribution, 160),
    release: nullableString(source.release, 160),
    kernel: nullableString(source.kernel, 160),
    architecture: nullableString(source.architecture, 64),
    uptime_seconds: nullableNumber(source.uptime_seconds, { min: 0 }),
  };
}

function parseCpu(value: unknown): ApiCpu {
  const source = record(value);
  return {
    ...resource(source),
    model: nullableString(source.model, 160),
    architecture: nullableString(source.architecture, 64),
    logical_processors: nullableNumber(source.logical_processors, { integer: true, min: 1 }),
    utilization_percent: nullableNumber(source.utilization_percent, { min: 0, max: 100 }),
    load_average_1m: nullableNumber(source.load_average_1m, { min: 0 }),
    load_average_5m: nullableNumber(source.load_average_5m, { min: 0 }),
    load_average_15m: nullableNumber(source.load_average_15m, { min: 0 }),
  };
}

function parseMemory(value: unknown): ApiMemory {
  const source = record(value);
  const result: ApiMemory = {
    ...resource(source),
    total_bytes: nullableNumber(source.total_bytes, { integer: true, min: 0 }),
    used_bytes: nullableNumber(source.used_bytes, { integer: true, min: 0 }),
    available_bytes: nullableNumber(source.available_bytes, { integer: true, min: 0 }),
    utilization_percent: nullableNumber(source.utilization_percent, { min: 0, max: 100 }),
  };
  if (result.total_bytes !== null && result.available_bytes !== null) {
    if (result.available_bytes > result.total_bytes) return invalid();
    if (result.used_bytes !== null && result.used_bytes !== result.total_bytes - result.available_bytes) return invalid();
  }
  return result;
}

function parseStorage(value: unknown): ApiStorage {
  const source = record(value);
  const devices = source.devices;
  const filesystems = source.filesystems;
  if (!Array.isArray(devices) || devices.length > 128 || !Array.isArray(filesystems) || filesystems.length > 128) return invalid();
  return {
    ...resource(source),
    devices: devices.map((value): ApiStorageDevice => {
      const item = record(value);
      if (!STORAGE_KIND.has(item.kind as ApiStorageDevice['kind'])) return invalid();
      return {
        name: nullableString(item.name, 128),
        model: nullableString(item.model, 120),
        kind: item.kind as ApiStorageDevice['kind'],
        capacity_bytes: nullableNumber(item.capacity_bytes, { integer: true, min: 0 }),
        removable: item.removable === null ? null : typeof item.removable === 'boolean' ? item.removable : invalid(),
      };
    }),
    filesystems: filesystems.map((value): ApiFilesystem => {
      const item = record(value);
      const total = nullableNumber(item.total_bytes, { integer: true, min: 0 });
      const used = nullableNumber(item.used_bytes, { integer: true, min: 0 });
      const available = nullableNumber(item.available_bytes, { integer: true, min: 0 });
      if (total !== null && ((used !== null && used > total) || (available !== null && available > total))) return invalid();
      return {
        device: nullableString(item.device, 128),
        filesystem: nullableString(item.filesystem, 32),
        mount_point: nullableString(item.mount_point, 255),
        total_bytes: total,
        used_bytes: used,
        available_bytes: available,
      };
    }),
  };
}

function parseNetwork(value: unknown): ApiNetwork {
  const source = record(value);
  if (!Array.isArray(source.interfaces) || source.interfaces.length > 128) return invalid();
  return {
    ...resource(source),
    interfaces: source.interfaces.map((value): ApiInterface => {
      const item = record(value);
      if (!INTERFACE_KIND.has(item.kind as ApiInterface['kind']) || !INTERFACE_STATE.has(item.state as ApiInterface['state'])) return invalid();
      if (!Array.isArray(item.addresses) || item.addresses.length > 16) return invalid();
      const addresses = item.addresses.map((addressValue): ApiAddress => {
        const address = record(addressValue);
        const family = address.family;
        const value = string(address.address, 45);
        const prefix = number(address.prefix_length, { integer: true, min: 0, max: family === 'ipv4' ? 32 : 128 });
        if (family === 'ipv4') {
          const octets = value.split('.');
          if (octets.length !== 4 || octets.some(octet => !/^\d{1,3}$/.test(octet) || Number(octet) > 255)) return invalid();
        } else if (family === 'ipv6') {
          if (!value.includes(':') || !/^[0-9a-f:]+$/i.test(value)) return invalid();
        } else return invalid();
        return { family, address: value, prefix_length: prefix };
      });
      const mac = nullableString(item.mac_address, 17);
      if (mac !== null && !/^[0-9a-f]{2}(?::[0-9a-f]{2}){5}$/i.test(mac)) return invalid();
      return {
        name: string(item.name, 15),
        kind: item.kind as ApiInterface['kind'],
        state: item.state as ApiInterface['state'],
        mac_address: mac,
        addresses,
        link_speed_mbps: nullableNumber(item.link_speed_mbps, { min: 0 }),
        rx_bytes: nullableNumber(item.rx_bytes, { integer: true, min: 0 }),
        tx_bytes: nullableNumber(item.tx_bytes, { integer: true, min: 0 }),
      };
    }),
  };
}

export function parseInventoryEnvelope(value: unknown): ApiInventoryEnvelope {
  const envelope = record(value);
  const meta = record(envelope.meta);
  if (meta.api_version !== 'v1') return invalid();
  const data = record(envelope.data);
  if (!STATUS.has(data.collection_status as CollectionStatus)) return invalid();
  const inventory: ApiInventory = {
    collection_status: data.collection_status as CollectionStatus,
    collection_started_at: timestamp(data.collection_started_at),
    collection_finished_at: timestamp(data.collection_finished_at),
    system: parseSystem(data.system),
    cpu: parseCpu(data.cpu),
    memory: parseMemory(data.memory),
    storage: parseStorage(data.storage),
    network: parseNetwork(data.network),
  };
  const collectedAt = timestamp(meta.collected_at);
  if (collectedAt !== inventory.collection_finished_at) return invalid();
  return { data: inventory, meta: { api_version: 'v1', collected_at: collectedAt } };
}

export async function fetchInventory(
  signal?: AbortSignal,
  fetchImpl: typeof fetch = fetch,
  timeoutMs = 6000,
): Promise<ApiInventoryEnvelope> {
  const request = new AbortController();
  let timedOut = false;
  const timeout = setTimeout(() => {
    timedOut = true;
    request.abort();
  }, timeoutMs);
  const abortFromCaller = () => request.abort();
  if (signal?.aborted) request.abort();
  else signal?.addEventListener('abort', abortFromCaller, { once: true });

  try {
    const response = await fetchImpl('/api/v1/inventory', {
      method: 'GET',
      headers: { Accept: 'application/json' },
      cache: 'no-store',
      signal: request.signal,
    });
    if (!response.ok) {
      let code = '';
      try {
        const body = record(await response.json());
        const error = record(body.error);
        code = typeof error.code === 'string' ? error.code : '';
      } catch {
        // A non-JSON error response is still a backend connection failure.
      }
      if (response.status === 504 || code === 'request_timeout') throw new ApiClientError('timeout');
      throw new ApiClientError('unavailable');
    }
    const contentType = response.headers.get('content-type') ?? '';
    if (!contentType.toLowerCase().includes('application/json')) throw new ApiClientError('invalid');
    try {
      return parseInventoryEnvelope(await response.json());
    } catch (error) {
      if (error instanceof ApiClientError) throw error;
      throw new ApiClientError('invalid');
    }
  } catch (error) {
    if (error instanceof ApiClientError) throw error;
    if (signal?.aborted) throw new ApiClientError('aborted');
    if (timedOut || request.signal.aborted) throw new ApiClientError('timeout');
    throw new ApiClientError('unavailable');
  } finally {
    clearTimeout(timeout);
    signal?.removeEventListener('abort', abortFromCaller);
  }
}

export function bytesToGiB(value: number | null): number | null {
  return value === null ? null : value / GIB;
}

export function isLiveSnapshot(value: unknown): value is LiveSnapshot {
  return typeof value === 'object' && value !== null && (value as { source?: unknown }).source === 'live';
}
