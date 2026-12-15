# NOVYRA Server QA and testing

## Status

The project has frontend tests, mocked backend tests, shell smoke tests, and static release-contract checks. Local source/build checks do not substitute for the mandatory isolated Debian installation and integration matrix. `v1.0.0-rc.1` release gates are not passed.

The current developer environment is Windows with Node.js 26.12.1, npm 11.20.0, Git Bash 5.3.20, and Vite 6.4.6. It was used for source changes, Git, frontend build/tests, and Bash syntax only. WSL lists stopped Ubuntu 2 and `docker-desktop` distributions; the Docker Engine API is unavailable. Neither provides an isolated Debian VM with a snapshot. No installation, Nginx/systemd configuration, service start, update, rollback, or real host inventory test was run on the DevPC.

## Permitted local checks and results

| Check | Result |
| --- | --- |
| `npm.cmd test` | PASS — 21 frontend and static release/security contract tests |
| `npm.cmd run typecheck` | PASS |
| `npm.cmd run build` | PASS — Vite production bundle |
| Git Bash `bash -n install.sh bootstrap.sh tests/installer-smoke.sh deploy/release-activate.sh` | PASS — syntax only; none of these scripts were executed |
| `git diff --check` | PASS |
| `tests/installer-smoke.sh` | DEFERRED — not run for this task because it executes the installer; deployment cases also require POSIX symlink support |
| Python backend and new release-manifest unit tests | DEFERRED — only Windows Store Python launchers are available; no usable interpreter or pytest |
| ShellCheck | DEFERRED — unavailable |
| Bootstrap preflight/package tests | DEFERRED — bootstrap was not run; no isolated Debian 13 amd64 VM with a snapshot is available |
| Nginx/systemd syntax and behavior | DEFERRED — Linux integration tools are not run on the DevPC |

The release contract tests inspect source/configuration statically. They do not execute release switching or simulate operating-system service behavior.

## Mandatory isolated Debian gate

Run installation and integration tests only in a disposable Debian VM or machine with a separate OS/filesystem, isolated network, and recoverable pre-test snapshot. Do not substitute Windows, WSL, Docker Desktop on the DevPC, or a production host. Record Debian release/architecture, Node/npm/Python, Nginx/systemd versions, snapshot identifier, commands, observed output, exit codes, and current/previous SHAs. Restore the snapshot after destructive cases.

| Scenario | Current result |
| --- | --- |
| Fresh install and reinstallation | DEFERRED |
| Frontend production build | PASS (local build); HTTP availability on Nginx DEFERRED |
| Python backend tests | DEFERRED |
| Backend systemd startup and recovery | DEFERRED |
| Nginx config, loopback listeners, reverse proxy, API connectivity | DEFERRED |
| Live inventory accuracy on Debian | DEFERRED |
| Demo mode behavior | PASS (mocked frontend tests) |
| Live mode response validation, errors, timeout, and no demo fallback | PASS (mocked frontend tests); real backend flow DEFERRED |
| System restart/recovery and bounded resource behavior | DEFERRED |
| Unified frontend/backend update | DEFERRED |
| Mocked activation/health-failure/automatic rollback suite | DEFERRED (not run because the installer must not be executed on this host; symlink-dependent cases require Linux) |
| Manual rollback and failure recovery | DEFERRED |
| Configuration and user-data preservation | DEFERRED (runtime integration); source paths are separate from release directories |
| Release permissions and integrity | DEFERRED for the new manifest implementation; source contract checks pass, but Python/Linux behavior was not executed |
| Debian 13 bootstrap, dependency candidate checks, and idempotence | DEFERRED — requires an isolated Debian 13 amd64 snapshot |
| Logs and journald retention | DEFERRED |
| Public/LAN network exposure scan | DEFERRED (static templates bind loopback) |
| Uninstall | N/A — no supported uninstall command |

## Required release QA

Before approving a release, run frontend tests/typecheck/build, backend tests and Python static checks, ShellCheck and shell syntax, installer/release regression tests, Nginx/systemd verification, dependency/source provenance checks, and the full Debian matrix. Resolve all release-blocking failures, document any deferred result with its exact blocker, and do not mark a gate passed based on source inspection alone.

The current installer-reliability task added focused manifest unit tests and updated the mocked installer harness, but neither was executed on the DevPC. Do not execute `bootstrap.sh`, `install.sh`, or the installer smoke harness outside the required isolated Debian environment.
