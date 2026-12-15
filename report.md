# NOVYRA Server — Task 03.2 delivery report

## Repository and history

- Repository: `cyberscout168/Novyra-Server`, branch `main`.
- Starting commit: `a91875e79c4e7b0a2f6a6dc2142621025cc59b98` (`docs: record Control Center delivery status`).
- Existing commit history was preserved; this task adds ordinary commits on top of `main` and uses no history rewrite.
- Original project README was updated in place; its project overview and earlier UI documentation links remain present.

## Changes

- Added `install.sh` with install, fast-forward update, rollback, status, and help commands.
- Added dedicated loopback-only Nginx site template at `deploy/nginx/novyra-server.conf`.
- Added mock smoke suite at `tests/installer-smoke.sh`.
- Added operator guides: `docs/INSTALLATION.md`, `docs/UPDATING.md`, and `docs/ROLLBACK.md`.
- Updated `README.md`, `TODO.md`, `docs/README.md`, `docs/INSTALLER.md`, and `docs/DECISIONS.md` to describe the current frontend deployment scope and provisional technology status.
- Declared the existing Vite-compatible Node engine range in `package.json` and synchronized `package-lock.json`.
- The installer deploys the existing static frontend only. It does not configure a router, firewall, public listener, TLS, or backend. It does not install OS packages automatically.

## Consistency and safety review

- The implemented deployment is a static UI served by Nginx. Backend, database, API, and gateway designs remain future/provisional choices.
- Nginx binds to `127.0.0.1:8088` by default. Remote viewing is documented via an SSH tunnel; no automatic ISP router configuration or WAN exposure is attempted.
- Bridge mode, routing, NAT, and port forwarding remain separate networking concepts and are not implemented by this task.
- Updates reject dirty repositories and non-fast-forward history. Builds and Nginx syntax checks happen before release activation.
- Release directories are retained. The current and previous release links are restored if the Nginx service action fails; a manual rollback command is documented.
- Production release storage is root-owned and rejects group/world-writable permissions; the unprivileged build account writes to the checkout, not the release store.
- Existing dedicated Nginx paths with unexpected content are not overwritten. No real host, router, firewall, or system service was changed during this task.

## Validation

- `bash -n install.sh`: passed using Git Bash 5.3.20.
- `bash -n tests/installer-smoke.sh`: passed using Git Bash 5.3.20.
- Installer help, invalid-command exit handling, and status on an uninstalled test root: passed in the mock suite.
- The full mock deployment suite was skipped (exit 77) because this Windows Git Bash filesystem cannot create and read POSIX symlinks reliably. Deployment, update, rollback, and reload-failure scenarios therefore remain unverified on this host.
- ShellCheck is unavailable in this environment. No Debian host integration run was performed.
- `git diff --check`: passed. Credential-pattern scan found no populated password, token, secret, or private-key assignments in the reviewed project source/docs. Markdown links in the touched docs were checked against repository paths; external links were not fetched.

## Git delivery

- Intended implementation commit: `feat(installer): add NOVYRA Server install and update workflow`.
- Implementation commit hash: `da8427a687684b7a6b6da52c71eeed76d4aad0e7`.
- Push status: implementation commit pushed to `origin/main` without force; GitHub confirmed the branch update from `a91875e` to `da8427a`.

## Remaining blockers and next task

- Run `tests/installer-smoke.sh` on Debian or another Linux filesystem with POSIX symlink support, then perform a staging-host review of Nginx and systemd behavior before production use.
- Recommended next task: add a disposable Debian CI job that runs ShellCheck and the full mock installer suite, then document its results. Keep deployment loopback-only until a separately reviewed TLS and access-control design is approved.

---

# NOVYRA Server — Task 03.3 audit and validation status

## Repository state

- Starting branch: `main`.
- Starting commit: `e4557fa357e647703dc64f2dac09668527e1fa4a` (`docs: record installer task validation and delivery`).
- `origin/main` matched the starting commit after `git fetch origin`.
- History includes the Task 03.2 implementation commit `da8427a687684b7a6b6da52c71eeed76d4aad0e7` and prior project commits. The working tree was clean before this report update.
- Task 03.2 installer, Nginx template, smoke tests, frontend docs, and React/TypeScript sources are present.

## Task 03.2 implementation audit

| Area | Finding |
| --- | --- |
| Commands | `install`, `update`, `rollback`, `status`, and `help` are implemented. |
| Platform/dependencies | Debian and `ID_LIKE=debian` are accepted. Git, Node/npm, Nginx, systemd, and supporting commands are checked; packages are not installed automatically. |
| Repository safety | Origin is restricted to the NOVYRA GitHub URL forms, branch must be `main`, and staged, modified, or untracked files reject updates. |
| Update history | Fetches `origin/main`, requires the local commit to be an ancestor, and uses `git merge --ff-only`; no reset or cleanup is used. |
| Build/release | Runs `npm ci`, typecheck, and production build as the build account; verifies `dist/index.html`, rejects symlinks in build output, stages commit-marked releases, and keeps old releases. |
| Activation/rollback | Uses relative `current` and `previous` symlinks with atomic replacement. Build and Nginx config failures occur before activation. Nginx reload/start failure restores the prior links. Manual rollback validates release markers and Nginx config. |
| Nginx | Dedicated config binds to `127.0.0.1:8088`; existing conflicting NOVYRA config is refused; `nginx -t` runs before activation. No backend proxy exists yet. |
| Ownership | Checkout is writable by the unprivileged build account. Production release storage must be root-owned and not group/world-writable; staged release contents are copied by the privileged installer. |
| Health verification | There is no HTTP readiness check after activation. Task 03.2 had no backend, so this is a concrete missing capability for coordinated backend deployment, not evidence of a currently failing frontend flow. |

## Isolated Debian environment blocker

- WSL access was denied by the host (`Wsl/E_ACCESSDENIED`).
- Docker Desktop CLI is installed, but no Docker Engine is reachable (`docker_engine` pipe is absent).
- VirtualBox and QEMU executables were not found. No isolated Debian VM or disposable Debian test machine is available to this session.
- The DevPC was not used for installation, system deployment, Nginx/systemd configuration, or privileged integration testing.
- Per Task 03.3's prerequisite, installer expansion and backend deployment integration are deferred until the existing installer can first be exercised in the required isolated Debian environment. No backend, API, systemd unit, Nginx proxy, or Live UI mode has been implemented in this pass.

