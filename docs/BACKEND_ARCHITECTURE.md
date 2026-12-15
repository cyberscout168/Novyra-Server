# NOVYRA Server read-only backend architecture

## Status

Approved target architecture for the first backend slice: a single unprivileged Python service exposing the versioned read-only API in [API design](API_DESIGN.md). This document specifies future work; no backend code, package, service, or Nginx proxy currently exists. The Task 03.5 isolated Debian installer validation is blocked, so deployment compatibility and service integration remain unverified and gate implementation/deployment.

## Technology decision

Use Python 3.11 or newer, FastAPI, and Pydantic v2 for the first API implementation. FastAPI provides typed HTTP routing, request/response validation and generated OpenAPI; Pydantic gives explicit schema validation at the process boundary; Python is a practical fit for read-only Linux inventory interfaces and Debian packaging. Keep the service modular and limited to inventory reads. This is a technology decision, not approval to add dependencies in this documentation task.

The supported Debian release, interpreter availability, exact compatible package versions, lockfile, ASGI server choice/configuration, and packaging must be verified and pinned in implementation work after the isolated Debian gate is completed. Do not install Python packages into the system interpreter; use a controlled virtual environment or reviewed Debian packaging. No version is claimed tested here.

## Modules and responsibilities

Proposed package layout:

```text
backend/
  app/main.py                 application composition and lifespan
  app/api/routes/             health, system, aggregate, and inventory routes
  app/schemas/                Pydantic v1 response and error schemas
  app/services/inventory.py   bounded aggregation and partial-result policy
  app/collectors/             system, CPU, memory, storage, network readers
  app/core/config.py          fixed local bind, budgets, and safe settings
  app/core/errors.py          stable public error mapping
  app/core/logging.py         structured, redacted diagnostics
```

Routes translate service results into schemas and HTTP status codes; they do not read host files directly. Collectors are narrow read-only functions over fixed OS interfaces and return typed values or a typed unavailable result. Aggregation applies per-collector and total deadlines. Schemas define the public contract; internal collector structures must not leak implementation details. Configuration owns deployment-safe constants and validated non-secret settings. Logging writes concise diagnostics to stdout/stderr for the future service manager and redacts request details and host-sensitive values.

No database, privileged agent, job system, or arbitrary subprocess layer is needed for this read-only slice. Do not add one without a separate decision and requirement.

## Request path and frontend boundary

```text
Khmer Control Center (browser)
  -> same-origin /api/v1 through Nginx on 127.0.0.1:8088
  -> future backend on 127.0.0.1 only
  -> typed route -> inventory service -> fixed read-only collectors
```

Nginx proxying is a future deployment change and must retain loopback-only exposure. The backend must not bind `0.0.0.0`, a LAN interface, or a public interface. Same-origin access avoids a broad CORS policy; do not enable permissive CORS. Remote use is limited to an operator-created SSH tunnel until a separate access-control design is approved. Loopback is not user authentication; local users and browser compromise remain in the trust model.

The browser validates/maps v1 responses into view models. Demo and Live data providers remain distinct; Live errors must not silently render fictional demo data. Current UI is demo-only and no API client exists.

## Configuration and logging boundary

Only bind address, port/socket target, collector budgets, and log level are runtime settings. The bind address is fixed to loopback by validated configuration; config cannot enable a public listener. No secrets are needed by this read-only service. Do not log request bodies, authorization material, environment dumps, full host paths, raw interface addresses, MAC addresses, or collector raw output. Logs use stable event/error codes and a request correlation ID. Public errors are sanitized separately from diagnostic logs.

Collectors do not accept paths, commands, interface names, or other selectors from HTTP input. Any OS paths used internally are fixed by reviewed code and allowlisted. Never use shell execution or `shell=True`; this API has no command execution facility.

## Runtime privilege model

Run as a dedicated unprivileged system account with no login shell, no supplementary administrative groups, and no Linux capabilities. It needs read access only to selected kernel/system inventory interfaces. It must not run as root, write system configuration, manage services, change routes/firewall, or access secret stores. If a required metric cannot be read unprivileged, return null/unavailable; do not broaden privilege to make a dashboard field appear populated.

Future service hardening should grant read-only access to only required `/proc` and `/sys` information, use a private writable runtime directory only if required, and deny unrelated writes/devices. Exact systemd sandbox directives and ownership require Debian VM validation and a separate deployment review; none are installed or configured by this task.

## Collection and failure behavior

Use bounded reads. Per-collector deadline is 2 seconds, aggregate request budget 5 seconds. A failed metric is null; a failed collector is marked unavailable. Return partial inventory when other resources are valid; return a sanitized timeout error when the whole request exceeds its budget. Unknown is never zero. Do not persist inventory or retain samples between requests in the initial slice.

## Deferred gates

- Complete Task 03.5 baseline in an isolated Debian VM with snapshot/network isolation; the latest recorded attempt had no compliant VM/engine and did not run the installer matrix.
- Verify target Debian, Python and package lifecycle, unprivileged read access, service hardening, Nginx proxy and rollback behavior in that environment.
- Implement and test the API contract before wiring Live mode; keep the current demo provider usable and visibly labeled.
- Design authentication before any access beyond loopback and an operator-managed SSH tunnel.
