# Updating NOVYRA Server

Run `sudo ./install.sh update` from a current, verified repository checkout as a normal account; do not invoke a stale installer copy from an older managed checkout. The command updates the managed repository under `/opt/novyra-server/repository` after validating it. The installer serializes install/update/rollback operations with a lock and refuses dirty worktrees, a non-official origin, a branch other than `main`, and non-fast-forward history.

## Update sequence

1. Fetch `origin/main` and advance only when the current commit is its ancestor.
2. Install locked npm dependencies and run frontend TypeScript validation and production build as the invoking account.
3. Validate Python 3.11+ and parse backend source without importing it on the host.
4. Copy the frontend build, backend source, and project metadata into a unique staging directory. Build a release-local Python virtual environment and install the backend package there as the unprivileged build account using a clean pip environment and the canonical HTTPS PyPI index.
5. Import the backend app, verify the health route exists, generate a deterministic manifest of file hashes and object metadata, set read-only root-owned release permissions, and reject unmanifested content, hard links, special files, unexpected owners, inaccessible files/directories, or writable group/world permissions before activation. The venv is created with copied interpreter files; the only supported symlinks are relative, resolving within `.venv`, and are recorded in the manifest.
6. Validate the staged systemd unit with `systemd-analyze verify` and the rendered Nginx configuration with `nginx -t`. Existing customized configs or units are left untouched and cause a refusal.
7. Acquire the isolated deployment lock, preserve the current/previous pointer state, create the maintenance marker, and reload Nginx so requests receive the guard response.
8. Atomically switch the single `current` pointer, run `systemctl daemon-reload`, restart `novyra-backend.service`, validate the installed unit and direct backend health, then validate/reload Nginx.
9. Remove maintenance only after backend and service checks pass; then verify the frontend and proxied API and report activation success.
10. If activation, health checks, or an interrupt fails, retain the original failure status, restore both pointers, restart/verify the prior backend (or safely deactivate a failed first install), and verify Nginx and the recovered frontend/API. Maintenance remains active when recovery cannot be verified. Releases are retained.

The unified release pointer is shared by Nginx and systemd so the persistent state/configuration directories remain outside release content. The activation window returns HTTP 503 through the maintenance guard to prevent clients from seeing a mixed frontend/backend pair. The helper emits `[NOVYRA release] ERROR (phase=<phase>): ...` diagnostics containing exit status, source line, and a redacted command. Installer output is also appended to `/var/log/novyra/installer.log` (root-owned, mode `0600`).

The managed base and release directories must not be symlinks; production managed directories and all release contents must be root-owned and not group/world-writable. Symlinks outside `.venv`, absolute/escaping/broken/cyclic links, and unexpected symlink targets are rejected. Earlier releases with the text SHA-256 manifest remain supported only under the previous no-symlink validation. The release manifest is an integrity check for local content, not a signed release provenance mechanism.

## Check status

```sh
sudo ./install.sh status
sudo systemctl status novyra-backend.service nginx.service
sudo journalctl -u novyra-backend.service --since today
```

`status` reports active and previous release IDs, content integrity/permissions, systemd activity, backend health, and frontend/proxy response. The installer never uses reset, clean, force-push, or destructive release pruning. It does not delete user data or prior releases.

Python dependency constraints are currently ranges rather than a hash-locked artifact set. This and lack of Debian install validation are unresolved release blockers; see [security](SECURITY_MODEL.md) and the latest [report](../report.md).
