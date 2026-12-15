# NOVYRA Server API v1 design

## Status and scope

This is the approved design contract implemented by the read-only backend under `backend/app/` and consumed by the frontend's typed aggregate inventory client. No mutation, service-status, gateway, or router-configuration endpoint is part of v1.

The browser boundary is same-origin through the loopback Nginx site. Nginx proxies `/api/` to the backend, which binds only to `127.0.0.1`; neither listener is public by default. Because loopback is not authentication, remote viewing remains through an operator-managed SSH tunnel. Any change to remote access requires a separate authentication and transport design. Real proxy/service behavior still requires isolated Debian validation.

The ASGI entry point is `python -m backend.app` and fixes its listener to `127.0.0.1:8765`. The installer configures a systemd unit and Nginx proxy. FastAPI's interactive documentation and OpenAPI routes are disabled to avoid exposing an unnecessary interface.

## Conventions

- Base path: `/api/v1`; methods are `GET`; request bodies and query parameters are not accepted.
- Nginx limits proxied API request bodies to 1 KiB and bounds request/proxy timeouts. Uvicorn caps concurrent requests at 32, incomplete request data at 16 KiB, and keep-alive at 5 seconds.
- JSON uses UTF-8 and `application/json`. Every success includes `data` and `meta`.
- `meta.api_version` is the string `v1`; `meta.collected_at` is an RFC 3339 UTC timestamp ending in `Z`.
- Integers are JSON integers. Measurements are numeric and use the units in the schema; unknown/unavailable measurements are `null`, never fabricated zeroes.
- All inventory resource objects include `collection_status`: `complete`, `partial`, or `unavailable`. `unavailable_reason` is a stable reason code or `null`. For unavailable resources, data fields are null and collections are empty. A partial resource can contain usable values and nulls.
- Collection is a point-in-time read. Each resource uses its own collection timestamp only through the top-level `meta.collected_at`; aggregate inventory records a common collection window represented by its start and end timestamps.
- No response includes raw command output, credentials, environment variables, serial numbers, user-home paths, routes, DNS configuration, wireless credentials, or arbitrary file contents.

## Endpoints and success schemas

### `GET /api/v1/health`

Readiness only; do not disclose host inventory here.

```json
{
  "data": { "status": "ok" },
  "meta": { "api_version": "v1", "collected_at": "2026-01-01T00:00:00Z" }
}
```

`status` is `ok` or `degraded`. The implemented in-process health route returns `ok` with HTTP 200; no dependency readiness checks exist. Health does not expose hostname, versions, paths, or exception details.

### `GET /api/v1/system`

`data` fields: `collection_status: string`, `unavailable_reason: string|null`, `hostname: string|null`, `distribution: string|null`, `release: string|null`, `kernel: string|null`, `architecture: string|null`, `uptime_seconds: number|null`. Uptime is elapsed seconds, nonnegative; distribution/release/kernel are display values, not trusted identifiers. Hostname is exposed only to this loopback/trusted UI.

### `GET /api/v1/inventory/cpu`

`data` fields: `collection_status`, `unavailable_reason`, `model: string|null`, `architecture: string|null`, `logical_processors: integer|null`, `utilization_percent: number|null`, `load_average_1m: number|null`, `load_average_5m: number|null`, `load_average_15m: number|null`. Utilization is 0–100 percent; load averages are unitless. Unsupported metrics are null; do not infer utilization from load.

### `GET /api/v1/inventory/memory`

`data` fields: `collection_status`, `unavailable_reason`, `total_bytes: integer|null`, `used_bytes: integer|null`, `available_bytes: integer|null`, `utilization_percent: number|null`. Byte values are nonnegative. When all values are known, `used_bytes = total_bytes - available_bytes`; percent is `100 * used_bytes / total_bytes` for positive total. Values are sampled from OS memory accounting, not disk cache estimates invented by the UI.

### `GET /api/v1/inventory/storage`

`data` fields: `collection_status`, `unavailable_reason`, `devices: Device[]`, `filesystems: Filesystem[]`.

`Device`: `name: string|null` (kernel device name only), `model: string|null`, `kind: "nvme"|"ssd"|"hdd"|"other"|"unknown"`, `capacity_bytes: integer|null`, `removable: boolean|null`.

`Filesystem`: `device: string|null` (sanitized display source, not a stable identifier), `filesystem: string|null`, `mount_point: string|null`, `total_bytes: integer|null`, `used_bytes: integer|null`, `available_bytes: integer|null`. Omit pseudo-filesystems and per-user/private bind mounts; expose only needed system/data mount points. Do not include device serials, UUIDs, or arbitrary paths. Usage is the filesystem-reported value and may differ from device capacity.

### `GET /api/v1/inventory/network`

`data` fields: `collection_status`, `unavailable_reason`, `interfaces: Interface[]`.

`Interface`: `name: string`, `kind: "ethernet"|"bridge"|"loopback"|"other"|"unknown"`, `state: "up"|"down"|"unknown"`, `mac_address: string|null`, `addresses: Address[]`, `link_speed_mbps: number|null`, `rx_bytes: integer|null`, `tx_bytes: integer|null`.

`Address`: `family: "ipv4"|"ipv6"`, `address: string`, `prefix_length: integer`. Include only assigned interface addresses needed by the dashboard. These addresses, MACs, interface names, and host name are private host information: disclose them only through the loopback UI boundary. Do not return default routes, gateways, neighbors, SSIDs, or interface configuration. Counters are cumulative bytes since interface activation/reset; null means unavailable.