## Static validation actually run

- `bash -n install.sh`: passed with Git Bash 5.3.20.
- `bash -n tests/installer-smoke.sh`: passed with Git Bash 5.3.20.
- `tests/installer-smoke.sh`: help, invalid-command handling, and uninstalled status checks passed; full deployment cases were skipped with exit 77 because this filesystem cannot create/read POSIX symlinks reliably. This is not a full-suite pass.
- `npm.cmd run typecheck`: passed.
- `npm.cmd run build`: passed with Vite 6.4.6.
- ShellCheck: unavailable.
- Python syntax or unit checks: not run because no usable Python interpreter is installed in this environment.
- Debian installation, real system inventory, Nginx proxy, systemd service, release switching, rollback, and failure recovery: not tested.

## Task 03.3 status and next step

This is an audit and static-validation checkpoint only. Backend/API/frontend integration and coordinated installer deployment remain unimplemented; no Task 03.3 feature commit or push was made. The next required step is to provide an isolated Debian VM or disposable Debian machine with a snapshot and isolated network, then run the Task 03.2 baseline matrix before extending deployment. After that gate passes, select and record the backend stack, implement read-only collectors/API and the explicit Demo/Live UI flow, then add coordinated deployment and rollback with health checks.

---

# NOVYRA Server — Task 03.4 Khmer localization report

## Repository and history

- Starting branch: `main`; starting local and remote commit: `e4557fa357e647703dc64f2dac09668527e1fa4a`.
- `git fetch origin` completed before editing; `origin/main` matched local `HEAD`.
- The pre-existing uncommitted Task 03.3 audit append in this report was inspected and retained. No unrelated user changes were overwritten.
- Debian integration remains deferred as required by Task 03.3 and Task 03.4. This change did not touch the installer, backend, Nginx, systemd, or host configuration.

## Localization architecture and coverage

- Added typed English (`en`) and Khmer (`km`) message dictionaries in `src/i18n.ts`. `km` is the default locale; `TranslationKey` comes from the English dictionary, and TypeScript requires the Khmer dictionary to define every key.
- Localized rendered labels through `t(key)` across the sidebar, mobile navigation, overview, inventory, storage, network, services, tables, metric cards, status pills, loading/empty/error states, charts, accessibility labels, and footer.
- Sample descriptions and uptime strings are resolved through the locale dictionary in `createDemoSnapshot(locale)`. Product/host identifiers, CPU models, Debian/Linux names, device/interface names, file systems, IP/MAC values, and common technical terms remain unchanged where they identify real concepts or sample identifiers.
- Updated the document language and title to Khmer. Added local Khmer font fallbacks without fetching third-party fonts.
- Added Khmer-specific line height, label sizing, wrapping, and mobile table behavior while retaining the dark/violet layout and existing page structure.
- Added the isolated Debian environment gate and Task 03.2 installer baseline matrix to `docs/TESTING_STRATEGY.md`. This is readiness documentation, not evidence that those tests ran.
- No language switcher is present yet. English messages are retained as the reference locale for a later selector.

## Files created or modified

- Created `src/i18n.ts` and `docs/LOCALIZATION.md`.
- Updated `src/app/App.tsx`, `src/pages.tsx`, `src/components/Ui.tsx`, `src/components/Charts.tsx`, and `src/data/demo.ts`.
- Updated `src/styles.css` and `index.html` for Khmer font fallback, spacing, language metadata, and title.
- Updated `README.md`, `TODO.md`, `docs/README.md`, `docs/UI_DESIGN.md`, `docs/TESTING_STRATEGY.md`, and this report.

## Validation actually performed

- `npm.cmd run typecheck`: passed.
- `npm.cmd run build`: passed with Vite 6.4.6; 35 modules transformed.
- TypeScript AST scan of JSX text found no remaining English prose in rendered components. Remaining Latin text is branding, host/device/service identifiers, units, and technical abbreviations such as `NOVYRA`, `GiB`, and `GPU`.
- Local Chrome preview was visually inspected at 390×844 and 1440×1000. All five routes rendered Khmer headings. At 390px, each route's document scroll width matched the viewport; the Services table scrolls within its own container. The mobile drawer opened and exposed a Khmer navigation label.
- Browser inspection confirms Khmer glyphs render on this workstation. It does not verify other operating systems or fonts.
- `git diff --check`: passed before staging.
- No frontend unit-test script is configured. No browser-console audit, automated accessibility test, or Debian integration test was run. ShellCheck/Python checks are not relevant to this frontend-only task.

## Remaining limitations and safety

- The English locale is a maintained message dictionary but is not selectable in the UI.
- Font rendering was reviewed only in the installed Chrome/Edge environment; systems without a Khmer font may use an OS fallback that differs.
- The task made no backend/API, installer, Nginx, systemd, firewall, network, or privileged changes. The DevPC was used only for source editing, Git operations, TypeScript/build checks, and a local browser preview. It was not an installation or integration target.
- Debian baseline installer validation remains deferred until an isolated Debian VM with snapshot and network isolation is available.

## Git delivery

- Localization implementation commit: `c4562b703b37aad62e40c1f74551e55bb5be7b67` (`feat(ui): localize NOVYRA Server Control Center in Khmer`).
- Push status: implementation commit pushed to `origin/main` without force and confirmed by GitHub; this final report update is committed and pushed in a following documentation commit.
- Recommended next task: provide the isolated Debian VM and complete the Task 03.2 installer baseline matrix before starting Task 03.5 or any backend/API work.

---

# NOVYRA Server — Task 03.6 backend architecture and API contract

## Repository and instruction review

- Starting branch: `main`; starting `HEAD` and `origin/main`: `9b251477f809a31b6137d121a9d7c37841d128ce`.
- The worktree was clean before changes. No `AGENTS.md` was found in the repository or searched parent locations.
- Reviewed this report, `TODO.md`, the existing frontend/API/architecture/security documentation, `src/types.ts`, `src/data/demo.ts`, and `src/app/App.tsx`.
- The frontend currently serves a fictional `DemoSnapshot` only. It has no API client, Live mode, or wire schemas. `ServiceStatus` is demo-only and is not part of the v1 contract.

## Task 03.5 validation dependency

