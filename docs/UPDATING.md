# Updating NOVYRA Server

Run `sudo ./install.sh update` from a normal account. Git and npm operate as that account; root is used only for managed directories, the dedicated Nginx configuration, symlink activation, and the Nginx service action.

The updater:

1. Confirms Debian compatibility and required tools.
2. Confirms the checkout is the official repository on `main` and has no modified, staged, or untracked files.
3. Fetches `origin/main`, verifies the checked-out commit is an ancestor, then advances with `git merge --ff-only` only.
4. Runs `npm ci`, `npm run typecheck`, and `npm run build` using the scripts in `package.json`.
5. Prepares a new release directory from `dist` and records its commit SHA. The production releases directory is root-owned and rejects group/world-writable permissions; the unprivileged build account cannot remove retained releases.
6. Renders the dedicated Nginx site, runs `nginx -t`, atomically switches `current`, and reloads Nginx (or starts it if inactive).
7. Restores the old symlinks if the Nginx service action fails.

An update refuses dirty worktrees, a non-official origin, a branch other than `main`, and histories that are ahead of or diverged from the remote. It never resets, cleans, force-pushes, merges local work, or overwrites existing Nginx configuration. Build and Nginx validation failures do not activate the new release. Releases are retained; the updater does not delete user data or old release directories.

Check the deployed version with:

```sh
sudo ./install.sh status
```

If a dirty-tree check fails, inspect the checkout as its owner (`git status --short`), then deliberately commit or back up the changes and restore a clean `main` working tree. If history has diverged, inspect `git log --oneline --graph --decorate --all` and recover the repository manually. Do not use `reset --hard` or `git clean` as an automatic repair.
