# Troubleshooting

## Safety first

The Debian deployment and recovery paths have not passed isolated integration testing. Use them only in a disposable Debian environment with a snapshot. Do not repair a failure by deleting releases, resetting the repository, changing firewall/router settings, or replacing symlinks with guessed paths.

## Build or dependency failure

`install.sh` builds before activation. A failed npm/Python build should leave the active release unchanged. Review the explicit installer error and verify:

- Node.js/npm match `package.json`.
- Python 3.11+, `python3-venv`, and pip are available.
- The repository origin is the official HTTPS NOVYRA repository, branch is `main`, and the checkout is clean.
- The system has access to the configured HTTPS PyPI index.

The installer supplies npm with distinct temporary user/global config paths to avoid npm's duplicate-config-path error. If an older installer reports that its user and global npm configuration are being loaded twice, use the updated source and rerun only in the supported isolated Debian environment; do not edit `package-lock.json` or overwrite the build account's `.npmrc` to work around it. The installer log is `/var/log/novyra/installer.log`.

Python dependency versions are not hash-locked. Do not treat successful dependency resolution as proof of artifact provenance.

## Nginx or unavailable UI

Check `sudo nginx -t`, `sudo systemctl status nginx.service`, and `sudo ./install.sh status`. The site is loopback-only at `127.0.0.1:8088`. A `503` during activation can mean the maintenance guard is intentionally active. Do not remove `/opt/novyra-server/.maintenance` while an install/update/rollback may still be running.

For an installer failure, first preserve and read `/var/log/novyra/installer.log`:

```sh
sudo tail -n 200 /var/log/novyra/installer.log
```

The release helper reports a phase, exit code, source line, and redacted command. The exact command from the earlier failed Debian run cannot be recovered if its installer log was not saved; do not infer a single cause from the release directory or missing symlinks alone.

If a customized NOVYRA Nginx file is detected, the installer refuses to overwrite it. Inspect the active configuration and preserved `.legacy-backup`; do not replace customized files automatically.

## Backend/API unavailable

Check `sudo systemctl status novyra-backend.service` and:

```sh
sudo journalctl -u novyra-backend.service -n 100 --no-pager
curl --fail --silent http://127.0.0.1:8765/api/v1/health
curl --fail --silent http://127.0.0.1:8088/api/v1/health
```

The service uses a dynamic unprivileged user and strict systemd sandboxing. Missing OS inventory access should be reported as partial/unavailable, not repaired by running the service as root or adding capabilities. Capture systemd/Nginx versions and logs for the isolated Debian validation report.

After an activation health timeout, inspect the timestamped `/var/log/novyra/installer.log` diagnostics: they include bounded readiness polling results, selected systemd properties (not the unit's environment), `systemctl status`, recent sanitized journal lines, port 8765 socket status, and a schema-only final health result. Preserve the reported unit state and journal before retrying; do not infer an application startup exception from connection refusal alone.

On a failed **first** install, `current`/`previous` are intentionally absent, the service is stopped, and newly created service enablement/unit and Nginx site configuration are removed. The `.maintenance` marker remains because no known-good release exists. The removed enablement link is expected cleanup, not a diagnosis of the backend failure. Correct the reported issue, preserve the logs, and retry installation; do not fabricate a previous pointer or manually enable the incomplete unit.

## Failed update or rollback

1. Stop further update attempts and preserve the installer log, all release directories, and both pointers.
2. Read `sudo ./install.sh status` and inspect `readlink /opt/novyra-server/current` and `readlink /opt/novyra-server/previous`.
3. Review systemd/journal output and `sudo nginx -t`.
4. If the installer reports automatic recovery complete, verify direct backend health, proxied health, and UI before proceeding.
5. If it reports incomplete recovery or an unavailable maintenance guard, do not claim service recovery. Keep the environment isolated, retain the snapshot, and investigate both pointers and component health before another update.
6. Use `sudo ./install.sh rollback` only when the previous pointer passes integrity/permission validation and no release operation is active.

Do not delete the lock, maintenance marker, current/previous links, or release content as a quick fix. There is no supported uninstall command; no user-data migration or cleanup is performed by this version.