- The available Task 03.5 record did not establish a compliant isolated Debian VM or disposable Debian machine with separate OS/filesystem/network and a recoverable snapshot. Environment readiness therefore failed and the installer test matrix did not run.
- No Debian installer, system integration, backend, API, Nginx proxy, or systemd test was performed for Task 03.6. The DevPC was used only for repository/documentation work and was not used as an installation or integration target.
- Debian release support, package versions, unprivileged inventory access, Nginx proxy behavior, service hardening, and installer rollback remain unresolved dependencies before backend implementation/deployment.

## Architecture and contract decisions

- Accepted Python 3.11+, FastAPI, and Pydantic v2 for the first read-only API architecture (ADR-0006). Exact versions, ASGI server configuration, packaging, and supported Debian release remain pending isolated Debian validation. No dependencies were installed or introduced.
- Defined modular routing, response schemas, bounded aggregation, fixed read-only collectors, configuration, errors, and redacted logging. Runtime is a dedicated unprivileged account, loopback-only, with no privileged agent, command execution, or mutation API.
- Specified `GET /api/v1/health`, `/system`, `/inventory`, and CPU, memory, storage, and network inventory endpoints. Defined typed JSON fields, units, nullability, collection status/timestamps, error envelope/codes, 2-second collector and 5-second request budgets, and v1 compatibility rules.
- Documented same-origin frontend mapping, byte-to-GiB conversion, explicit Demo/Live separation, unavailable/timeout behavior, and prohibition on silent demo fallback. Live mode itself is not implemented.
- Security contract excludes arbitrary commands/paths, shell execution, secrets, unnecessary private host data, public listeners, root requirements, and permissive CORS. Authentication for access beyond local/SSH-tunnel use remains a separate prerequisite.

## Files changed

- Added `docs/BACKEND_ARCHITECTURE.md` and `docs/SECURITY_MODEL.md`.
- Updated `docs/API_DESIGN.md`, `docs/ARCHITECTURE.md`, `docs/SECURITY.md`, `docs/DECISIONS.md`, `docs/README.md`, and `TODO.md`.
- Appended this Task 03.6 record to `report.md`.
- No application code, dependencies, installer, Nginx, systemd, firewall, or host configuration changed.

## Validation actually performed

- `git diff --check`: passed after documentation edits and again after the delivery-status update.
- Local Markdown link scan over changed documentation: no broken relative links found.
- Manual contract review: endpoint names and shared envelopes are consistent; nested inventory schemas reuse endpoint resource data shapes; measurements state units; unknown values remain nullable; frontend mappings reflect existing TypeScript/demo types.
- API implementation, Python checks, frontend checks, Debian validation, and integration tests were not run because this task changes documentation only and no backend exists. No implementation/test pass is claimed.
- PowerShell/Git emitted line-ending normalization warnings (LF may be converted to CRLF) for edited existing Markdown files; `git diff --check` reported no whitespace errors.

## Git delivery and remaining work

- Starting commit: `9b251477f809a31b6137d121a9d7c37841d128ce`.
- Documentation integration commit: `2a8d7d9f387e389f53df18ce8d7b378a8a7773fb` (`docs(architecture): define NOVYRA backend and API contract`).
- `git fetch origin` confirmed `origin/main` was still at the starting commit before delivery. The integration commit was a fast-forward and was pushed successfully to `origin/main`; GitHub reported `9b25147..2a8d7d9 main -> main`.
- The final report update records the confirmed commit and push status; its report-only commit is tracked separately in the final response.
- Remaining blocker: provide an isolated Debian VM with snapshot and network separation, then complete Task 03.5 installer baseline before implementation/deployment validation.
- Recommended next task: complete the isolated Debian readiness and Task 03.5 baseline matrix; after it passes, implement the API contract in a separate Task 03.7 while retaining explicit Demo/Live UI states.

---

# NOVYRA Server — Task 03.7 read-only inventory backend

## Repository and prerequisite status

- Starting branch: `main`; starting local and remote commit: `684c0b06fd79329349cab1d958add8b9ce587aa4`.
- The worktree was clean before implementation. No `AGENTS.md` was found in the repository or its searched parent location.
- Reviewed the latest report, `TODO.md`, backend architecture, API contract, and backend security model.
- Task 03.5's isolated Debian readiness gate remains blocked. No compliant Debian VM/disposable machine with a recoverable snapshot and isolated network is recorded as available. Work was limited to source implementation and mocked tests; no Linux integration, install, service start, or deployment was performed.

## Implementation

- Added a modular Python 3.11+, FastAPI, Pydantic v2 application under `backend/app/`, with typed v1 response/error models, structured redacted logs, safe error handlers, request IDs in headers/error metadata, no-store headers, and disabled OpenAPI/docs routes.
- Implemented all seven approved GET routes: health, system, aggregate inventory, CPU, memory, storage, and network.
- Added read-only collectors for hostname/OS/kernel/uptime, CPU identity/logical processors/load and two-sample utilization, `/proc/meminfo`, `/sys/block`, `/proc/self/mountinfo` plus `statvfs`, interface sysfs counters/state/MAC, IPv4 ioctls, and IPv6 `/proc/net/if_inet6`.
- Missing, malformed, permission-denied, unsupported, and timed-out fields become null/partial/unavailable values. Inventory input reads are fixed in code; request query parameters and declared GET bodies are rejected.
- Set the ASGI listener to fixed `127.0.0.1:8765`; no bind-address override, root privilege, shell/subprocess, mutation endpoint, service, Nginx proxy, or installer change was added.
- Added 2-second per-collector and 5-second aggregate deadlines, a five-worker cap, bounded input reads and collection sizes, Pydantic field/relationship validation, and sanitized public errors.
- Storage currently includes `/`, `/boot`, `/boot/efi`, and direct-child mounts under `/srv`, while omitting pseudo-filesystems and bind mounts. GPU/temperature/SMART/RAID/process/service/routing/DNS/Wi-Fi inventory is unsupported. Non-Linux collectors may return unavailable/partial data.

## Tests and validation actually performed

