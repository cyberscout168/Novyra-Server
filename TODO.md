# TODO

## Foundation in progress

- [x] Audit the available workspace and remote repository baseline.
- [x] Recover the remote `main` checkout and verify the original commit and README.
- [x] Record historical requirements and proposed architecture boundaries.
- [x] Review the documents for consistency; implementation choices remain provisional.
- [x] Approve the read-only backend technology direction and versioned API contract (Task 03.6); exact runtime packages/deployment remain gated by Debian validation.
- [ ] Define an initial development environment and CI checks.
- [x] Select and implement the first narrow vertical slice: read-only system inventory API (Task 03.7).

## Control Center prototype

- [x] Build responsive, hash-navigated UI for Overview, System inventory, Storage, Network, and Services.
- [x] Keep fictional sample data separate and typed; expose no server mutation controls.
- [x] Document UI design, frontend/API boundary, and prototype-only technology choice.
- [x] Localize the full Control Center UI with Khmer as the default language and a typed English locale dictionary for future use.
- [x] Run type checking and production build.
- [x] Implement a typed read-only backend API using the approved contract; Demo/Live frontend integration remains separate.
- [x] Integrate the Khmer-first Control Center with explicit Demo and Live modes and validated API v1 inventory responses.
- [ ] Validate real frontend/backend communication through a same-origin loopback proxy in the isolated Debian environment; proxy configuration is not yet available.
- [ ] Run backend mocked unit tests and static Python checks when a Python 3.11+ development interpreter is available; the Python launch aliases here cannot start and pytest is absent.

## Later milestones

- [x] Add a frontend-only Debian deployment helper with retained releases and explicit rollback.
- [ ] Run the full mocked installer integration suite and ShellCheck on a Debian CI/VM host; this Windows workspace cannot create the required POSIX symlinks.
- [ ] Run the Task 03.2 installer baseline matrix in an isolated Debian VM with a snapshot and isolated network; Task 03.5 was blocked because no compliant Debian VM/disposable machine, usable engine, or recoverable snapshot was available.
- [ ] Verify the selected Python/FastAPI/Pydantic versions, unprivileged collector access, Nginx proxy, systemd hardening, and rollback on the validated Debian target before backend deployment.

- [x] Implement read-only inventory collectors with an explicit unprivileged boundary; Debian runtime validation remains blocked.
- [ ] Define configuration validation, audit events, and rollback contracts.
- [ ] Prototype standalone-server installation and management access hardening.
- [ ] Evaluate gateway setup in an isolated lab, including failure recovery.
- [ ] Evaluate all-in-one ISO and Khmer/English localization workflow, including browser review on desktop and mobile.

## Phase 7–9 release execution

- [x] Task 03.10 source implementation: coordinated commit-addressed frontend/backend releases, staged manifest validation, shared activation pointer, maintenance guard, readiness checks, automatic recovery, and manual rollback.
- [x] Task 03.10 mocked/static regression coverage and operator update/rollback guidance added; source-level checks passed on the DevPC.
- [ ] Task 03.10 full mocked installer activation/rollback run: DEFERRED because Git Bash on this Windows filesystem cannot create/read POSIX symlinks (smoke suite exits 77 before deployment cases).
- [ ] Task 03.10 real install, update, health-failure recovery, and manual rollback on isolated Debian with snapshot/network isolation: DEFERRED; no compliant Debian environment is available.
- [x] Task 03.11 source security/reliability audit, confirmed recovery fix, bounded API/proxy requests, pip environment isolation, service hardening, regression coverage, and residual-risk documentation.
- [ ] Task 03.11 production supply-chain gate: approve a trusted source-signing key and generate/verify a reproducible Python dependency lock with artifact hashes; current repository has no authorized trust key or lock.
- [ ] Task 03.11 run Python, Nginx, systemd, and real network-exposure checks in isolated Debian; no compliant target is available.
- [x] Task 03.12 update README/changelog, architecture/API/installation/operations/security/testing guidance, and add troubleshooting/service-management guides.
- [x] Task 03.12 run available frontend, static release-contract, shell syntax, and whitespace checks; record exact outcomes and deferred cases in `report.md`.
- [ ] Task 03.12 complete Python, ShellCheck, installer symlink-dependent, and isolated Debian end-to-end checks; blockers are recorded in `report.md`.
- [x] Push the task commits on the authorized `main` branch and verify remote HEAD at `a8eb35624808fd803c9e834738b254eb4a811218`.
- [x] Task commits: 03.10 `4f1eb48edae31752c5df072ceff9d25ef2631b55`; 03.11 `12679ead2d33caf1025b68857c36cf59941d1780`; 03.12 `a8eb35624808fd803c9e834738b254eb4a811218`.
- [ ] `v1.0.0-rc.1` release gates: NOT PASSED while mandatory Debian integration and rollback validation remain deferred.

