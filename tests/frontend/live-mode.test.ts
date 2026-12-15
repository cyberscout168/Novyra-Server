import assert from 'node:assert/strict';
import { test } from 'node:test';
import { ApiClientError, fetchInventory, parseInventoryEnvelope } from '../../src/api/client.ts';
import { mapInventory } from '../../src/api/mapInventory.ts';
import { DashboardController } from '../../src/data/dashboard-controller.ts';
import { createDemoSnapshot } from '../../src/data/demo.ts';
import type { LiveSnapshot } from '../../src/types.ts';

const timestamp = '2026-12-15T12:00:00.000Z';
const resource = { collection_status: 'complete', unavailable_reason: null };
const fixture = () => ({
  data: {
    collection_status: 'complete',
    collection_started_at: timestamp,
    collection_finished_at: timestamp,
    system: { ...resource, hostname: 'debian-node', distribution: 'Debian', release: '13', kernel: 'Linux 6.12', architecture: 'x86_64', uptime_seconds: 3600 },
    cpu: { ...resource, model: 'CPU model', architecture: 'x86_64', logical_processors: 8, utilization_percent: 25.5, load_average_1m: 0.5, load_average_5m: 0.4, load_average_15m: 0.3 },
    memory: { ...resource, total_bytes: 8589934592, used_bytes: 4294967296, available_bytes: 4294967296, utilization_percent: 50 },
    storage: { ...resource, devices: [{ name: 'sda', model: 'Disk', kind: 'ssd', capacity_bytes: 107374182400, removable: false }], filesystems: [{ device: '/dev/sda', filesystem: 'ext4', mount_point: '/', total_bytes: 107374182400, used_bytes: 53687091200, available_bytes: 53687091200 }] },
    network: { ...resource, interfaces: [{ name: 'eth0', kind: 'ethernet', state: 'up', mac_address: null, addresses: [{ family: 'ipv4', address: '192.168.1.2', prefix_length: 24 }], link_speed_mbps: 1000, rx_bytes: 1024, tx_bytes: 2048 }] },
  },
  meta: { api_version: 'v1', collected_at: timestamp },
});
const live = (): LiveSnapshot => mapInventory(parseInventoryEnvelope(fixture()));

test('Demo Mode uses sample data and does not call the backend', async () => {
  let calls = 0;
  const controller = new DashboardController(createDemoSnapshot(), async () => { calls += 1; return live(); });
  assert.equal(controller.getSnapshot().mode, 'demo');
  assert.equal(controller.getSnapshot().data?.source, 'demo');
  await controller.refresh();
  assert.equal(calls, 0);
  controller.dispose();
});

test('Live Mode maps a successful aggregate API response', async () => {
  const controller = new DashboardController(createDemoSnapshot(), async () => live());
  await controller.setMode('live');
  assert.equal(controller.getSnapshot().data?.source, 'live');
  assert.equal(controller.getSnapshot().data?.system.hostname, 'debian-node');
  assert.equal(controller.getSnapshot().lastSuccessfulAt, timestamp);
  controller.dispose();
});

test('backend unavailable and timeout produce explicit errors without Demo fallback', async t => {
  for (const kind of ['unavailable', 'timeout'] as const) {
    await t.test(kind, async () => {
      const controller = new DashboardController(createDemoSnapshot(), async () => { throw new ApiClientError(kind); });
      await controller.setMode('live');
      assert.equal(controller.getSnapshot().mode, 'live');
      assert.equal(controller.getSnapshot().data, null);
      assert.equal(controller.getSnapshot().error, kind);
      controller.dispose();
    });
  }
});

test('malformed API response is rejected', () => {
  const body = fixture();
  body.meta.api_version = 'v2';
  assert.throws(() => parseInventoryEnvelope(body), error => error instanceof ApiClientError && error.kind === 'invalid');
});

test('aggregate inventory accepts a response without top-level unavailable_reason', () => {
  const body = fixture();
  const parsed = parseInventoryEnvelope(body);
  assert.equal(parsed.data.collection_status, 'complete');
});

test('aggregate inventory rejects an invalid top-level collection_status', () => {
  const body = fixture();
  body.data.collection_status = 'invalid';
  assert.throws(() => parseInventoryEnvelope(body), error => error instanceof ApiClientError && error.kind === 'invalid');
});

test('API client accepts JSON and rejects network and deadline failures', async t => {
  await t.test('successful request', async () => {
    const fetchMock: typeof fetch = async () => new Response(JSON.stringify(fixture()), { status: 200, headers: { 'content-type': 'application/json' } });
    assert.equal((await fetchInventory(undefined, fetchMock)).meta.api_version, 'v1');
  });
  await t.test('network unavailable', async () => {
    const fetchMock: typeof fetch = async () => { throw new TypeError('offline'); };
    await assert.rejects(fetchInventory(undefined, fetchMock), error => error instanceof ApiClientError && error.kind === 'unavailable');
  });
  await t.test('deadline timeout', async () => {
    const fetchMock: typeof fetch = async (_input, init) => new Promise((_resolve, reject) => {
      init?.signal?.addEventListener('abort', () => reject(new DOMException('aborted', 'AbortError')), { once: true });
    });
    await assert.rejects(fetchInventory(undefined, fetchMock, 1), error => error instanceof ApiClientError && error.kind === 'timeout');
  });
});

test('partial inventory preserves nullable fields without inventing values', () => {
  const body = fixture();
  body.data.collection_status = 'partial';
  body.data.cpu.utilization_percent = null;
  body.data.memory.used_bytes = null;
  body.data.memory.utilization_percent = null;
  const mapped = mapInventory(parseInventoryEnvelope(body));
  assert.equal(mapped.collectionStatus, 'partial');
  assert.equal(mapped.cpu.utilization, null);
  assert.equal(mapped.memory.usedGiB, null);
});

test('refresh obtains a new live snapshot and switching modes clears live data', async () => {
  let calls = 0;
  const controller = new DashboardController(createDemoSnapshot(), async () => {
    calls += 1;
    const snapshot = live();
    snapshot.system.hostname = `node-${calls}`;
    return snapshot;
  });
  await controller.setMode('live');
  await controller.refresh();
  assert.equal(calls, 2);
  assert.equal(controller.getSnapshot().data?.system.hostname, 'node-2');
  await controller.setMode('demo');
  assert.equal(controller.getSnapshot().data?.source, 'demo');
  await controller.setMode('live');
  assert.equal(calls, 3);
  assert.equal(controller.getSnapshot().data?.system.hostname, 'node-3');
  controller.dispose();
});

test('refresh failure retains only the last real live snapshot and marks error', async () => {
  let fail = false;
  const controller = new DashboardController(createDemoSnapshot(), async () => {
    if (fail) throw new ApiClientError('unavailable');
    return live();
  });
  await controller.setMode('live');
  fail = true;
  await controller.refresh();
  assert.equal(controller.getSnapshot().data?.source, 'live');
  assert.equal(controller.getSnapshot().error, 'unavailable');
  controller.dispose();
});