- Added mocked collector and API tests for success envelopes/routes, missing and malformed files, simulated permission errors, device/mount filtering, unavailable interfaces, schema-invalid values, sanitized errors, and collector/request timeouts.
- The unit tests were **not run**. `python --version` and `py -0p` could not start a usable interpreter; `pytest` and `ruff` are not installed. No Python package was installed on the DevPC. This is an environment limitation, not a passing test result.
- PowerShell parsed the JSON examples in `docs/API_DESIGN.md`; a source scan found all seven expected route declarations and no `subprocess`, `shell=True`, `os.system`, or `Popen` use in backend code.
- Local Markdown link scan found no broken relative links. `git diff --check` passed. A credential-pattern scan found no populated secret assignments in changed backend/docs files.
- The API process was not started. No real host collector run, Linux test, Debian integration test, frontend integration, installer change, or systemd/Nginx configuration was performed. The DevPC was not used as an installation or integration target.

## Files changed

- Added `pyproject.toml`, `backend/app/` modules, and mocked tests in `tests/backend/`.
- Updated `.gitignore`, `TODO.md`, `docs/API_DESIGN.md`, `docs/BACKEND_ARCHITECTURE.md`, `docs/SECURITY_MODEL.md`, `docs/ARCHITECTURE.md`, `docs/README.md`, and this report.
- No frontend source, installer, Nginx deployment, systemd service, firewall, router, or host configuration changed.

## Git delivery and remaining work

- Starting commit: `684c0b06fd79329349cab1d958add8b9ce587aa4`.
- Feature commit: `0365e0683db7f59c24e1e89348fc7be28b68db77` (`feat(backend): implement read-only Linux system inventory API`).
- `git fetch origin` confirmed `origin/main` was still at the starting commit before push. The feature commit was a fast-forward and pushed successfully; GitHub reported `684c0b0..0365e06 main -> main`.
- This report status update is committed separately after the feature commit so the report records the confirmed SHA and push result.
- Blockers: mocked tests still need execution in a Python 3.11+ development environment; real collectors and runtime permissions need validation only in the required isolated Debian environment after the Task 03.5 gate.
- Recommended next task: provide the isolated Debian VM and complete the Task 03.5 installer baseline, then run the backend integration matrix there. Proceed to frontend Demo/Live integration only after those checks and contract behavior are confirmed.

---

# NOVYRA Server — Task 03.8 frontend Demo/Live integration

## Repository and prerequisites

- Starting branch: `main`; starting commit: `997de53147ea3fff9b5197b63fc8542ece4856b8` (same as the local `origin/main` tracking ref at task start).
- Reviewed the latest report, `TODO.md`, frontend source, `docs/API_DESIGN.md`, and Task 03.7 backend schemas and routes. No `AGENTS.md` was present in the repository/workspace locations inspected.
- Task 03.5 remains blocked: no compliant isolated Debian VM, isolated network, or recoverable snapshot is available. Work was limited to frontend source, documentation, and mocked API/controller tests. No backend process, installation, Nginx proxy, or real integration test was run. The DevPC was not used as an installation or integration testing target.

## Implementation

- Added a typed client for the approved `GET /api/v1/inventory` aggregate endpoint. It validates the v1 envelope, collection statuses, timestamps, nullable fields, enums, numerical bounds, network address shape, and collection limits; it ignores additive unknown properties for v1 compatibility. Requests use `Accept: application/json`, `no-store`, a six-second abort deadline, and explicit network/timeout/invalid-response errors.
- Added a mapping layer for system, CPU, memory, storage devices/filesystems, and network interfaces. Byte values convert to GiB or readable counters. Unsupported CPU history, GPU inventory, memory pressure, and service status remain unavailable in Live mode.
- Added a dashboard state controller for the default Demo mode, explicit Live mode, mode switching, cancellation of stale requests, manual refresh, partial/unavailable responses, stale-live refresh errors, and last successful collection timestamp. Failed Live requests never substitute demo data. A failed refresh may retain the last successful Live snapshot and displays a stale-data warning.
- Updated all dashboard pages to accept nullable inventory values. Live pages do not show the sample CPU chart, sample services, or demo GPU. Khmer remains the default locale, including new mode, connection, timeout, retry, partial, stale, and unavailable strings. The existing dark/violet design was retained and extended for mode, alert, and refresh controls.
- The frontend uses same-origin `/api/v1/inventory`. A same-origin reverse proxy to the backend's loopback listener is still required; this task did not configure Nginx or deployment.

## Files changed

- Updated `src/types.ts`, `src/data/demo.ts`, `src/i18n.ts`, `src/pages.tsx`, `src/app/App.tsx`, and `src/styles.css`.
- Added `src/api/client.ts`, `src/api/mapInventory.ts`, `src/data/dashboard-controller.ts`, and `tests/frontend/live-mode.test.ts`.
- Updated `package.json`, `docs/UI_DESIGN.md`, `docs/API_DESIGN.md`, `TODO.md`, and this report.
- No backend, installer, Nginx, systemd, firewall, router, or host configuration was changed.

## Validation actually performed

- `npm.cmd run typecheck`: passed.
- `npm.cmd test`: passed, 13 assertions/subtests covering Demo mode, successful Live mapping, unavailable and timeout errors, malformed API responses, API fetch success/network/deadline handling, partial nullable data, refresh, and switching modes. Tests use mocked responses; no real backend was contacted.
- `npm.cmd run build`: passed; Vite generated the production bundle.
- Visual inspection was not performed. No browser session or Debian UI environment was used. Real frontend/backend integration remains deferred.
- No backend tests, Debian tests, installer tests, or ShellCheck results are claimed by this task.

## Git delivery and remaining work

- Starting commit: `997de53147ea3fff9b5197b63fc8542ece4856b8`.
- Feature commit: `7ddfd82b1be975ca854ef04583b4f1c46c981b30` (`feat(ui): integrate Control Center with live backend API`).
- Push status: not pushed. `git fetch origin` was blocked because `.git/FETCH_HEAD` is read-only. Although the existing `origin/main` tracking ref still equals the starting commit, it may be stale, so remote history could not be safely verified and no push was attempted.
- Final report update commit: recorded after the feature commit; its SHA is reported in the delivery response.
- Remaining blockers: complete Task 03.5 in an isolated Debian environment, configure and validate the same-origin `/api/` proxy in that authorized environment, and perform real frontend/backend and visual validation there. Backend mocked Python tests are also still pending a usable Python 3.11+ development environment.
- Recommended next task: provision the isolated Debian VM and complete the Task 03.5 installer baseline, then validate the loopback proxy and Task 03.8 Live UI against the backend in that environment before starting Task 03.9.

