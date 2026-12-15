# NOVYRA Server read-only backend architecture

## Status

The read-only backend source is implemented under `backend/app/` using the approved Python/FastAPI/Pydantic design. It exposes the versioned contract in [API design](API_DESIGN.md). No service is installed, and no Nginx proxy is configured. Task 03.5's isolated Debian validation remains blocked, so target Debian compatibility, service integration, and real Linux behavior are unverified. This task therefore limits verification to mocked tests and static review.

## Technology decision

Use Python 3.11 or newer, FastAPI, and Pydantic v2 for the first API implementation. FastAPI provides typed HTTP routing, request/response validation and generated OpenAPI; Pydantic gives explicit schema validation at the process boundary; Python is a practical fit for read-only Linux inventory interfaces and Debian packaging. Keep the service modular and limited to inventory reads. This is a technology decision, not approval to add dependencies in this documentation task.

`pyproject.toml` bounds runtime dependencies to FastAPI 0.115–<1, Pydantic 2.9–<3, and Uvicorn 0.34–<1; test extras bound pytest 8–<9 and HTTPX 0.27–<1. These ranges are compatibility constraints, not tested/pinned releases. No lockfile is included. Verify exact compatible versions, interpreter availability, supported Debian release, and packaging after the isolated Debian gate. Do not install Python packages into the system interpreter; use a controlled virtual environment or reviewed Debian packaging. No package installation or runtime execution was performed for this task.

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

The ASGI entry point fixes the backend bind to `127.0.0.1:8765`; it does not accept a bind-address environment override. Nginx proxying is a future deployment change and must retain loopback-only exposure. Same-origin access avoids a broad CORS policy; no CORS middleware is enabled. Remote use is limited to an operator-created SSH tunnel until a separate access-control design is approved. Loopback is not user authentication; local users and browser compromise remain in the trust model.

The browser validates/maps v1 responses into view models. Demo and Live data providers remain distinct; Live errors must not silently render fictional demo data. Current UI is demo-only and no API client exists.

## Configuration and logging boundary

Only the fixed loopback bind/port, collector budgets, and collection limits are settings. The bind address is constant in code; no environment variable enables a public listener. No secrets are needed by this read-only service. Do not log request bodies, authorization material, environment dumps, full host paths, raw interface addresses, MAC addresses, or collector raw output. Logs use stable event/error codes and a request correlation ID. Public errors are sanitized separately from diagnostic logs.

Collectors do not accept paths, commands, interface names, or other selectors from HTTP input. Any OS paths used internally are fixed constants; kernel-enumerated interface/device names are validated before they are used to read fixed sysfs entries. Requests with query parameters or a declared GET body are rejected. Never use subprocess or shell execution; this API has no command execution facility.

## Runtime privilege model

Run as a dedicated unprivileged system account with no login shell, no supplementary administrative groups, and no Linux capabilities. It needs read access only to selected kernel/system inventory interfaces. It must not run as root, write system configuration, manage services, change routes/firewall, or access secret stores. If a required metric cannot be read unprivileged, return null/unavailable; do not broaden privilege to make a dashboard field appear populated.

Future service hardening should grant read-only access to only required `/proc` and `/sys` information, use a private writable runtime directory only if required, and deny unrelated writes/devices. Exact systemd sandbox directives and ownership require Debian VM validation and a separate deployment review; none are installed or configured by this task.

## Collection and failure behavior

Use bounded reads and lists. Per-collector deadline is 2 seconds, aggregate request budget 5 seconds, with at most five active collector workers. A failed metric is null; a failed collector is marked unavailable. Return partial inventory when other resources are valid; return a sanitized timeout error when the whole request exceeds its budget. Unknown is never zero. Do not persist inventory or retain samples between requests in the initial slice.

Storage collection currently reports `/`, `/boot`, `/boot/efi`, and direct-child mounts under `/srv`; it omits pseudo-filesystems and bind mounts. IPv4 collection uses Linux interface ioctls and IPv6 uses `/proc/net/if_inet6`; non-Linux platforms return unavailable/partial data. CPU utilization is a short two-sample `/proc/stat` estimate; if the sample cannot be read, the field is null. These platform limits avoid privileged dependencies.

The API does not collect GPU utilization, CPU temperature, SMART/RAID health, per-process resource use, service state, routes/gateways, DNS configuration, Wi-Fi SSIDs, or wireless credentials. Interface speed is not available on every virtual/loopback link. A future addition needs an explicit contract and security review rather than expanding collector output implicitly.

## Deferred gates

- Complete Task 03.5 baseline in an isolated Debian VM with snapshot/network isolation; the latest recorded attempt had no compliant VM/engine and did not run the installer matrix.
- Verify target Debian, Python and package lifecycle, unprivileged read access, service hardening, Nginx proxy and rollback behavior in that environment.
- Validate this implementation in the isolated Debian environment before wiring Live mode; keep the current demo provider usable and visibly labeled.
- Design authentication before any access beyond loopback and an operator-managed SSH tunnel.
