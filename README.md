# NOVYRA Server

NOVYRA Server is a read-only server inventory Control Center prototype with a React/TypeScript frontend and a Python FastAPI backend. Khmer is the default UI language, with English translation data retained in the source.

## Release status

The project is **not release-ready**. `v1.0.0-rc.1` has not been published or approved. Frontend/backend installation, Nginx/systemd integration, real inventory collection, update, and rollback have not yet been validated on an isolated Debian VM. Do not install this software on a development workstation or production server. The installer and integration tests may be exercised only in a disposable Debian environment with a snapshot and isolated network.

## Current implementation

- Read-only Overview, System, Storage, Network, and Services views.
- Explicit Demo and Live modes. Demo values are fictional; Live mode consumes validated API v1 responses and never silently falls back to Demo.
- Seven read-only API endpoints under `/api/v1`; the backend binds to `127.0.0.1:8765`.
- Installer source for commit-addressed frontend/backend releases, integrity checks, health probes, automatic recovery, and manual rollback.
- Nginx and systemd templates bind the UI/API to loopback and use an unprivileged, sandboxed backend service.
- No router/gateway management, NAT, firewall mutation, public administration, arbitrary shell, service-control API, or configuration mutation.

The release mechanism is implemented but not proven in a Linux integration environment. Activation errors now identify the phase, exit status, source line, and a redacted command; installer output is captured in a protected persistent log. Python dependencies are version-ranged rather than hash-locked, and source commits are not verified against an approved signing key. The API has no authentication; keep it loopback-only and do not expose it to a network.

## Frontend development

Requires Node.js/npm compatible with [`package.json`](package.json). Run:

```sh
npm ci
npm run dev
```

Quality checks:

```sh
npm run typecheck
npm test
npm run build
```

`npm test` uses Node.js built-in TypeScript stripping and therefore requires Node.js 22.6 or newer. The installer accepts the production ranges declared in `package.json` (`^18`, `^20`, or `>=22`); the bootstrap is limited to Debian 13 (Trixie) amd64.

## Installation and operations

[`bootstrap.sh`](bootstrap.sh) is the one-command dependency bootstrap for Debian 13 (Trixie) amd64. It checks the original non-root build account and project runtime requirements, installs only missing Debian packages without changing package sources or removing packages, then invokes the installer with a clean environment. The lower-level installer itself does not install OS packages. Use either only inside the required disposable Debian test environment until the integration gate is passed. See [installation](docs/INSTALLATION.md), [service management](docs/SERVICE_MANAGEMENT.md), [updating](docs/UPDATING.md), [rollback](docs/ROLLBACK.md), and [troubleshooting](docs/TROUBLESHOOTING.md).

## Documentation

Start with the [documentation index](docs/README.md), [architecture](docs/ARCHITECTURE.md), [API contract](docs/API_DESIGN.md), and [security model](docs/SECURITY_MODEL.md). Current implementation and test evidence are tracked in [`report.md`](report.md) and [`TODO.md`](TODO.md). The [changelog](CHANGELOG.md) distinguishes implemented work from release approval.
