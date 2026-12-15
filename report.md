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
