# Architecture

## Status

Historical broad project proposal. The approved first backend slice is the narrower, read-only unprivileged service in [Backend architecture](BACKEND_ARCHITECTURE.md) and [API design](API_DESIGN.md). No backend is implemented.

## Proposed component boundaries

1. **Base OS and installer:** Debian packages, boot/install workflow, identity, storage setup, localization, and recovery.
2. **Control Center UI:** browser interface for authenticated operators; no direct privileged host access.
3. **Read-only inventory API (first backend slice):** versioned local API for typed host inventory reads only. Authentication and remote access are not part of the current contract; no mutation operations are provided.
4. **Privileged host agent (future proposal only):** not part of the initial read-only API. Revisit only if a separately approved feature needs privileged actions; it must never accept arbitrary shell commands or arbitrary file paths.
5. **Service adapters:** isolated integrations for systemd/APT, storage, Samba, OpenSSH, containers, monitoring, and backup. Add an adapter only when its lifecycle and failure behavior are defined.
6. **Network transaction manager:** stages and validates network changes, applies them with a timed rollback guard, and confirms only after management reachability is verified.
7. **State and audit store:** durable desired configuration, operation journal, and append-oriented audit records, with schema versions and migration policy.

## Interaction shape

For the initial read-only slice, the browser uses a same-origin Nginx path to a backend bound only to loopback. Typed routes call fixed read-only collectors; there is no privileged IPC or operation execution. Mutation workflows below remain future proposals and are not API v1 behavior.

```text
Browser UI -> loopback Nginx -> read-only API -> inventory service -> fixed OS readers
```

The initial backend technology and contract are recorded in ADR-0006 and the linked backend/API documents. Packaging and Debian support remain unverified.

## Future management API direction

- Use a versioned, local-only management API.
- Separate read-only inventory from mutation endpoints.
- Model mutations as validated operations with an actor, request ID, preconditions, result, and audit record.
- Return structured errors and operation status; never expose raw command output as an execution interface.
- Require explicit confirmation for disruptive actions such as network changes or router configuration.

## Deployment profiles

Standalone and gateway are explicit profiles with different service ownership. Gateway services must not be silently enabled on standalone installations. See [network gateway](NETWORK_GATEWAY.md).

## Candidate technology assessment (not finalized)

| Candidate | Advantages | Costs and risks | Current position |
| --- | --- | --- | --- |
| Debian + systemd + APT | Stable base, mature service/package lifecycle, broad hardware support | Release lifecycle and package integration need maintenance; distro-specific behavior | Strong platform proposal |
| React + TypeScript | Mature component ecosystem and type checking for a rich control UI | Build/dependency supply chain and long-term frontend maintenance | Candidate for UI prototype |
| Rust | Memory safety and static binaries can suit a narrow privileged agent | Hiring/learning cost; async and system integration complexity | Candidate, compare with Go/Python for prototype |
| Docker Engine | Familiar app packaging and broad ecosystem | Privileged daemon, image supply chain, storage/network complexity | Integrate as optional upstream service; isolate carefully |
| Samba | Mature SMB implementation and broad client support | Complex ACL/identity semantics and safe configuration reloads | Preferred SMB upstream candidate |
| OpenSSH/SFTP | Mature secure file transfer without separate SFTP daemon | Account/chroot/key lifecycle and compatibility work | Candidate for optional file transfer |
| nftables | Native modern Linux packet filter framework | Ruleset ownership, persistence, and recovery need careful design | Gateway proposal, not yet adopted |

Dependencies, exact versions, support lifecycle, licensing, upgrade path, and threat analysis must be reviewed in a decision record before adoption.

## Open architecture questions

- Single-host modular service versus a supervisor/agent split and its IPC mechanism.
- API authentication, local TLS/socket strategy, identity integration, and session lifecycle.
- State database choice, backup/restore semantics, and migrations.
- Which upstream network manager owns interfaces on supported Debian releases.
- ISO composition and image update/signing mechanism.