---

# NOVYRA Server — Task 03.10 unified release implementation

## Repository baseline and preserved work

- The authorized branch is `main`; `origin/main` was fetched and verified at `997de53147ea3fff9b5197b63fc8542ece4856b8`. Local `HEAD` was `5c0c8bc8f7c1c89e03158ece17cc76870392dc9d`, two commits ahead of that remote, with release-related work already uncommitted. Those local commits and user changes were preserved.
- No `AGENTS.md` was found in the repository or its parent tree.
- Reviewed the latest project report and TODO, Git history and remote, installer, frontend API client, backend routes/configuration/logging, API contract, Nginx template, systemd unit, and operational/security documentation.

## Implementation

- Added the unified release activation helper and systemd backend unit. One full commit SHA names the staged release containing both built frontend assets and backend runtime/source; Nginx and systemd consume the same `current` pointer.
- Installer builds before activation, validates a release marker and SHA-256 manifest, rejects release symlinks, enforces ownership/readability/traversal and non-writable permissions, and retains release directories. Persistent service configuration and state stay outside release directories.
- Activation serializes operations, uses a maintenance guard while switching the single release pointer and restarting the service, and verifies release integrity/permissions, systemd/backend health, Nginx/frontend readiness, and the proxied API. Failures attempt to restore both release pointers and prior service state; the manual rollback command uses the same validated activation path.
- Added the loopback-only `/api/` Nginx proxy and defensive response headers while retaining local-only listeners. Updated install, update, and rollback operator documentation, including the legacy frontend-only recovery case.
- Hardened temporary maintenance-file creation and refused unsafe base/lock paths and release-tree symlinks.
- Added mocked restart, API health, and Nginx reload failure scenarios plus static release contract checks. Real activation tests remain gated on a Linux filesystem.

## Validation and limitations

| Check | Result |
| --- | --- |
| `npm.cmd test` | PASS — 18 tests, including frontend mode behavior and static release-contract checks |
| `npm.cmd run typecheck` | PASS |
| `npm.cmd run build` | PASS — Vite production build |
| Git Bash 5.3.20 `bash -n` on installer, smoke test, and release helper | PASS |
| `git diff --check` | PASS |
| `tests/installer-smoke.sh` | DEFERRED — initial help/invalid-command/uninstalled-status checks passed; script exited 77 before symlink-dependent deployment cases |
| Full mocked install/update/activation/rollback suite | DEFERRED — Git Bash on the Windows filesystem could not create/read POSIX symlinks |
| Python backend unit/syntax/static checks | DEFERRED — no usable Python interpreter/pytest/ShellCheck was available in this workspace |
| Debian install, Nginx/systemd integration, health failure recovery, manual rollback | DEFERRED — no isolated Debian VM/disposable environment with a snapshot was available |

- WSL lists only stopped Ubuntu and `docker-desktop` distributions; the Docker Engine API is unavailable. Neither is the required isolated Debian target. No installation, service configuration, or integration test was run on the DevPC.
- Release checks are not equivalent to signed provenance: the local manifest detects content changes but does not authenticate the upstream commit or pin/hash-lock Python dependencies. These remain security/release risks for Task 03.11 review.
- Task 03.10 implementation and static validation are recorded; Debian integration and release-gate approval are not claimed. The corresponding commit is identified in Git history after task commit creation.
- Task 03.10 implementation commit: `4f1eb48edae31752c5df072ceff9d25ef2631b55` (`feat(release): add atomic frontend and backend releases`).

---

# NOVYRA Server — Task 03.11 security and reliability hardening

## Audit findings and changes

Reviewed the API boundary, schemas, collectors, frontend API handling, installer/update paths, release activation/recovery, Nginx, systemd, tests, and current security/operational documents.

| Severity | Finding | Action and result |
| --- | --- | --- |
| HIGH | Updates track official `main` and resolve Python dependencies from broad, unhashed version ranges; no independent signature/attestation trust anchor exists. | Sanitized pip's environment, disabled caller-supplied index/find-links configuration, and fixed its index to HTTPS PyPI. Existing installer checks the exact official remote, fast-forward history, records the full commit SHA, and hashes staged release content. **Residual risk remains:** these controls do not authenticate signed upstream provenance or pin/hash-lock Python artifacts. No authorized trust key or verified lockfile is available; production supply-chain approval is unresolved. |
| MEDIUM | Automatic recovery returned before restoring release pointers when its maintenance marker could not be refreshed. | Recovery now continues pointer/service restoration under the deployment lock, preserves an existing regular maintenance guard, and clearly reports when the guard is unavailable and mixed-version responses cannot be ruled out. Added a mocked installer scenario and a static regression test. |

Additional hardening:

- Uvicorn now caps concurrency at 32, incomplete request data at 16 KiB, and keep-alive at five seconds. The loopback Nginx config caps API bodies at 1 KiB, applies short client header/body and send timeouts, and sends a fixed backend `Host`.
- The systemd unit has explicit restart-rate limits and an empty capability set in addition to its dynamic unprivileged user, strict filesystem protection, resource ceilings, and syscall/address-family restrictions.
- Updated the API, architecture, and security model documentation to match implemented proxy/service boundaries and to state authentication, package provenance, journald-retention, and Debian-validation limits.

## Task 03.11 validation status

- Node release-contract and frontend tests, TypeScript checks/build, Bash syntax, and whitespace checks are run for this task; results are recorded in the consolidated QA section after Task 03.12 validation.
- Python backend tests/syntax checks, ShellCheck, Nginx/systemd validation, exposed-listener checks, and Debian runtime behavior remain unverified in this Windows workspace. No host installation or privileged integration testing was performed.
- Release readiness remains blocked by (1) unresolved signed-source/dependency-hash provenance and (2) mandatory isolated Debian installation/update/rollback validation.
- Task 03.11 commit: `12679ead2d33caf1025b68857c36cf59941d1780` (`security: harden NOVYRA Server v1.0.0`).

---

# NOVYRA Server — Task 03.12 QA and documentation delivery

## Documentation completed

- Updated `README.md`, `CHANGELOG.md`, architecture/API/security/installer documentation, and the installation/update/rollback instructions to match the implemented unified frontend/backend design and its current limitations.
- Added service-management and troubleshooting guides. Updated the testing strategy with current local results and the mandatory isolated Debian test matrix.
- `v1.0.0-rc.1` release notes were not prepared because mandatory release gates have not passed. The changelog records the work under `Unreleased` and states that no release is approved.

