# NOVYRA Server

NOVYRA Server is a planned Debian-based platform for administering servers and infrastructure. Its historical direction includes a future all-in-one installation ISO, Khmer and English support, a web Control Center, modular services, file sharing, application deployment, monitoring, backups, and network management.

The repository now includes a **frontend-only Control Center prototype**. Khmer is the default interface language; the interface uses fictional sample data and does not connect to a server or perform privileged operations. The documents in [`docs/`](docs/README.md) describe the project boundaries, security posture, and milestones. Platform-wide technology choices remain proposals unless a decision record says otherwise.

## Deployment profiles

- **Standalone Server:** an existing router remains the Internet gateway; NOVYRA provides LAN services such as file sharing, applications, monitoring, and backups.
- **Network Gateway:** NOVYRA may provide WAN/LAN configuration, DHCP, DNS, routing, NAT, firewall management, and network monitoring after explicit setup and safe recovery controls.

The ISP router assistant is a future guided workflow. It must explain router and bridge modes, operate only with documented device-specific integrations, never infer ISP credentials or VLAN IDs, require confirmation before changes, and include a recovery plan.

## Current status

The prototype includes Khmer-localized Overview, System inventory, Storage, Network interfaces, and Services pages. Every view is read only; sample values are identified in the interface. There is no backend/API connection.

### Run locally

Requires Node.js and npm.

```sh
npm install
npm run dev
```

Check types and create a production build:

```sh
npm run typecheck
npm run build
```

See [`docs/UI_DESIGN.md`](docs/UI_DESIGN.md), [`docs/API_DESIGN.md`](docs/API_DESIGN.md), [`TODO.md`](TODO.md), and [`report.md`](report.md) for implementation details and limitations.

The interface currently starts in Khmer. Localization keys and terminology conventions are documented in [`docs/LOCALIZATION.md`](docs/LOCALIZATION.md).

### Deploy the frontend prototype

On a Debian-compatible server with Git, a supported Node.js/npm version, Nginx, and systemd installed:

```sh
sudo ./install.sh install
sudo ./install.sh status
```

The production site binds to `127.0.0.1:8088`; use an SSH tunnel for remote viewing. Updates use `sudo ./install.sh update`, and the previous release can be restored with `sudo ./install.sh rollback`. The installer does not install OS packages or expose a public management API. Read [installation](docs/INSTALLATION.md) before deploying.

## Contributing

Read [the project charter](docs/PROJECT_CHARTER.md), [architecture](docs/ARCHITECTURE.md), and [security model](docs/SECURITY.md) before proposing implementation. Avoid committing secrets, and include validation and rollback plans for privileged or network-affecting changes.
