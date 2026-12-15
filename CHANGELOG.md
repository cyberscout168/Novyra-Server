# Changelog

This changelog records repository changes. It does not imply that a release has been published or passed its release gates.

## Unreleased

### Added

- Integrated the Khmer-first Control Center with explicit Demo and Live modes and a validated read-only inventory API client.
- Added a FastAPI inventory backend with bounded, read-only system collectors.
- Added commit-addressed frontend/backend release staging, integrity checks, loopback Nginx/systemd templates, readiness checks, and automatic/manual rollback paths.
- Added a Debian 13 amd64 dependency bootstrap and complete release manifests with narrowly scoped virtual-environment symlink validation.
- Added frontend, backend-mock, installer-mock, and static release contract tests.
- Added operational guides for installation, service management, updates, rollback, and troubleshooting.

### Security and reliability

- Restricted API and UI listeners to loopback, bounded backend request concurrency/size/timeouts, and hardened the DynamicUser systemd unit.
- Sanitized pip's environment and fixed its package index to HTTPS PyPI.
- Fixed automatic release recovery so a maintenance-marker refresh failure does not prevent pointer restoration.
- Added phase-specific release activation diagnostics, isolated test-mode service/lock boundaries, staged systemd verification, persistent installer logs, and first-install/recovery failure coverage.
- Python dependencies are not hash-locked and signed source provenance is not configured. Debian integration, service behavior, and rollback remain unverified; this repository is not release-ready.

### Release status

- `v1.0.0-rc.1` has not been released. Its mandatory isolated Debian installation, update, health-failure, and rollback gates remain deferred.
