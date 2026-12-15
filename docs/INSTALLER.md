# Installation strategy

## Direction

The historical requirement is an eventual all-in-one Debian-based ISO with Khmer and English support. The installer, image composition, package set, and update mechanism are not yet selected.

The current `install.sh` is an application deployment helper, not an OS installer. It stages the React frontend and Python API together under one commit-addressed release. The release helper validates the staged manifest, permissions, service unit, and Nginx configuration; enters maintenance; atomically switches the shared pointer; reloads systemd; restarts the canonical `novyra-backend.service`; and polls the direct backend health contract for up to 30 seconds before reloading Nginx and removing maintenance. A timeout records sanitized systemd state/properties, service status, recent journal entries, port 8765 socket state, and a final health schema/status classification; response bodies and service environment are not logged. It performs final frontend/proxy health checks. On failure it preserves the original exit status, restores both pointers and service state, and keeps maintenance active if recovery is not verified. A failed first install has no fabricated previous pointer: it stops the backend, leaves the installation guarded, and removes only newly created service/Nginx configuration before validating and reloading Nginx.

Installer output is appended to `/var/log/novyra/installer.log` with mode `0600` and phase/timestamp records. Release diagnostics use `[NOVYRA release] ERROR (phase=<phase>): ...` and include an exit code, source line, and redacted command. Test mode confines managed paths and both lock directories to `NOVYRA_TEST_ROOT`, and refuses to run unless Nginx, systemd, systemd-analyze, curl, journalctl, and ss resolve to non-symlink mocks in that root. These safeguards do not replace isolated Debian validation.

The bootstrap targets Debian 13 (Trixie) amd64, Python 3.11+, and the Node.js ranges declared by `package.json` (`^18`, `^20`, or `>=22`). The helper and real service/recovery behavior have not yet passed isolated Debian validation.

Installer Git, npm, and Python commands run with a filtered environment. For install/update builds, npm receives distinct empty user and global config files in a unique temporary directory. When the installer runs as root, the directory remains root-owned and non-writable (`0711`) while the config files are build-user-owned (`0600`); in non-root/test contexts the directory is private (`0700`). This avoids npm versions that reject the same config path being loaded as both user and global configuration. The build account's existing `.npmrc` is not overwritten; the temporary files are removed by installer cleanup on success or failure. Test-mode configuration is kept under `NOVYRA_TEST_ROOT`. `tests/build-user-config.sh` exercises the build-user environment and an offline empty-package `npm ci`; run it only in an isolated Debian 13 amd64 environment. When run as root, set `NOVYRA_TEST_BUILD_USER` to an unprivileged account to test the privilege-drop path.

## Foundation approach

- Begin with documented installation on a supported Debian base and a reproducible development/lab environment.
- Preserve Debian conventions and make component installation/removal explicit.
- Separate the standalone-server and gateway choices during setup; standalone is the conservative initial profile.
- Ask for only necessary configuration, validate it before application, and explain network impact.
- Keep management access local/trusted until an administrator explicitly configures access.
- Provide a recovery path for failed installation and network setup. Do not claim atomic rollback for steps that cannot be reversed.
- Support Khmer and English through externalized UI and installer strings; test both language paths and fonts before ISO milestone.
- Plan signed artifacts, checksums, update provenance, supported hardware/release matrix, and upgrade migration before distribution.

## Decisions needed

Debian release target, installer framework, image build toolchain, firmware/non-free driver policy, disk encryption options, offline installation behavior, update channels, and supported upgrade path.
