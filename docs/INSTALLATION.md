# Installing NOVYRA Server

## Status and environment

The installer deploys one commit-addressed release containing the static Control Center and the read-only Python inventory API. It does not install Debian, configure a router/firewall, or provide general remote administration. The installer is intended for Debian, requires root for managed deployment paths and systemd/Nginx configuration, and runs Git, npm, and Python build steps as the invoking non-root account.

Real install and integration validation is required in an isolated Debian VM/disposable machine with a separate OS, filesystem, isolated network, and recoverable snapshot. The current project report records that environment as unavailable, so this guide describes implementation behavior and is not evidence that installation passed.

Do not install or integration-test NOVYRA on a DevPC or production host. Until the Debian gate passes, use the commands below only inside the required disposable Debian environment.

## Prerequisites

Install through your normal trusted OS process: Git, Node.js/npm satisfying `package.json`, Python 3.11+, `python3-venv`, pip, Nginx, systemd, curl, util-linux (`flock`), and coreutils (`sha256sum`). The installer does not install packages. Backend Python dependencies are installed into a release-local virtual environment using the declared ranges in `pyproject.toml`; pip's caller environment is cleared and the HTTPS PyPI index is selected, but the dependencies are not hash-locked and source commits are not signed/verified, which remain release risks.

## Install

From a normal account with the official repository checkout, run:

```sh
sudo ./install.sh install
```

The installer verifies the official origin, `main` branch, clean worktree, and fast-forward-only history; runs the frontend typecheck/build; syntax-checks the backend; assembles the frontend and backend into one commit-named staged release; creates and validates its Python environment; creates a SHA-256 content manifest; validates release permissions; validates Nginx configuration; then activates the release under a maintenance guard. A health failure restores the prior pointers and service state. Releases are retained; the last known-good release is not removed.

## Installed paths and services

- Checkout: `/opt/novyra-server/repository`
- Releases: `/opt/novyra-server/releases/release-<commit-sha>`
- Shared active release: `/opt/novyra-server/current`
- Previous release pointer: `/opt/novyra-server/previous`
- Persistent service state: `/var/lib/novyra-server`
- Persistent service configuration: `/etc/novyra-server`
- API unit: `novyra-backend.service` (DynamicUser, read-only release, loopback port 8765)
- Nginx site: `/etc/nginx/sites-available/novyra-server.conf`

Nginx serves the Control Center on `127.0.0.1:8088` and proxies `/api/` to `127.0.0.1:8765`. Neither listener is public. For workstation access, use an operator-managed SSH tunnel without changing the server's SSH/firewall configuration:

```sh
ssh -L 8088:127.0.0.1:8088 admin@your-server
```

Open `http://127.0.0.1:8088/` locally. No authentication is provided by the app; keep access local or within an explicitly managed SSH tunnel.

## Health and logs

```sh
sudo ./install.sh status
sudo systemctl status novyra-backend.service nginx.service
sudo journalctl -u novyra-backend.service --since today
sudo nginx -t
```

The status command checks release marker/manifest and permissions, service activity, direct API readiness, frontend response, and the proxied health endpoint where available. Backend logs are structured JSON to stdout/stderr and are collected/rotated by journald according to the host's journald policy; the project does not install a separate log rotation policy.

## Existing frontend-only installation

The updater recognizes the exact previous NOVYRA Nginx template, preserves a copy as `novyra-server.conf.legacy-backup`, and migrates it to the API proxy configuration. Customized Nginx files are not overwritten. If a legacy frontend release is the previous pointer, manual rollback restores that frontend-only release, stops/disables the backend unit, and reports that API data is unavailable.

## Reinstall and uninstall

Use `update` to rebuild/redeploy the current `main` checkout. Running `install` against an existing active release does not overwrite it. There is no supported uninstall command; do not delete service state or release directories manually without an operator-reviewed backup and teardown plan.

See [updating](UPDATING.md), [rollback](ROLLBACK.md), and [security](SECURITY_MODEL.md). Real system installation remains deferred until the isolated Debian gate passes.
