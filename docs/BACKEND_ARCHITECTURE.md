# NOVYRA Server read-only backend architecture

## Status

The read-only backend source is implemented under `backend/app/` using the approved Python/FastAPI/Pydantic design. It exposes the versioned contract in [API design](API_DESIGN.md). The installer now provides a systemd unit and loopback Nginx proxy; their real Debian behavior remains unverified because no isolated Debian target is available. Source review and mocked tests do not establish service integration or real Linux behavior.

## Technology decision

Use Python 3.11 or newer, FastAPI, and Pydantic v2 for the first API implementation. FastAPI provides typed HTTP routing, request/response validation and generated OpenAPI; Pydantic gives explicit schema validation at the process boundary; Python is a practical fit for read-only Linux inventory interfaces and Debian packaging. Keep the service modular and limited to inventory reads. This is a technology decision, not approval to add dependencies in this documentation task.

`pyproject.toml` bounds runtime dependencies to FastAPI 0.115–<1, Pydantic 2.9–<3, and Uvicorn 0.34–<1; test extras bound pytest 8–<9 and HTTPX 0.27–<1. These ranges are not a lockfile and do not authenticate package artifacts. The installer uses a release-local virtual environment, a clean pip environment, and the canonical HTTPS PyPI index. Exact versions/hashes, supported Debian release, and packaging still require review before production.

## Modules and responsibilities

Current package layout:

```text
backend/
  app/main.py                 application, routes, middleware, and error handlers
  app/schemas.py              Pydantic response and error schemas
  app/services/inventory.py   bounded concurrent aggregation
  app/collectors/             system, CPU, memory, storage, network readers
  app/core/config.py          fixed local bind, budgets, and collection limits
  app/core/errors.py          stable public error mapping
  app/core/logging.py         structured, redacted diagnostics
tests/backend/                mocked collector and API tests
```

Routes translate service results into schemas and HTTP status codes; they do not read host files directly. Collectors are narrow read-only functions over fixed OS interfaces and return typed values or a typed unavailable result. Aggregation applies per-collector and total deadlines. Schemas define the public contract; internal collector structures must not leak implementation details. Configuration owns deployment-safe constants and validated non-secret settings. Logging writes concise diagnostics to stdout/stderr for the future service manager and redacts request details and host-sensitive values.

When a Python 3.11+ development interpreter is available, install the declared test extra in an isolated project virtual environment and run `python -m pytest`. These are mocked/unit checks only. Do not start the server or treat this development workstation as a Linux installation/integration target; real host collection and service behavior require the isolated Debian environment.

No database, privileged agent, job system, or arbitrary subprocess layer is needed for this read-only slice. Do not add one without a separate decision and requirement.

## Request path and frontend boundary

```text
Khmer Control Center (browser)
  -> same-origin /api/v1 through Nginx on 127.0.0.1:8088
  -> future backend on 127.0.0.1 only
  -> typed route -> inventory service -> fixed read-only collectors
```

The ASGI entry point fixes the backend bind to `127.0.0.1:8765`; it does not accept a bind-address environment override. Nginx proxies same-origin `/api/` requests and also binds only to loopback. Same-origin access avoids a broad CORS policy; no CORS middleware is enabled. Remote use is limited to an operator-created SSH tunnel until a separate access-control design is approved. Loopback is not user authentication; local users and browser compromise remain in the trust model.

The browser validates/maps v1 responses into view models. Demo and Live data providers remain distinct; Live errors must not silently render fictional demo data.

## Configuration and logging boundary

Only the fixed loopback bind/port, collector budgets, request concurrency/timeouts, and collection limits are settings. The bind address is constant in code; no environment variable enables a public listener. Uvicorn caps concurrency at 32 and incomplete HTTP request data at 16 KiB; Nginx further caps API bodies at 1 KiB. No secrets are needed by this read-only service. Do not log request bodies, authorization material, environment dumps, full host paths, raw interface addresses, MAC addresses, or collector raw output. Logs use stable event/error codes and a request correlation ID. Public errors are sanitized separately from diagnostic logs.

Collectors do not accept paths, commands, interface names, or other selectors from HTTP input. Any OS paths used internally are fixed constants; kernel-enumerated interface/device names are validated before they are used to read fixed sysfs entries. Requests with query parameters or a declared GET body are rejected. Never use subprocess or shell execution; this API has no command execution facility.

## Runtime privilege model

The installed systemd unit uses `DynamicUser=yes`, an empty capability set, `NoNewPrivileges`, a strict read-only system view, private temporary/device namespaces, syscall/address-family restrictions, and CPU/memory/task/restart limits. Its writable state/configuration directories are separate from immutable releases. It needs read access only to selected kernel/system inventory interfaces. If a required metric cannot be read unprivileged, return null/unavailable; do not broaden privilege to make a dashboard field appear populated.

Verify exact systemd directive support and required `/proc`/`/sys` reads on the supported Debian VM before production use.

## Collection and failure behavior

Use bounded reads and lists. Per-collector deadline is 2 seconds, aggregate request budget 5 seconds, with at most five active collector workers. A failed metric is null; a failed collector is marked unavailable. Return partial inventory when other resources are valid; return a sanitized timeout error when the whole request exceeds its budget. Unknown is never zero. Do not persist inventory or retain samples between requests in the initial slice.

Storage collection currently reports `/`, `/boot`, `/boot/efi`, and direct-child mounts under `/srv`; it omits pseudo-filesystems and bind mounts. IPv4 collection uses Linux interface ioctls and IPv6 uses `/proc/net/if_inet6`; non-Linux platforms return unavailable/partial data. CPU utilization is a short two-sample `/proc/stat` estimate; if the sample cannot be read, the field is null. These platform limits avoid privileged dependencies.

The API does not collect GPU utilization, CPU temperature, SMART/RAID health, per-process resource use, service state, routes/gateways, DNS configuration, Wi-Fi SSIDs, or wireless credentials. Interface speed is not available on every virtual/loopback link. A future addition needs an explicit contract and security review rather than expanding collector output implicitly.

## Deferred gates

- Complete the installer, Nginx/systemd, Live API, update, and rollback matrix in an isolated Debian VM with snapshot/network isolation.
- Verify target Debian, Python/package lifecycle, unprivileged read access, service hardening, and recovery behavior in that environment.
- Authenticate source provenance and pin/hash-lock Python dependencies before production release.
- Design authentication before any access beyond loopback and an operator-managed SSH tunnel.