### `GET /api/v1/inventory`

`data` fields: `collection_status: string`, `collection_started_at: timestamp`, `collection_finished_at: timestamp`, `system: SystemData`, `cpu: CpuData`, `memory: MemoryData`, `storage: StorageData`, `network: NetworkData`. Nested schemas are exactly the `data` schemas above. Aggregate status is `complete` when all resources are complete, `partial` if any is partial/unavailable, and `unavailable` only if no inventory resource could be read. The top-level `meta.collected_at` equals `collection_finished_at`.

For endpoint failure where no meaningful resource result can be returned, use the shared error envelope. An individual collector failure in an otherwise valid resource response is represented by its collection status and null/empty fields, not a made-up value.

## Errors and validation

All errors use this envelope and never include a traceback, filesystem path, command output, or secret:

```json
{
  "error": {
    "code": "request_timeout",
    "message": "The inventory request timed out.",
    "details": []
  },
  "meta": { "api_version": "v1", "request_id": "opaque-id" }
}
```

`details` is an array of `{ "field": string, "reason": string }`; it is empty when there is no safe field-specific detail. Stable codes: `validation_error` (400), `not_found` (404), `method_not_allowed` (405), `request_timeout` (504), `collector_unavailable` (503), and `internal_error` (500). Error messages are safe display text; clients branch on code, not message. Unknown paths use 404. Requests with a body or query parameters are rejected with `validation_error`.

Collectors have a maximum 2-second individual budget and an aggregate request budget of 5 seconds. A collector that exceeds its budget is cancelled/abandoned and marked unavailable if the rest of the resource can be returned; if the request itself exceeds 5 seconds, return 504. Do not retry automatically in a way that multiplies the budget. The frontend should use a 6-second abort deadline and show timeout/unavailable state with an explicit retry. Exact implementation mechanics are deferred to implementation, but the observable contract is fixed here.

The implementation rejects all query strings and any GET request declaring a body. Resource collectors execute in worker threads, with a maximum of five active workers and a 2-second per-collector deadline. A worker that does not stop on timeout retains its slot until it exits, limiting accumulation. The aggregate endpoint uses the 5-second overall deadline. Unit tests mock the collector layer; these do not establish real Linux behavior.

## Example responses

Health response:

```json
{"data":{"status":"ok"},"meta":{"api_version":"v1","collected_at":"2026-01-01T00:00:00.000Z"}}
```

Partial memory response when the kernel value is unavailable:

```json
{"data":{"collection_status":"partial","unavailable_reason":"memory_fields_unavailable","total_bytes":1073741824,"used_bytes":null,"available_bytes":null,"utilization_percent":null},"meta":{"api_version":"v1","collected_at":"2026-01-01T00:00:00.000Z"}}
```

These are schema examples, not captured output from a Linux host.

## Version and compatibility

The URL major version is authoritative. Within `/v1`, additive optional fields may be added; clients must ignore unknown fields. Existing fields must not change type, unit, meaning, nullability, or enum values incompatibly. Removing/renaming fields, changing units/semantics, or adding a required field requires `/v2`. `meta.api_version` remains `v1` throughout v1. Pydantic response models must validate emitted payloads and reject invalid collector values before serialization.

## Frontend mapping and operating modes

`src/types.ts` models are presentation types, and `src/data/demo.ts` supplies fictional values only for Demo mode. The adapter maps wire data as follows:

| API value | Current view model |
| --- | --- |
| `system.hostname`, distribution, release, kernel, architecture | `SystemInfo`; format `uptime_seconds` as a localized duration |
| CPU model, architecture, logical processors, utilization | `CpuInfo`; format the three load numbers for the current display string |
| Memory byte counts | `MemoryInfo` GiB values using `bytes / 1,073,741,824` |
| Storage device and filesystem byte counts, kind, mount point | `HardwareDevice` and `StorageDevice`; convert bytes to GiB and map enum values; unknown values remain nullable |
| Network interface and addresses/counters | `NetworkInterface`; format addresses, Mbps and byte counters for display; map enum values explicitly |
| No v1 equivalent | `ServiceStatus`; Live mode must show an explicit unavailable/not-in-v1 state, never demo services |

Demo mode remains the default local sample provider. Live mode calls only `GET /api/v1/inventory`, validates the response envelope and nested fields, and maps bytes to GiB and API enums to presentation labels. Unknown values remain null and render as unavailable. CPU history, GPU, and service status have no v1 equivalent and are not populated from demo data in Live mode. Failed requests show localized unavailable, timeout, or malformed-response states; manual refresh is available, with no automatic retry. A failed refresh may retain the last successful Live snapshot with a visible stale-data warning. Live never falls back to Demo mode.

The API client uses a six-second browser abort deadline and ignores additive unknown object properties for v1 compatibility while validating known required fields and value bounds. Real same-origin Live requests require an external `/api/` reverse proxy to the backend's loopback listener. Nginx configuration and real integration validation are outside the frontend task and remain deferred to the isolated Debian environment.

Authentication is intentionally not claimed by this read-only contract. Loopback binding and same-origin proxy reduce exposure but do not protect against other local users or a compromised browser. Before providing access beyond the local machine/administrator SSH tunnel, approve authentication, authorization, CSRF/origin, and transport protections.
