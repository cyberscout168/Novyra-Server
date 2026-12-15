# Roadmap

## 0. Foundation (current)

Audit repository, preserve requirements, define boundaries and security model, record provisional technology evaluation, and establish development/testing conventions.

**Exit:** architecture reviewed; open decisions assigned; local checkout tracks the remote `main` history; CI and supported development environment are defined.

## 1. Read-only management slice

Prototype authenticated local access and a narrow read-only system inventory endpoint, with structured responses, audit/privacy review, packaging, and unit/integration tests. No privileged mutation in this slice.

## 2. Standalone service management

Evaluate file service and application adapters; define explicit desired/observed state, least privilege, upgrade behavior, backup and restore verification. Keep existing router as gateway.

## 3. Safe configuration operations

Add one low-risk validated operation and a generic operation/audit lifecycle. Design and test rollback contracts before network mutation.

## 4. Gateway lab prototype

In an isolated test topology, evaluate interface discovery, DHCP/PPPoE inputs, addressing, DHCP/DNS, routing, NAT, firewall, reachability verification, and rollback. No production readiness claim before failure testing.

## 5. Installer and distribution

Select ISO tooling and Debian release, build reproducibly, validate hardware and upgrade paths, complete Khmer/English localization, sign artifacts, and document recovery/support.

Milestone ordering is provisional and should be revised as decisions and prototypes provide evidence.
