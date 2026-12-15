# NOVYRA Server QA and testing

## Status

The project has frontend tests, mocked backend tests, shell smoke tests, and static release-contract checks. Local source/build checks do not substitute for the mandatory isolated Debian installation and integration matrix. `v1.0.0-rc.1` release gates are not passed.

The current developer environment is Windows with Node.js 26.12.1, npm 11.20.0, Git Bash 5.3.20, and Vite 6.4.6. It was used for source changes, Git, frontend build/tests, Bash syntax, and a test-mode lock-isolation probe. WSL configuration is unavailable and the Docker Engine API is unreachable; neither provides an isolated Debian VM with a snapshot. No real installation, Nginx/systemd configuration, service start, update, rollback, or host inventory test was run on the DevPC.

## Permitted local checks and results

| Check | Result |
| --- | --- |
| `npm.cmd test` | PASS — 23 frontend and static release/security contract tests |
| `npm.cmd run typecheck` | PASS |
| `npm.cmd run build` | PASS — Vite production bundle |
| Git Bash Bash syntax checks | PASS — installer, bootstrap, smoke/release helpers, and new npm helper regression script |
| `git diff --check` | PASS |
| `tests/installer-smoke.sh` | DEFERRED (exit 77) — basic help/status and a real test-lock-isolation probe passed; full activation cases stopped at the POSIX symlink capability check |
| Python backend and new release-manifest unit tests | DEFERRED — only Windows Store Python launchers are available; no usable interpreter or pytest |
| ShellCheck | DEFERRED — unavailable |
| `tests/build-user-config.sh` with Debian npm 9.2.0 and real offline `npm ci` | DEFERRED — this workstation is Windows and has no isolated Debian 13 guest |
| Bootstrap preflight/package tests | DEFERRED — bootstrap was not run; no isolated Debian 13 amd64 VM with a snapshot is available |
| Nginx/systemd syntax and behavior | DEFERRED — Linux integration tools are not run on the DevPC |

`tests/build-user-config.sh` is a behavior-based npm regression test, intentionally guarded to Debian 13. It checks separate private npm config files, preserved `.npmrc`, filtered environment, build-user identity, exit-status propagation, concurrent temporary paths, test-root isolation, cleanup, and a real offline `npm ci` against an empty fixture. Run it only in the isolated Debian environment; when run as root, set `NOVYRA_TEST_BUILD_USER` to an unprivileged account to exercise the root-to-build-user path. Its result for the reported Debian 13 npm 9.2.0 environment is currently **DEFERRED** because no isolated Debian guest is available.

The release contract tests inspect source/configuration statically. The installer harness has behavior-based cases for first install, update, manifest/permission/symlink rejection, missing units, service and health failures, pointer-switch failure, recovery, signals, and rollback; those deployment cases did not execute on this Windows filesystem.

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
| Test-mode lock isolation | PASS — helper refused `/run/lock` before touching managed state |
| Mocked activation/health-failure/automatic rollback suite | DEFERRED (exit 77 at POSIX symlink probe; full cases require a symlink-capable isolated Debian environment) |
| Manual rollback and failure recovery | DEFERRED |
| Configuration and user-data preservation | DEFERRED (runtime integration); source paths are separate from release directories |
| Release permissions and integrity | DEFERRED for the new manifest implementation; source contract checks pass, but Python/Linux behavior was not executed |
| Debian 13 bootstrap, dependency candidate checks, and idempotence | DEFERRED — requires an isolated Debian 13 amd64 snapshot |
| Logs and journald retention | DEFERRED |
| Public/LAN network exposure scan | DEFERRED (static templates bind loopback) |
| Uninstall | N/A — no supported uninstall command |

## Required release QA

Before approving a release, run frontend tests/typecheck/build, backend tests and Python static checks, ShellCheck and shell syntax, installer/release regression tests, Nginx/systemd verification, dependency/source provenance checks, and the full Debian matrix. Resolve all release-blocking failures, document any deferred result with its exact blocker, and do not mark a gate passed based on source inspection alone.

The current release-activation task added focused manifest and mocked installer cases. Only the test-mode lock-isolation probe and non-deployment help/status checks ran on the DevPC; no installation, activation, update, Nginx/systemd operation, or rollback was performed there. Do not run the full smoke harness, `bootstrap.sh`, or real installer operations outside the required isolated Debian environment.
