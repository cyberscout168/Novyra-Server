# Future Control Center API direction

## Status

Proposed frontend integration boundary only. No server API exists, no endpoint here is implemented, and the UI does not make network requests. This document does not select a transport or authentication implementation.

## Requirements

- Begin with explicitly read-only inventory endpoints for the prototype's needs.
- Keep management endpoints local/trusted by default; never expose a public management API by default.
- Authenticate and authorize every request before any host data is returned. Decide session, CSRF, origin, and local transport protections before connecting this UI.
- Return typed, versioned responses and structured errors. Distinguish unavailable data from zero values and partial inventory.
- Keep server secrets out of frontend bundles, browser storage, URLs, diagnostics, and logs.
- Do not add mutation endpoints to this UI milestone. Any later mutation requires a separate design, explicit user confirmation, authorization, audit, validation, and recovery controls.

## Candidate read-only resources

These are illustrative names, not an approved contract:

| Resource | Candidate response contents |
| --- | --- |
| `GET /api/v1/system` | Hostname, OS distribution/release, kernel, architecture, uptime |
| `GET /api/v1/inventory/cpu` | Model, architecture, logical processor count, optional utilization sample |
| `GET /api/v1/inventory/memory` | Total, used, and available bytes with a sample timestamp |
| `GET /api/v1/storage` | Device identifiers, capacity, filesystem, used and available bytes, mount point |
| `GET /api/v1/network/interfaces` | Interface name/type/state, MAC, addresses, link speed when available |
| `GET /api/v1/services` | Allowlisted service identity, display description, observed state, category |

The API should identify the collection time and indicate when a field is unknown or unavailable. The frontend's `SystemInfo`, `CpuInfo`, `MemoryInfo`, `StorageDevice`, `NetworkInterface`, and `ServiceStatus` types are demo-facing view models, not wire schemas. A future adapter should validate and map versioned API responses to these view models.

## Integration sequence

Approve the authentication and transport model first. Define schemas and error semantics, then add a read-only adapter behind a typed interface while retaining the demo provider for local UI work. Never silently fall back from an API failure to stale or fictional data without a prominent state indicator.
