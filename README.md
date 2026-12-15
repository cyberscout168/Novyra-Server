# NOVYRA Server

NOVYRA Server is a planned Debian-based platform for administering servers and infrastructure. Its historical direction includes a future all-in-one installation ISO, Khmer and English support, a web Control Center, modular services, file sharing, application deployment, monitoring, backups, and network management.

This repository is at the project foundation stage. The documents in [`docs/`](docs/README.md) describe the proposed boundaries, security posture, and milestones. They distinguish established product requirements from technical proposals that still need validation. No appliance image or production management service is implemented yet.

## Deployment profiles

- **Standalone Server:** an existing router remains the Internet gateway; NOVYRA provides LAN services such as file sharing, applications, monitoring, and backups.
- **Network Gateway:** NOVYRA may provide WAN/LAN configuration, DHCP, DNS, routing, NAT, firewall management, and network monitoring after explicit setup and safe recovery controls.

The ISP router assistant is a future guided workflow. It must explain router and bridge modes, operate only with documented device-specific integrations, never infer ISP credentials or VLAN IDs, require confirmation before changes, and include a recovery plan.

## Current status

See [`TODO.md`](TODO.md), [`report.md`](report.md), and the project documents under [`docs/`](docs/README.md). Stack choices remain proposals pending a focused evaluation and decision record.

## Contributing

Read [the project charter](docs/PROJECT_CHARTER.md), [architecture](docs/ARCHITECTURE.md), and [security model](docs/SECURITY.md) before proposing implementation. Avoid committing secrets, and include validation and rollback plans for privileged or network-affecting changes.
