# Release rollback

The installer keeps all commit-named release directories and tracks the last active release in the `previous` symlink. After a successful update, restore that prior release with:

```sh
sudo ./install.sh rollback
sudo ./install.sh status
```

Rollback validates both release markers, checks the Nginx configuration with `nginx -t`, swaps `current` and `previous`, and reloads/starts Nginx. If the service action fails, it restores the original symlinks. Repeating rollback toggles between the two most recently active releases.

The installer does not delete releases or application data. If `current` or `previous` is reported as invalid, stop and inspect links and markers before changing anything:

```sh
readlink /opt/novyra-server/current
readlink /opt/novyra-server/previous
sudo ./install.sh status
```

Do not replace a link with an unverified directory. Preserve the current and previous release directories while recovering. If Nginx configuration validation fails, fix the dedicated site configuration deliberately, validate with `sudo nginx -t`, then retry rollback.