## Installer reliability and automated preflight

- [x] Add a Debian 13 (Trixie) amd64 bootstrap that preserves the original non-root build account, validates runtime candidates, installs only missing packages with APT removals disabled, and filters the privileged installer environment.
- [x] Replace release symlink rejection and permission-mode false positives with a complete metadata manifest; allow only contained relative symlinks under `.venv`, and reject unsafe links, hard links, special files, and unmanifested content.
- [x] Preserve rollback compatibility for prior unified releases using the earlier SHA-256 text manifest, while enforcing the earlier no-symlink rule.
- [x] Add focused Python manifest failure-path tests, update the mocked installer harness, and document bootstrap/release behavior and limits.
- [x] Run available Node release-contract tests, Git Bash syntax checks, and whitespace validation; see the latest Installer Reliability entry in `report.md`.
- [ ] Execute the Python manifest tests and installer failure-path harness in isolated Debian 13 amd64 with a recoverable snapshot.
- [ ] Run bootstrap package preflight, missing-package install, idempotence, and failure cases in isolated Debian 13 amd64; no bootstrap or installer was run on the DevPC.
- [ ] Complete Debian Nginx/systemd/API, update, and automatic/manual rollback validation; release gates remain NOT PASSED.

## Release activation and recovery engineering fix

- [x] Add phase, exit-status, line, and redacted-command diagnostics to the release helper; preserve the original failure status through automatic recovery and signal handling.
- [x] Validate release integrity/permissions, systemd unit files, and Nginx configuration before switching; retain the shared pointer and maintenance guard through verified activation/recovery.
- [x] Add persistent protected installer logs, explicit first-install recovery without a fake previous pointer, Nginx config restoration, and strict test-mode path/service/lock isolation.
- [x] Add behavior-based installer cases for activation failures, rollback/recovery, interruptions, lock isolation, and `.venv/lib64` directory/symlink forms.
- [x] Run available frontend tests/typecheck/build, shell syntax, diff checks, and the isolated lock-path probe; see the latest activation-fix entry in `report.md`.
- [ ] Run the full mocked installer activation/rollback cases in an isolated Debian environment; Windows Git Bash exited 77 at the required POSIX symlink capability probe.
- [ ] Run Python backend/manifest tests and ShellCheck; no usable Python/pytest or ShellCheck is installed on this workstation.
- [ ] Run Debian 13 install/update/recovery integration tests with an isolated filesystem/network and snapshot; WSL/Docker do not provide a usable Debian guest here.
- [ ] Identify the exact failed command from the reported VM incident if its original installer log can be recovered; the log was not saved, so current state alone is inconclusive.

## npm configuration collision follow-up

- [x] Confirm the npm 9.2.0 failure cause: production build commands assigned `/dev/null` to both user and global npm configuration.
- [x] Use distinct per-run empty config files with safe ownership/modes, preserve the build account's `.npmrc`, clean up exact paths on installer exit, and keep test-mode files under `NOVYRA_TEST_ROOT`.
- [x] Add a Debian 13-only behavior test that checks config use, permissions, environment filtering, `.npmrc` preservation, concurrency, exit status, test-mode isolation, cleanup, and a real offline fixture `npm ci`.
- [x] Run available Node tests, TypeScript typecheck, frontend production build, Bash syntax checks, and `git diff --check`; see the latest npm incident entry in `report.md`.
- [ ] Run `tests/build-user-config.sh` with Debian 13/npm 9.2.0 in an isolated disposable environment; no such environment is available, and real `npm ci` was not run on the DevPC.
- [ ] Re-run full installer activation/recovery and end-to-end tests only inside the isolated Debian environment; do not claim release readiness while these gates are deferred.

## Backend startup / readiness incident

- [x] Source-audit the service template, Python entrypoint/package layout, fixed bind address/port, health response contract, activation order, and first-install cleanup path.
- [x] Replace the one-shot immediate backend probe with bounded readiness polling and failure diagnostics; maintain strict HTTP/schema validation and sanitize diagnostic output.
- [x] Reload Nginx after failed first-install cleanup removes a newly created site; verify source path removes only newly created backend enablement/unit and leaves maintenance with no release pointers.
- [x] Add mocked regression scenarios for transient readiness, invalid health schema, timeout diagnostics, and first-install service/Nginx cleanup.
- [ ] Run the modified installer/release smoke harness only in isolated Debian 13; explicitly prohibited on DevPC.
- [ ] Obtain actual VM `systemctl cat/show/status novyra-backend.service`, recent journal, `ss` port 8765, and sanitized installer log to confirm why the observed backend failed to bind.
- [ ] Verify fresh install, upgrade, activation, rollback, first-install recovery, and Nginx/systemd state in an isolated Debian snapshot; release gates remain NOT PASSED.