## Test environment and results

- Environment: Windows DevPC; Node.js `v26.12.1`, npm `11.20.0`, Vite `6.4.6`, Git Bash/GNU Bash `5.3.20`.
- `npm.cmd test`: PASS — 19 tests, including mocked frontend Demo/Live behavior and static release/security contracts.
- `npm.cmd run typecheck`: PASS.
- `npm.cmd run build`: PASS — production bundle created.
- Bash syntax for `install.sh`, `tests/installer-smoke.sh`, and `deploy/release-activate.sh`: PASS.
- Markdown relative-link scan over root and `docs/` Markdown: PASS.
- `git diff --check`: PASS.
- `tests/installer-smoke.sh`: PARTIAL / DEFERRED — help, invalid command, and status-before-install checks passed; it exits `77` before deployment/activation cases because this Windows filesystem cannot create/read POSIX symlinks.
- Python backend tests and Python syntax/static checks: DEFERRED — no usable Python interpreter or pytest is available in this workspace.
- ShellCheck: DEFERRED — unavailable.
- Nginx/systemd validation, actual backend startup/collection, listener scan, install/update, health-failure recovery, and manual rollback: DEFERRED — they are Linux integration tests and no compliant isolated Debian environment is available.

## End-to-end test matrix

| Test | Result | Evidence or blocker |
| --- | --- | --- |
| Fresh installation | DEFERRED | No isolated Debian VM/disposable machine with snapshot and network isolation |
| Frontend production availability via Nginx | DEFERRED | Production build passes; no Nginx host test |
| Backend systemd startup | DEFERRED | No Debian/systemd runtime test |
| Nginx reverse proxy and API connectivity | DEFERRED | No Debian/Nginx runtime test |
| Live inventory accuracy | DEFERRED | No real Linux collector run |
| Demo and Live mode behavior | PASS (mocked); DEFERRED (real API) | Frontend tests cover data separation, validation, errors, timeouts, and refresh |
| Service restart and recovery | DEFERRED | No systemd runtime test |
| Unified frontend/backend update | DEFERRED | Full mock suite blocked before symlink cases; no Debian target |
| Health-check failure handling | PASS (static contract); DEFERRED (runtime) | Source regression check passes; installer mock health cases did not execute |
| Automatic rollback | PASS (static contract); DEFERRED (runtime) | Recovery paths inspected; symlink-dependent runtime tests did not execute |
| Manual rollback | DEFERRED | No Debian activation/rollback run |
| Configuration and user-data preservation | PASS (static path separation); DEFERRED (runtime) | State/config directories are outside releases; no persistent app data is currently used |
| Permissions and release integrity | PASS (static contract); DEFERRED (Debian filesystem) | Manifest/ownership/symlink checks reviewed; no Linux ownership test |
| Logs and journald behavior | PASS (static redaction review); DEFERRED (host retention) | No Debian journald run or rotation policy installed |
| Network exposure | PASS (static bind review); DEFERRED (port scan) | Templates bind both services to loopback; no Debian listener scan |
| Reinstallation | DEFERRED | Not run |
| Uninstall | N/A | No supported uninstall command |

## Final status and unresolved risks

- The isolated Debian environment is unavailable: WSL lists stopped Ubuntu 2 and `docker-desktop`; the Docker Engine API is not reachable. No Debian guest, isolated network, or recoverable snapshot was available. No NOVYRA install or integration test was performed on the DevPC.
- Python runtime dependencies remain version ranges without a hash-locked artifact set. The installer uses a sanitized pip environment and HTTPS PyPI but does not verify signed source commits or package provenance. Obtain an approved signing/attestation trust anchor and generate/verify a reproducible dependency lock before production.
- The API has no authentication and must remain loopback-only; there is no supported uninstall. The systemd, Nginx, collector permission, persistence, and recovery behavior must be validated on the target Debian release.
- `v1.0.0-rc.1` release gates: **NOT PASSED**. No release notes, GitHub Release, or stable tag were created.

## GitHub task-commit delivery

- Repository: `https://github.com/cyberscout168/Novyra-Server`, branch `main`.
- Task commits:
  - 03.10 — `4f1eb48edae31752c5df072ceff9d25ef2631b55`
  - 03.11 — `12679ead2d33caf1025b68857c36cf59941d1780`
  - 03.12 — `a8eb35624808fd803c9e834738b254eb4a811218`
- Non-force push succeeded from the fetched `origin/main` baseline `997de53147ea3fff9b5197b63fc8542ece4856b8` through Task 03.12 (`997de53..a8eb356 main -> main`).
- A subsequent `git fetch` and `git ls-remote origin refs/heads/main` both confirmed `a8eb35624808fd803c9e834738b254eb4a811218`, matching the Task 03.12 commit. The final report-only commit that records this delivery is pushed and verified separately; see the final delivery response for the resulting remote HEAD.

---

# Installer Reliability & Automated Preflight Engineering

## Implementation plan and changes

1. Reviewed installer directory metadata parsing, release staging/activation/rollback validation, Python environment creation, existing tests, and installation/security guidance.
2. Added `bootstrap.sh`, restricted to Debian 13 (Trixie) amd64. It requires the original non-root build account, checks the project Node.js/Python requirements and APT candidates, installs only missing packages with removals and upgrades disabled, rechecks dependencies, and invokes the installer with a filtered environment. It does not modify APT source configuration.
3. Replaced the release tree's blanket symlink rejection and `find -perm /022` false positive with `deploy/release-manifest.py`. New manifests cover files, directories, symlink targets, owner/group/mode metadata, and content hashes; validation rejects escaping/broken/cyclic or misplaced symlinks, hard links, special files, filesystem crossings, and unexpected content. Relative symlinks are accepted only when located under `.venv` and resolving within the release. Venv creation uses `--copies`.
4. Preserved rollback support for existing unified releases with the previous SHA-256 text manifest under its previous no-symlink policy. Release activation now also checks the releases-directory owner/mode and uses `/run/lock` in production rather than an environment-overridden lock path.
5. Added Python failure-path tests, updated the installer mock harness and static release-contract checks, and updated installation, update, security, changelog, TODO, and QA documentation.

