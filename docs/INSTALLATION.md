# Installing the NOVYRA Server frontend

## Scope

`install.sh` deploys the existing static React/Vite Control Center prototype only. It does not install an operating system, backend, database, monitoring agent, file service, or network configuration. The UI displays fictional sample values and is not an authenticated management interface.

## Supported host and prerequisites

Debian is the primary target; Debian derivatives declaring `ID_LIKE=debian` are accepted. The installer checks Git, Node.js, npm, Nginx, systemd, and the required project npm scripts. It does not install packages automatically.

The frontend's `package.json` declares the Node engine range `^18.0.0 || ^20.0.0 || >=22.0.0` (Vite 6 requirement). Install a compatible Node.js/npm release using your normal trusted OS or organization process. `npm ci`, `npm run typecheck`, and `npm run build` run as the invoking non-root account.

Example prerequisite installation (check that the configured Node version satisfies the project before continuing):

```sh
sudo apt update
sudo apt install git nginx nodejs npm
node --version
npm --version
```

## Install

From a normal account with a clean checkout, run:

```sh
sudo ./install.sh install
```

The script clones or validates the official `main` checkout, builds the production frontend, retains the output as a commit-named release, installs one dedicated Nginx site, validates it with `nginx -t`, then switches the `current` symlink and reloads/starts Nginx. A failed validation/build leaves the active release unchanged. Existing unrelated Nginx configuration is not replaced.

Defaults:

- Checkout: `/opt/novyra-server/repository`
- Releases: `/opt/novyra-server/releases/release-<commit-sha>`
- Active release: `/opt/novyra-server/current`
- Previous release pointer: `/opt/novyra-server/previous`
- Nginx site: `/etc/nginx/sites-available/novyra-server.conf`, enabled by a dedicated symlink under `sites-enabled`

The site listens only on `127.0.0.1:8088`. On the server, open `http://127.0.0.1:8088/`. To view it from an administrator workstation, create a temporary SSH tunnel without changing SSH configuration:

```sh
ssh -L 8088:127.0.0.1:8088 admin@your-server
```

Then open `http://127.0.0.1:8088/` on the workstation. The installer does not modify firewalls, DNS, router settings, SSH, or TLS. Domain binding and HTTPS require a separate deliberate Nginx configuration and certificate plan.

## Commands

```sh
sudo ./install.sh status
sudo ./install.sh update
sudo ./install.sh rollback
./install.sh help
```

With no command, a missing installation is installed. For a recognized installation, an interactive run asks whether to update; a non-interactive run reports the current status and asks the operator to invoke `update` explicitly.

See [updating](UPDATING.md) and [rollback](ROLLBACK.md) for safety behavior and recovery steps.
