# NOVYRA Server project charter

## Purpose

Build an integrated, Debian-based server and infrastructure management platform. NOVYRA is intended to be a real operating platform, not a visual reskin of Debian. This charter preserves the historical direction while keeping unapproved implementation choices open.

## Established product direction

- Debian-based operating system and an eventual all-in-one installation ISO.
- Khmer and English language support and NOVYRA branding.
- Server and infrastructure management through a web Control Center.
- Modular services and integrations.
- File service based on SMB/Samba, with optional SFTP.
- Application management and Docker integration.
- System monitoring and backup.
- Security and networking management.
- Two supported deployment profiles: standalone LAN server and network gateway.
- A guided ISP router/ONT bridge or PPPoE passthrough assistant, only for documented and tested device integrations.

## Scope for the foundation milestone

Establish repository structure, architecture documentation, component boundaries, API and data direction, security model, installation strategy, network configuration strategy, and development/testing environment. Select a small, testable first implementation slice only after these foundations are reviewed.

## Out of scope for the foundation

Building a complete operating system, shipping an ISO, changing router settings, managing real firewall/network configuration, and claiming production readiness.

## Principles

Use mature upstream software where it fits; keep privileged operations narrow; default management access to trusted local interfaces; validate proposed changes; provide rollback for network changes; document decisions and distinguish proposals from approved choices.