## Verification

Environment: Windows DevPC, Node.js 26.12.1, npm 11.20.0, Git Bash 5.3.20. No OS packages or host settings were changed.

| Check | Result |
| --- | --- |
| `npm.cmd test` | PASS — 21 tests |
| Git Bash syntax checks for `install.sh`, `bootstrap.sh`, `tests/installer-smoke.sh`, and `deploy/release-activate.sh` | PASS — syntax only |
| `git diff --check` | PASS |
| Python manifest unit tests and backend checks | DEFERRED — only Windows Store launcher stubs are present; no usable Python or pytest |
| `tests/installer-smoke.sh` | DEFERRED — not run because it executes the installer; full scenarios also need POSIX symlink support |
| ShellCheck | DEFERRED — unavailable |
| Bootstrap preflight/package installation/idempotence | DEFERRED — not run |
| Real release validation, activation, update, and rollback | DEFERRED — not run |

At that checkpoint no actual install or bootstrap command was executed. No isolated Debian 13 amd64 VM, separate filesystem/network, and recoverable snapshot was available. WSL2 could not start because virtualization support was unavailable (`HYPERV_NOT_INSTALLED`); the Docker Engine API was also unavailable. No integration test was run on the DevPC.

## Remaining risks and release status

- The new manifest implementation, Python failure-path tests, APT candidate handling, and actual Debian venv symlink layout have not been executed on Linux. All Debian bootstrap, install, update, service, and rollback gates remain **DEFERRED** pending an isolated Debian 13 amd64 snapshot.
- Signed source provenance and hash-locked Python dependencies remain unresolved supply-chain risks from the prior release work.
- `v1.0.0-rc.1` release gates remain **NOT PASSED**. This installer reliability work was pushed to `main` as `6e4c8926328c4e0a65a1735b074750192761e2a1`.

---

# Backend startup failure — source-audit findings before remediation

The supplied VM output establishes that the backend health URL refused a TCP connection during the helper's `backend-health` phase. It does not include the installed unit, `systemctl show/status`, or service journal, so the process-level cause (startup exception, permission/path issue, or a readiness race) cannot yet be confirmed.

Source review confirms an orchestration defect: `health_backend_direct()` checks `systemctl is-active` and makes only one curl request immediately after `systemctl restart`; it has no readiness polling and collects no systemd/journal/socket diagnostics when the request fails. The application entrypoint (`python -m backend.app`), fixed loopback bind (`127.0.0.1:8765`), unit `ExecStart`/`WorkingDirectory` pointer, and documented health schema are consistent by inspection; this does not prove the installed VM unit or runtime is correct.

The removed enablement link is explained by the first-install failure cleanup path: when this install created the enablement, failed first-install recovery stops the backend and leaves maintenance active, then installer EXIT cleanup disables/removes the newly created unit. That is the expected deactivated state, not evidence of why the backend failed to bind. Debian integration remains necessary to confirm it.

## Source-level remediation

- Replaced the single immediate backend probe with bounded readiness polling (30 seconds in production; 2 seconds only in isolated Test Mode). Readiness requires HTTP 200 and the complete documented `data.status == "ok"` / `meta.api_version == "v1"` contract. Neither inactive services nor invalid responses are accepted as healthy.
- On timeout, the helper reports the last service/health observation and captures `systemctl is-active`, selected `systemctl show` properties (not `Environment`), `systemctl status`, recent journal lines, port 8765 listening sockets when `ss` is available, and a final HTTP/schema classification. Service output is redacted and response bodies are withheld. Test Mode requires isolated `journalctl` and `ss` mocks.
- First-install EXIT cleanup now validates and reloads Nginx after removing a newly created site, in addition to disabling/removing a newly created backend unit. This prevents a stale in-memory temporary site while retaining `.maintenance` and no release pointers when no known-good release exists.
- Added mocked regression scenarios for a transient readiness delay, timeout diagnostics, invalid health schema, and first-install service/Nginx cleanup. These deployment harness scenarios have not been executed because the prompt prohibits running the harness on the DevPC.

The code-level readiness defect is confirmed, but the **actual process-level reason the VM backend did not bind remains unresolved**: the submitted output lacks the installed unit and journal/status output. The template's `python -m backend.app`, working directory, fixed `127.0.0.1:8765` bind, and expected health schema are consistent by source inspection only. The timeout diagnostics are intended to capture the evidence needed in the isolated VM.

# Newly reported npm installation failure — root-cause report and fix

The reported Debian 13 failure is traced to `run_as_build_user()` in `install.sh`: its clean environment assigns both `NPM_CONFIG_USERCONFIG` and `NPM_CONFIG_GLOBALCONFIG` to `/dev/null`. The supplied npm 9.2.0 error identifies these as the same config path being loaded twice; the supplied manual `npm ci` success outside this environment is consistent with that collision. This is a confirmed configuration defect, not evidence of a package-lock or dependency-resolution failure.

The separate earlier activation incident still cannot be attributed to an exact failing command: its original log was not saved, and the reported absence of `current` and the backend unit is not sufficient to distinguish failure phases. This report does not claim that incident was reproduced or that activation recovery has been validated on Debian.

## Fix

- Moved the filtered build-user environment and npm configuration lifecycle into `deploy/build-user.sh`.
- Install/update now creates unique, distinct empty user/global npm config files after dependency checks. In a root-run install, the parent directory stays root-owned and non-writable (`0711`), while only the two `0600` files are owned by the build account; non-root/test contexts use a private `0700` directory. This prevents a build-user symlink race during privileged permission changes.
- The existing build-account `.npmrc` is not overwritten or used as the user config. Configuration is removed by the installer EXIT cleanup using exact paths only; test-mode files must remain under `NOVYRA_TEST_ROOT`.
- Added `tests/build-user-config.sh`, a Debian 13-only behavior test for actual offline `npm ci` through the filtered build-user helper, npm's effective config paths, permissions, environment filtering, `.npmrc` preservation, concurrent config paths, exit status, test-mode isolation, and cleanup.

## Validation status

Environment: Windows DevPC, Node.js 26.12.1, npm 11.20.0, Git Bash 5.3.20. No installer, bootstrap, smoke/deployment harness, package installation, or host configuration change was performed.

