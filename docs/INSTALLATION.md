# Installing NOVYRA Server

## Status and environment

The deployment uses one commit-addressed release containing the static Control Center and the read-only Python inventory API. It does not install Debian, configure a router/firewall, or provide general remote administration. The lower-level installer requires root for managed paths and systemd/Nginx configuration, and runs Git, npm, and Python build steps as the invoking non-root account. The separate bootstrap currently supports Debian 13 (Trixie) amd64 only.

Real install and integration validation is required in an isolated Debian VM/disposable machine with a separate OS, filesystem, isolated network, and recoverable snapshot. The current project report records that environment as unavailable, so this guide describes implementation behavior and is not evidence that installation passed.

Do not install or integration-test NOVYRA on a DevPC or production host. Until the Debian gate passes, use the commands below only inside the required disposable Debian environment.

## Bootstrap and prerequisites

From a normal account with the repository checkout, run:

```sh
sudo bash bootstrap.sh
```

The bootstrap requires `SUDO_USER` to identify the original non-root account; direct root use requires an explicit `NOVYRA_BUILD_USER`. It verifies Debian 13 (Trixie) amd64, checks Node.js against the actual `package.json` engine range and Python against `pyproject.toml`, and installs only missing supported Debian packages. It uses configured APT sources without modifying them, refuses package transactions that would remove or upgrade packages, and does not replace an already-present incompatible Node.js/Python runtime. If dependencies are already present, it skips APT operations. Build steps and the installer are run from a filtered environment so caller path overrides do not redirect managed install locations. npm user/global configuration uses separate private per-run temporary files; the build account's `.npmrc` is left untouched, and temporary files are cleaned during installer exit handling.

The bootstrap prerequisites are Git, Node.js `^18`, `^20`, or `>=22` with npm 9+, Python 3.11+, `python3-venv`, pip, Nginx, systemd (including `systemd-analyze`), curl, util-linux, coreutils, findutils, and CA certificates. Node.js support follows `package.json`; the bootstrap itself supports Debian 13 (Trixie) amd64 only. It does not add compiler toolchains because the current amd64 backend dependency set is expected to use published Python wheels; a source build or dependency set requiring native compilation is not covered. The bootstrap does not modify package sources or install packages beyond the missing prerequisites. Backend Python dependencies are installed into a release-local virtual environment using the declared ranges in `pyproject.toml`; pip's caller environment is cleared and the HTTPS PyPI index is selected, but the dependencies are not hash-locked and source commits are not signed/verified, which remain release risks.

## Install

From a normal account with the official repository checkout, run:

```sh
sudo ./install.sh install
```

The installer verifies the official origin, `main` branch, clean worktree, and fast-forward-only history; runs Git, npm, and Python build steps as the invoking non-root account in a filtered environment without inherited environment credentials; assembles the frontend and backend into one commit-named staged release; creates its Python environment with copied interpreter files; and creates a deterministic manifest of file hashes, object types, permissions, owners, and relative symlink targets. A `.venv/lib64` entry may be a real directory or a contained relative symlink. Broken, absolute, escaping, cyclic, or unexpected symlinks, hard links, special files, and unmanifested content are rejected. It validates release permissions, the staged systemd unit, and Nginx configuration, then activates the release under a maintenance guard. It atomically switches the shared pointer, reloads systemd, restarts the backend, waits up to 30 seconds for the direct API's expected health schema, reloads Nginx, and checks frontend/proxy health. A timeout records sanitized systemd state/properties, service status, recent journal entries, listening-socket status, and a final health-response classification. A failure restores the prior pointers and service state; the first install instead removes the active pointer, stops the backend, and leaves maintenance enabled because no known-good release exists. If first-install activation fails, installer cleanup removes its newly created service unit/enablement and temporary Nginx site, then validates and reloads Nginx; this deactivated state is intentional and a later install can retry. Releases are retained; the last known-good release is not removed. Previously installed unified releases using the earlier SHA-256 text manifest remain eligible for validation/rollback under the earlier no-symlink policy.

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
sudo tail -n 100 /var/log/novyra/installer.log
sudo nginx -t
```

The status command checks release marker/manifest and permissions, service activity, direct API readiness, frontend response, and the proxied health endpoint where available. Installer stdout/stderr are appended to `/var/log/novyra/installer.log`, owned by root with mode `0600`; the log records timestamps and explicit execution phases and is printed on failure. Activation diagnostics include a redacted command, line, and exit status. Backend logs are structured JSON to stdout/stderr and are collected/rotated by journald according to the host's journald policy; the project does not install a separate log rotation policy.

## Existing frontend-only installation

The updater recognizes the exact previous NOVYRA Nginx template, preserves a copy as `novyra-server.conf.legacy-backup`, and migrates it to the API proxy configuration. Customized Nginx files are not overwritten. If a legacy frontend release is the previous pointer, manual rollback restores that frontend-only release, stops/disables the backend unit, and reports that API data is unavailable.

## Reinstall and uninstall

Use `update` to rebuild/redeploy the current `main` checkout. Running `install` against an existing active release does not overwrite it. There is no supported uninstall command; do not delete service state or release directories manually without an operator-reviewed backup and teardown plan.

See [updating](UPDATING.md), [rollback](ROLLBACK.md), and [security](SECURITY_MODEL.md). Real system installation remains deferred until the isolated Debian gate passes.
