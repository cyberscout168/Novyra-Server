#!/usr/bin/env bash
set -Eeuo pipefail
IFS=$'\n\t'

readonly SERVICE='novyra-backend.service'
readonly NGINX_SERVICE='nginx.service'
EXPECTED_OWNER=${NOVYRA_RELEASE_EXPECTED_UID:-0}

fail() { printf '[NOVYRA release] ERROR: %s\n' "$*" >&2; exit 1; }
info() { printf '[NOVYRA release] %s\n' "$*"; }

[[ $# -eq 2 ]] || fail 'Usage: release-activate.sh ABSOLUTE_BASE_DIR RELEASE_SHA'
[[ "$EXPECTED_OWNER" =~ ^[0-9]+$ ]] || fail 'Expected release owner is invalid.'
BASE_DIR=$1
SHA=$2
[[ "$BASE_DIR" =~ ^/[A-Za-z0-9._/-]+$ && ! "$BASE_DIR" =~ (^|/)\.\.(/|$) ]] || fail 'Unsafe base directory.'
[[ "$SHA" =~ ^[0-9a-fA-F]{40,64}$ ]] || fail 'Release identifier must be a full Git commit SHA.'

RELEASES_DIR="$BASE_DIR/releases"
CURRENT_LINK="$BASE_DIR/current"
PREVIOUS_LINK="$BASE_DIR/previous"
MAINTENANCE_FILE="$BASE_DIR/.maintenance"
NEW_TARGET="releases/release-$SHA"
NEW_DIR="$BASE_DIR/$NEW_TARGET"
LOCK_DIR=${NOVYRA_LOCK_DIR:-/run/lock}
LOCK_FILE="$LOCK_DIR/novyra-server-deploy.lock"

[[ -d "$BASE_DIR" && ! -L "$BASE_DIR" && -d "$RELEASES_DIR" && ! -L "$RELEASES_DIR" ]] || fail 'Managed base or release directory is absent or unsafe.'
read -r base_owner base_mode < <(stat -c '%u %a' "$BASE_DIR") || fail 'Cannot inspect managed base-directory permissions.'
[[ "$base_owner" == "$EXPECTED_OWNER" ]] || fail 'Managed base directory has unexpected ownership.'
(( (8#$base_mode & 0022) == 0 )) || fail 'Managed base directory is group- or world-writable.'
mkdir -p -- "$LOCK_DIR"
exec 9>"$LOCK_FILE"
flock -n 9 || fail 'Another NOVYRA release operation is in progress.'

validate_release() {
  local directory=$1 sha=$2 marker owner mode writable symlink unexpected_owner unreadable
  [[ ! -L "$directory" && -d "$directory" && -f "$directory/index.html" && -f "$directory/backend/app/main.py" && -x "$directory/.venv/bin/python" && -f "$directory/.release-manifest.sha256" && -f "$directory/.novyra-release" ]] || return 1
  IFS= read -r marker < "$directory/.novyra-release" || return 1
  [[ "$marker" == "$sha" ]] || return 1
  (cd -- "$directory" && sha256sum --check --status .release-manifest.sha256) || return 1
  symlink=$(find "$directory" -xdev -type l -print -quit) || return 1
  [[ -z "$symlink" ]] || return 1
  read -r owner mode < <(stat -c '%u %a' "$directory") || return 1
  [[ "$owner" == "$EXPECTED_OWNER" ]] || return 1
  (( (8#$mode & 0022) == 0 )) || return 1
  unexpected_owner=$(find "$directory" -xdev ! -uid "$EXPECTED_OWNER" -print -quit) || return 1
  [[ -z "$unexpected_owner" ]] || return 1
  writable=$(find "$directory" -xdev -perm /022 -print -quit) || return 1
  [[ -z "$writable" ]] || return 1
  unreadable=$(find "$directory" -xdev -type f ! -perm -004 -print -quit) || return 1
  [[ -z "$unreadable" ]] || return 1
  unreadable=$(find "$directory" -xdev -type d ! -perm -001 -print -quit) || return 1
  [[ -z "$unreadable" ]]
}

validate_legacy_release() {
  local directory=$1 sha=$2 marker owner mode writable symlink unexpected_owner unreadable
  [[ ! -L "$directory" && -d "$directory" && -f "$directory/index.html" && -f "$directory/.novyra-release" ]] || return 1
  [[ ! -e "$directory/backend" && ! -e "$directory/.venv" ]] || return 1
  IFS= read -r marker < "$directory/.novyra-release" || return 1
  [[ "$marker" == "$sha" ]] || return 1
  symlink=$(find "$directory" -xdev -type l -print -quit) || return 1
  [[ -z "$symlink" ]] || return 1
  read -r owner mode < <(stat -c '%u %a' "$directory") || return 1
  [[ "$owner" == "$EXPECTED_OWNER" ]] || return 1
  (( (8#$mode & 0022) == 0 )) || return 1
  unexpected_owner=$(find "$directory" -xdev ! -uid "$EXPECTED_OWNER" -print -quit) || return 1
  [[ -z "$unexpected_owner" ]] || return 1
  writable=$(find "$directory" -xdev -perm /022 -print -quit) || return 1
  [[ -z "$writable" ]] || return 1
  unreadable=$(find "$directory" -xdev -type f ! -perm -004 -print -quit) || return 1
  [[ -z "$unreadable" ]] || return 1
  unreadable=$(find "$directory" -xdev -type d ! -perm -001 -print -quit) || return 1
  [[ -z "$unreadable" ]]
}

read_link_target() {
  local path=$1 target sha
  [[ -L "$path" ]] || return 1
  target=$(readlink -- "$path") || return 1
  [[ "$target" =~ ^releases/release-([0-9a-fA-F]{40,64})$ ]] || return 1
  sha=${BASH_REMATCH[1]}
  validate_release "$BASE_DIR/$target" "$sha" || validate_legacy_release "$BASE_DIR/$target" "$sha" || return 1
  printf '%s\n' "$target"
}

set_link() {
  local path=$1 target=$2 temp="$BASE_DIR/.link.tmp.$$"
  [[ ! -e "$temp" && ! -L "$temp" ]] || return 1
  ln -s -- "$target" "$temp" || return 1
  mv -Tf -- "$temp" "$path" || { rm -f -- "$temp"; return 1; }
}

write_maintenance() {
  local temp
  temp=$(mktemp "$BASE_DIR/.maintenance.tmp.XXXXXX") || return 1
  chmod 0644 "$temp" && mv -f -- "$temp" "$MAINTENANCE_FILE" || {
    rm -f -- "$temp"
    return 1
  }
}

remove_maintenance() { rm -f -- "$MAINTENANCE_FILE"; }

nginx_start_or_reload() {
  if systemctl is-active --quiet "$NGINX_SERVICE"; then systemctl reload "$NGINX_SERVICE"; else systemctl start "$NGINX_SERVICE"; fi
}

health_backend_direct() {
  local payload
  systemctl is-active --quiet "$SERVICE" || return 1
  payload=$(curl --fail --silent --show-error --max-time 6 http://127.0.0.1:8765/api/v1/health) || return 1
  python3 -c 'import json,sys; d=json.load(sys.stdin); sys.exit(0 if d.get("data",{}).get("status")=="ok" and d.get("meta",{}).get("api_version")=="v1" else 1)' <<< "$payload"
}

health_frontend_and_proxy() {
  systemctl is-active --quiet "$NGINX_SERVICE" || return 1
  curl --fail --silent --show-error --max-time 6 http://127.0.0.1:8088/ >/dev/null || return 1
  curl --fail --silent --show-error --max-time 6 http://127.0.0.1:8088/api/v1/health | python3 -c 'import json,sys; d=json.load(sys.stdin); sys.exit(0 if d.get("data",{}).get("status")=="ok" else 1)'
}

health_frontend_only() {
  systemctl is-active --quiet "$NGINX_SERVICE" || return 1
  curl --fail --silent --show-error --max-time 6 http://127.0.0.1:8088/ >/dev/null
}

FAILED_OLD_CURRENT=''
FAILED_OLD_PREVIOUS=''
FAILED_HAD_CURRENT=0
FAILED_HAD_PREVIOUS=0
ACTIVATION_STARTED=0

recover_previous() {
  local recovered=1 maintenance_set=1
  if ! write_maintenance; then
    if [[ -f "$MAINTENANCE_FILE" && ! -L "$MAINTENANCE_FILE" ]]; then
      printf '[NOVYRA release] WARNING: maintenance marker refresh failed; the existing guard remains active.\n' >&2
    else
      maintenance_set=0
      printf '[NOVYRA release] CRITICAL: maintenance guard is unavailable; restoring release pointers and service state under the deployment lock, but mixed-version responses cannot be ruled out.\n' >&2
    fi
  fi
  if (( FAILED_HAD_CURRENT )); then
    set_link "$CURRENT_LINK" "$FAILED_OLD_CURRENT" || recovered=0
  else
    rm -f -- "$CURRENT_LINK" || recovered=0
  fi
  if (( FAILED_HAD_PREVIOUS )); then
    set_link "$PREVIOUS_LINK" "$FAILED_OLD_PREVIOUS" || recovered=0
  else
    rm -f -- "$PREVIOUS_LINK" || recovered=0
  fi
  if (( FAILED_HAD_CURRENT )); then
    if [[ -x "$BASE_DIR/$FAILED_OLD_CURRENT/.venv/bin/python" ]]; then
      systemctl restart "$SERVICE" || recovered=0
      health_backend_direct || recovered=0
    else
      systemctl stop "$SERVICE" || recovered=0
      systemctl disable "$SERVICE" || recovered=0
    fi
  else
    systemctl stop "$SERVICE" || recovered=0
  fi
  nginx_start_or_reload || recovered=0
  if (( maintenance_set )); then remove_maintenance || recovered=0; fi
  if (( FAILED_HAD_CURRENT )); then
    if [[ -x "$BASE_DIR/$FAILED_OLD_CURRENT/.venv/bin/python" ]]; then health_frontend_and_proxy || recovered=0
    else health_frontend_only || recovered=0; fi
  fi
  if (( recovered && maintenance_set )); then
    if (( FAILED_HAD_CURRENT )); then info 'Previous release restored and health checks passed.'
    else info 'Failed release deactivated; there was no previous known-good release to restore.'; fi
    return 0
  fi
  if (( recovered )); then
    printf '[NOVYRA release] CRITICAL: prior release pointers and service were restored, but the maintenance guard was unavailable; verify recovery and client-visible state.\n' >&2
  else
    printf '[NOVYRA release] CRITICAL: automatic recovery was incomplete; inspect systemd, Nginx, and current/previous links.\n' >&2
  fi
  return 1
}

on_exit() {
  local code=$?
  trap - EXIT
  if (( code != 0 && ACTIVATION_STARTED )); then
    printf '[NOVYRA release] Activation failed; attempting automatic recovery.\n' >&2
    recover_previous || code=2
  fi
  exit "$code"
}
trap on_exit EXIT

IS_LEGACY_TARGET=0
if ! validate_release "$NEW_DIR" "$SHA"; then
  validate_legacy_release "$NEW_DIR" "$SHA" || fail 'Staged release is incomplete, has invalid integrity metadata, or unsafe ownership/permissions.'
  IS_LEGACY_TARGET=1
fi

OLD_CURRENT=''
OLD_PREVIOUS=''
HAD_CURRENT=0
HAD_PREVIOUS=0
if [[ -L "$CURRENT_LINK" ]]; then OLD_CURRENT=$(read_link_target "$CURRENT_LINK") || fail 'Current release link is invalid.'; HAD_CURRENT=1
elif [[ -e "$CURRENT_LINK" ]]; then fail 'Current path exists and is not a managed link.'; fi
if [[ -L "$PREVIOUS_LINK" ]]; then OLD_PREVIOUS=$(read_link_target "$PREVIOUS_LINK") || fail 'Previous release link is invalid.'; HAD_PREVIOUS=1
elif [[ -e "$PREVIOUS_LINK" ]]; then fail 'Previous path exists and is not a managed link.'; fi

if (( HAD_CURRENT )) && [[ "$OLD_CURRENT" == "$NEW_TARGET" ]]; then
  health_backend_direct && health_frontend_and_proxy || fail 'The active release did not pass health checks.'
  info "Release $SHA is already active and healthy."
  exit 0
fi

FAILED_OLD_CURRENT=$OLD_CURRENT
FAILED_OLD_PREVIOUS=$OLD_PREVIOUS
FAILED_HAD_CURRENT=$HAD_CURRENT
FAILED_HAD_PREVIOUS=$HAD_PREVIOUS
ACTIVATION_STARTED=1
write_maintenance || fail 'Could not enter maintenance mode.'
nginx_start_or_reload || fail 'Nginx could not load the validated maintenance-guarded site configuration.'
if (( HAD_CURRENT )); then set_link "$PREVIOUS_LINK" "$OLD_CURRENT" || fail 'Could not preserve the current release as previous.'; fi
set_link "$CURRENT_LINK" "$NEW_TARGET" || fail 'Could not atomically switch the unified release pointer.'
systemctl daemon-reload || fail 'systemd could not reload the release service definition.'
if (( IS_LEGACY_TARGET )); then
  systemctl stop "$SERVICE" || fail 'Could not stop the backend before restoring the legacy frontend-only release.'
  systemctl disable "$SERVICE" || fail 'Could not disable the backend while restoring a frontend-only release.'
else
  systemctl restart "$SERVICE" || fail 'Backend service failed to restart.'
  health_backend_direct || fail 'Backend API/systemd health check failed.'
fi
if (( IS_LEGACY_TARGET )); then validate_legacy_release "$NEW_DIR" "$SHA" || fail 'Legacy release integrity/permission check failed after activation.'
else validate_release "$NEW_DIR" "$SHA" || fail 'Release integrity/permission check failed after activation.'; fi
remove_maintenance || fail 'Could not leave maintenance mode.'
if (( IS_LEGACY_TARGET )); then health_frontend_only || fail 'Frontend/Nginx readiness check failed after restoring the legacy release.'
else health_frontend_and_proxy || fail 'Frontend, Nginx, or proxied API readiness check failed.'; fi
ACTIVATION_STARTED=0
if (( IS_LEGACY_TARGET )); then info "Legacy frontend-only release $SHA is restored and responding; backend API is disabled."
else info "Unified frontend/backend release $SHA is active and healthy."; fi