| Check | Result |
| --- | --- |
| `npm.cmd test` | PASS — 23 tests |
| `npm.cmd run typecheck` | PASS |
| `npm.cmd run build` | PASS — Vite production bundle |
| Git Bash `bash -n install.sh deploy/build-user.sh tests/build-user-config.sh` | PASS |
| `git diff --check` | PASS |
| Debian npm regression (`tests/build-user-config.sh`), including real `npm ci` | DEFERRED — no isolated Debian 13 environment is available; deliberately not run on DevPC |
| Installer activation/recovery, Python, Nginx/systemd integration, and Debian end-to-end gates | DEFERRED — no isolated Debian 13 VM with separate OS/filesystem/network and snapshot is available |

No actual `npm ci` was run on the DevPC. An additional Git Bash helper probe could not validate POSIX permission modes on the Windows filesystem; it left no temporary files. The Debian-only behavior test is the required verification for npm 9.2.0 and root-to-build-user permissions.

The npm root cause is fixed in source, but Debian verification remains mandatory before claiming the installation issue resolved in its target environment. `v1.0.0-rc.1` release gates remain **NOT PASSED**. The earlier activation incident's exact failing command remains unknown without its original log.

## Backend remediation validation

Validation for these changes: `npm.cmd test` passed all 25 tests; `npm.cmd run typecheck`, `npm.cmd run build`, Git Bash syntax checks for the installer, release helper, and shell regression scripts, a focused diagnostic-redaction probe, and `git diff --check` also passed. The new behavior-based installer/release smoke harness was not run because it performs deployment orchestration, and the DevPC is explicitly prohibited for that test. Python backend tests, systemd/Nginx checks, and Debian 13 fresh-install/upgrade/rollback matrix remain **DEFERRED**: no isolated Debian guest or actual installed-unit/journal evidence was provided. The actual backend startup root cause and release readiness are therefore **NOT CONFIRMED**.

# Release Activation & Recovery Engineering Fix

## Incident root cause and evidence

The reported Debian state (a staged release exists, but `current` and the backend unit do not) is consistent with a failed first-install attempt followed by cleanup, but it does not identify which command failed. The previous installation log was not saved, and the same final state could result from multiple pre-activation and activation failures. No exact incident command is claimed.

Source review found that `install.sh` collapsed every nonzero release-helper result into the same generic message. The helper had no phase/line/command diagnostics, and its EXIT handler replaced the original failure status with `2` when recovery failed. It also lacked explicit `nginx -t` and `systemd-analyze verify` gates within the activation path, and recovery could remove maintenance before final health was verified. The canonical backend unit in source is `novyra-backend.service`; the reported `novyra-server.service` is not used by this project. There is no evidence the virtual-environment `lib64` entry caused the incident.

## Implementation

- Reworked `deploy/release-activate.sh` to report `[NOVYRA release] ERROR (phase=<phase>): ...` with exit status, source line, and a redacted command. Underlying command stderr remains visible. Expected validation failures are distinct from unexpected ERR-trap failures; EXIT and signal recovery preserve the original status.
- Added release integrity/permission, systemd-unit, and Nginx validation before switching. Activation keeps frontend and backend on the shared `current` pointer, enters maintenance, atomically switches pointers, reloads systemd, restarts and checks `novyra-backend.service`, validates/reloads Nginx, then checks frontend/proxy health.
- Recovery restores both pointers and prior backend state, verifies Nginx and release health, and exits maintenance only after verification. A failed first install removes both pointers, stops the backend, fabricates no previous release, and leaves maintenance enabled. Incomplete recovery remains nonzero and is reported explicitly.
- Added protected persistent installer logging (`/var/log/novyra/installer.log`, root-owned and mode `0600`) with timestamped phase messages, failure log path, and command redaction. Test-mode logs are confined to `NOVYRA_TEST_ROOT`.
- Filtered inherited environment credentials from production Git/npm/Python build processes to reduce the chance of secrets appearing in captured command output.
- Test mode now validates every managed path and requires service/configuration commands to resolve to non-symlink mocks within the isolated test root. Installer and helper locks are confined to test-root paths; production helper locking remains `/run/lock`.
- Added staged `systemd-analyze verify`, cleanup restoration of a migrated Nginx configuration when the prior release is verified, and explicit venv `lib64` directory coverage.
- Updated README, changelog, installation, installer/release engineering, service management, updating, rollback, troubleshooting, QA, TODO, and this report.

## Validation and environment

Environment: Windows DevPC, Node.js 26.12.1, npm 11.20.0, Git Bash 5.3.20. No OS packages or host settings were changed.

| Check | Result |
| --- | --- |
| `npm.cmd test` | PASS — 22 tests |
| `npm.cmd run typecheck` | PASS |
| `npm.cmd run build` | PASS — Vite production bundle |
| Git Bash `bash -n` for installer, bootstrap, smoke harness, and release helper | PASS |
| `git diff --check` | PASS |
| Mocked harness lock-isolation probe | PASS — rejected `/run/lock` before managed-state operations |
| `tests/installer-smoke.sh` | DEFERRED — exit 77 after basic help/status and lock probe; Windows Git Bash/filesystem cannot create and read the POSIX symlinks required by deployment cases |
| Python backend and manifest tests | DEFERRED — no usable Python interpreter or pytest; Windows Store launcher stubs only |
| ShellCheck | DEFERRED — unavailable |
| Nginx/systemd behavior, real install/update/activation/rollback | DEFERRED — not run |
| Isolated Debian 13 end-to-end matrix | DEFERRED — no isolated Debian VM, filesystem/network, and recoverable snapshot available; WSL configuration is unavailable and Docker Engine API is not reachable |

The full mocked deployment cases and Python tests are implemented but were not executed. The DevPC smoke harness performed only the test-mode lock rejection and non-deployment help/status checks before safely exiting at the symlink capability guard. No real NOVYRA installation, service configuration, activation, update, or rollback was performed.

## Remaining risks and release status

- The exact failed command in the original Debian incident remains unknown unless its previous log can be recovered. The new persistent logger and phase diagnostics should make a repeat failure actionable.
- Debian 13 systemd/Nginx syntax and behavior, first install, update, backend health failure, activation interruption, automatic recovery, manual rollback, permissions, and network exposure still require isolated VM validation.
- `v1.0.0-rc.1` release gates remain **NOT PASSED**. No release readiness or successful Debian integration is claimed.
