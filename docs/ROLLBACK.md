# Release rollback

The installer retains all release directories and switches the shared `current` symlink atomically. The `previous` pointer records the last active release. Restore it with:

```sh
sudo ./install.sh rollback
sudo ./install.sh status
```

Rollback validates the target release marker, SHA-256 manifest (for unified releases), ownership, and permissions. It validates Nginx and the systemd unit, enters the maintenance guard, switches the pointer, restarts or disables the backend according to release type, and checks Nginx/frontend/API health. If activation or health fails, it attempts to restore both pointers and the previous service state and reports whether recovery checks passed. If the maintenance guard cannot be restored, pointer/service recovery still proceeds under the deployment lock, but transient mixed-version responses cannot be ruled out; the helper reports recovery as incomplete and returns nonzero. Treat this as a critical failure, preserve the log and both pointers, and verify the host before resuming service.

The initial historical release is frontend-only and has no backend manifest. It may be restored as a legacy fallback; the backend unit is stopped and disabled, so Live API data is unavailable in that release. New unified releases can be rolled back to the retained legacy frontend until that release is no longer the previous pointer.

If a first install fails backend readiness, there is no previous release to restore. The helper removes the active pointers, stops the backend, and keeps `.maintenance`; installer cleanup then removes the unit/enablement and temporary Nginx site it created, and validates/reloads Nginx. This is a safe deactivated state, not a healthy installation. Retain the installer log and systemd journal, fix the cause, then rerun the documented install command; do not create a fake previous release.

If status reports an invalid link or integrity manifest, stop and preserve both release directories. Inspect before taking action:

```sh
readlink /opt/novyra-server/current
readlink /opt/novyra-server/previous
sudo ./install.sh status
sudo nginx -t
sudo journalctl -u novyra-backend.service -n 100
```

Do not delete release directories or replace links with unverified paths. There is no automatic release pruning or supported uninstall command. Review `/var/log/novyra/installer.log` for timestamped activation phases and redacted failure commands. Real rollback and failure recovery have not been exercised on Debian; see the latest [report](../report.md).
