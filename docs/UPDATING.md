# Updating NOVYRA Server

Run `sudo ./install.sh update` from a normal account. The installer serializes install/update/rollback operations with a lock and refuses dirty worktrees, a non-official origin, a branch other than `main`, and non-fast-forward history.

## Update sequence

1. Fetch `origin/main` and advance only when the current commit is its ancestor.
2. Install locked npm dependencies and run frontend TypeScript validation and production build as the invoking account.
3. Validate Python 3.11+ and parse backend source without importing it on the host.
4. Copy the frontend build, backend source, and project metadata into a unique staging directory. Build a release-local Python virtual environment and install the backend package there as the unprivileged build account using a clean pip environment and the canonical HTTPS PyPI index.
5. Import the backend app, verify the health route exists, generate a SHA-256 manifest, set read-only root-owned release permissions, and reject release symlinks, unexpected owners, inaccessible files/directories, or writable group/world permissions before activation.
6. Validate the generated systemd unit and Nginx configuration. Existing customized configs or units are left untouched and cause a refusal.
7. Enter maintenance mode, reload the guarded Nginx config, atomically switch the single `current` pointer, restart `novyra-backend.service`, verify direct backend health, then remove maintenance mode and verify frontend plus proxied API readiness.
8. If activation or health checks fail, restore `current` and `previous`, recover the prior service state, and verify the recovered release. The activation helper reports whether recovery checks passed. All release directories are retained.

The unified release pointer is shared by Nginx and systemd so the persistent state/configuration directories remain outside release content. The brief activation window returns HTTP 503 through the maintenance guard to prevent clients from seeing a mixed frontend/backend pair.

The managed base and release directories must not be symlinks; production managed directories and all release contents must be root-owned and not group/world-writable. The release manifest is an integrity check for local content, not a signed release provenance mechanism.

## Check status

```sh
sudo ./install.sh status
sudo systemctl status novyra-backend.service nginx.service
sudo journalctl -u novyra-backend.service --since today
```

`status` reports active and previous release IDs, content integrity/permissions, systemd activity, backend health, and frontend/proxy response. The installer never uses reset, clean, force-push, or destructive release pruning. It does not delete user data or prior releases.

Python dependency constraints are currently ranges rather than a hash-locked artifact set. This and lack of Debian install validation are unresolved release blockers; see [security](SECURITY_MODEL.md) and the latest [report](../report.md).
