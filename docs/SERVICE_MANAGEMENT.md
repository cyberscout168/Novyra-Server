# Service management and configuration

## Validation gate

The service templates and commands are documented for operators, but systemd/Nginx integration has not been validated on Debian. Run them only in an isolated disposable Debian VM with a recoverable snapshot until the final QA gate passes.

## Components and listeners

- `novyra-backend.service` runs the API as a transient `DynamicUser`, without capabilities, with a read-only release tree and resource/restart limits.
- Backend listener: `127.0.0.1:8765`.
- Nginx site: `novyra-server.conf`, UI listener `127.0.0.1:8088`, with `/api/` proxied to the backend.
- The Nginx and systemd templates both reference `/opt/novyra-server/current`. Do not change the release pointer manually.

Inspect service and site health:

```sh
sudo ./install.sh status
sudo systemctl status novyra-backend.service nginx.service
sudo nginx -t
curl --fail --silent http://127.0.0.1:8088/
curl --fail --silent http://127.0.0.1:8765/api/v1/health
curl --fail --silent http://127.0.0.1:8088/api/v1/health
```

For controlled recovery outside an active installer operation:

```sh
sudo systemctl restart novyra-backend.service
sudo systemctl reload nginx.service
sudo ./install.sh status
```

Do not manually restart/reload components while install, update, or rollback is running; doing so can interfere with the coordinated maintenance window. Use `sudo ./install.sh rollback` to restore the previous release as one operation.

## Configuration and persistent paths

- Release content: `/opt/novyra-server/releases/release-<commit-sha>`; immutable and retained.
- Active/previous pointers: `/opt/novyra-server/current` and `/opt/novyra-server/previous`.
- Service configuration directory: `/etc/novyra-server`.
- Service state directory: `/var/lib/novyra-server`.

The initial backend does not persist inventory or read user-defined configuration/secrets. systemd provisions its configuration/state directories separately from releases; do not place secrets or user data in a release directory. No environment override can change the backend bind address from loopback.

## Logs

Backend output is structured JSON sent to journald. Review it with:

```sh
sudo journalctl -u novyra-backend.service --since today
sudo journalctl -u novyra-backend.service -n 100 --no-pager
sudo tail -n 100 /var/log/novyra/installer.log
```

Installer stdout and stderr are appended to `/var/log/novyra/installer.log` with root ownership and mode `0600`; errors include a timestamp, phase, line, exit status, and a redacted command. Backend retention and rotation use the host's journald policy; the installer does not change it. Backend logs intentionally exclude request bodies, raw host inventory, paths, and exception text.

Remote access is not configured by NOVYRA. If an operator needs to view the UI remotely, use an approved SSH tunnel; do not bind either service to a LAN/public address or open firewall/router ports.
