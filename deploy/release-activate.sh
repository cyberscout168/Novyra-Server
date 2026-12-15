#!/usr/bin/env bash
set -Eeuo pipefail
IFS=$'\n\t'
umask 077

readonly SERVICE='novyra-backend.service'
readonly NGINX_SERVICE='nginx.service'
SCRIPT_DIR=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)
MANIFEST_TOOL="$SCRIPT_DIR/release-manifest.py"
EXPECTED_OWNER=${NOVYRA_RELEASE_EXPECTED_UID:-0}
CURRENT_PHASE='argument-validation'
ACTIVATION_STARTED=0
RECOVERY_STARTED=0
ORIGINAL_EXIT=0

safe_command() {
  local command_text=${1//$'\n'/ }
  command_text=$(printf '%s' "$command_text" |
    sed -E \
      -e 's#(https?://)[^/@[:space:]]+:[^/@[:space:]]+@#\1[REDACTED]@#g' \
      -e 's/([[:alnum:]_]*(password|passwd|token|secret|authorization)[[:alnum:]_]*[=: ]+)[^[:space:]]+/\1[REDACTED]/Ig' \
      -e 's/(Bearer[[:space:]]+)[^[:space:]]+/\1[REDACTED]/Ig')
  printf '%s' "${command_text:0:240}"
}

report_error() {
  local phase=$1 reason=$2 status=$3 line=$4 command_text
  command_text=$(safe_command "$5")
  printf '[NOVYRA release] ERROR (phase=%s): %s (exit=%s, line=%s, command="%s")\n' \
    "$phase" "$reason" "$status" "$line" "$command_text" >&2
}

info() {
  printf '[NOVYRA release] INFO (phase=%s): %s\n' "$CURRENT_PHASE" "$*"
}

fail() {
  local reason=$1 status=${2:-1} line=${3:-${BASH_LINENO[0]:-$LINENO}}
  local command_text=${4:-validation}
  report_error "$CURRENT_PHASE" "$reason" "$status" "$line" "$command_text"
  exit "$status"
}

test_path_has_symlink_component() {
  local path=$1 component current=''
  local -a components
  IFS='/' read -r -a components <<< "$path"
  for component in "${components[@]}"; do
    [[ -n "$component" ]] || continue
    current="$current/$component"
    [[ ! -L "$current" ]] || return 0
  done
  return 1
}

run_step() {
  local phase=$1 reason=$2 command_text=$3
  local line=${BASH_LINENO[0]:-$LINENO} status
  shift 3
  CURRENT_PHASE=$phase
  if "$@"; then
    return 0
  else
    status=$?
    report_error "$phase" "$reason" "$status" "$line" "$command_text"
    return "$status"
  fi
}

on_error() {
  local status=$1 line=$2 command_text=$3
  trap - ERR
  report_error "$CURRENT_PHASE" 'unexpected shell command failure' "$status" "$line" "$command_text"
  exit "$status"
}

[[ $# -eq 2 ]] || fail 'Usage: release-activate.sh ABSOLUTE_BASE_DIR RELEASE_SHA' 2 "$LINENO" 'argument validation'
[[ "$EXPECTED_OWNER" =~ ^[0-9]+$ ]] || fail 'Expected release owner is invalid.' 1 "$LINENO" 'validate expected owner'
BASE_DIR=$1
SHA=$2
[[ "$BASE_DIR" =~ ^/[A-Za-z0-9._/-]+$ && ! "$BASE_DIR" =~ (^|/)\.\.(/|$) ]] || fail 'Unsafe base directory.' 1 "$LINENO" 'validate base directory'
[[ "$SHA" =~ ^[0-9a-fA-F]{40,64}$ ]] || fail 'Release identifier must be a full Git commit SHA.' 1 "$LINENO" 'validate release identifier'

RELEASES_DIR="$BASE_DIR/releases"
CURRENT_LINK="$BASE_DIR/current"
PREVIOUS_LINK="$BASE_DIR/previous"
MAINTENANCE_FILE="$BASE_DIR/.maintenance"
NEW_TARGET="releases/release-$SHA"
NEW_DIR="$BASE_DIR/$NEW_TARGET"
SYSTEMD_UNIT_FILE=${NOVYRA_SYSTEMD_UNIT_FILE:-/etc/systemd/system/$SERVICE}
VERIFY_UNIT_FILE=${NOVYRA_SYSTEMD_VERIFY_FILE:-$SYSTEMD_UNIT_FILE}
TEST_MODE=${NOVYRA_TEST_MODE:-0}
TEST_ROOT=${NOVYRA_TEST_ROOT:-}
LOCK_DIR='/run/lock'
if [[ "$TEST_MODE" == 1 ]]; then
  CURRENT_PHASE='test-isolation'
  [[ -n "$TEST_ROOT" && -d "$TEST_ROOT" && ! -L "$TEST_ROOT" ]] ||
    fail 'Test mode requires an existing, non-symlink NOVYRA_TEST_ROOT.' 1 "$LINENO" 'validate test root'
  TEST_ROOT=$(cd -- "$TEST_ROOT" && pwd -P)
  [[ "$BASE_DIR" == "$TEST_ROOT" || "$BASE_DIR" == "$TEST_ROOT"/* ]] ||
    fail 'Test-mode base directory is outside NOVYRA_TEST_ROOT.' 1 "$LINENO" 'validate test base directory'
  if test_path_has_symlink_component "$BASE_DIR"; then
    fail 'Test-mode base directory contains a symlink component.' 1 "$LINENO" 'validate test base path'
  fi
  [[ -n "${NOVYRA_LOCK_DIR:-}" ]] ||
    fail 'Test lock directory must be explicit.' 1 "$LINENO" 'validate test lock directory'
  LOCK_DIR=$NOVYRA_LOCK_DIR
  [[ "$LOCK_DIR" == "$TEST_ROOT/locks" ]] ||
    fail 'Test lock directory must be NOVYRA_TEST_ROOT/locks.' 1 "$LINENO" 'validate test lock directory'
  for required_mock in systemctl systemd-analyze nginx curl journalctl ss; do
    mock_path=$(type -P "$required_mock" 2>/dev/null || true)
    [[ -n "$mock_path" && "$mock_path" == "$TEST_ROOT"/* && ! -L "$mock_path" ]] ||
      fail "Test mode requires an isolated $required_mock mock inside NOVYRA_TEST_ROOT." 1 "$LINENO" "resolve $required_mock"
  done
elif [[ "$TEST_MODE" != 0 ]]; then
  fail 'NOVYRA_TEST_MODE must be unset or set to 1.' 1 "$LINENO" 'validate test mode'
fi

LOCK_FILE="$LOCK_DIR/novyra-server-deploy.lock"
LOCK_EXPECTED_OWNER=$EXPECTED_OWNER
if [[ "$TEST_MODE" == 1 ]]; then LOCK_EXPECTED_OWNER=$(id -u); fi

CURRENT_PHASE='preflight'
[[ -d "$BASE_DIR" && ! -L "$BASE_DIR" && -d "$RELEASES_DIR" && ! -L "$RELEASES_DIR" ]] ||
  fail 'Managed base or release directory is absent or unsafe.' 1 "$LINENO" 'validate managed directories'
[[ -f "$MANIFEST_TOOL" && ! -L "$MANIFEST_TOOL" ]] ||
  fail 'Release validation helper is missing or unsafe.' 1 "$LINENO" 'validate release helper'
[[ "$SYSTEMD_UNIT_FILE" =~ ^/[A-Za-z0-9._/-]+$ && ! "$SYSTEMD_UNIT_FILE" =~ (^|/)\.\.(/|$) ]] ||
  fail 'Systemd unit path is unsafe.' 1 "$LINENO" 'validate systemd unit path'
[[ "$VERIFY_UNIT_FILE" =~ ^/[A-Za-z0-9._/-]+$ && ! "$VERIFY_UNIT_FILE" =~ (^|/)\.\.(/|$) ]] ||
  fail 'Systemd verification unit path is unsafe.' 1 "$LINENO" 'validate systemd verification path'

IFS=' ' read -r base_owner base_mode < <(stat -c '%u %a' "$BASE_DIR") ||
  fail 'Cannot inspect managed base-directory permissions.' "$?" "$LINENO" 'stat managed base directory'
[[ "$base_owner" =~ ^[0-9]+$ && "$base_mode" =~ ^[0-7]{3,4}$ ]] ||
  fail 'Managed base-directory metadata is malformed.' 1 "$LINENO" 'parse stat managed base directory'
[[ "$base_owner" == "$EXPECTED_OWNER" ]] ||
  fail 'Managed base directory has unexpected ownership.' 1 "$LINENO" 'validate managed base owner'
(( (8#$base_mode & 0022) == 0 )) ||
  fail 'Managed base directory is group- or world-writable.' 1 "$LINENO" 'validate managed base mode'
IFS=' ' read -r releases_owner releases_mode < <(stat -c '%u %a' "$RELEASES_DIR") ||
  fail 'Cannot inspect managed release-directory permissions.' "$?" "$LINENO" 'stat managed release directory'
[[ "$releases_owner" =~ ^[0-9]+$ && "$releases_mode" =~ ^[0-7]{3,4}$ ]] ||
  fail 'Managed release-directory metadata is malformed.' 1 "$LINENO" 'parse stat managed release directory'
[[ "$releases_owner" == "$EXPECTED_OWNER" ]] ||
  fail 'Managed release directory has unexpected ownership.' 1 "$LINENO" 'validate managed release owner'
(( (8#$releases_mode & 0022) == 0 )) ||
  fail 'Managed release directory is group- or world-writable.' 1 "$LINENO" 'validate managed release mode'

if [[ "$TEST_MODE" == 1 ]]; then
  [[ "$SYSTEMD_UNIT_FILE" == "$TEST_ROOT"/* && "$VERIFY_UNIT_FILE" == "$TEST_ROOT"/* ]] ||
    fail 'Test-mode systemd paths must stay inside NOVYRA_TEST_ROOT.' 1 "$LINENO" 'validate test systemd paths'
  for test_path in "$SYSTEMD_UNIT_FILE" "$VERIFY_UNIT_FILE"; do
    test_parent=${test_path%/*}
    [[ -d "$test_parent" && ! -L "$test_parent" ]] ||
      fail 'Test-mode systemd path has an absent or symlinked parent directory.' 1 "$LINENO" 'validate test systemd parent'
    canonical_parent=$(cd -- "$test_parent" && pwd -P) ||
      fail 'Could not resolve a test-mode systemd parent directory.' 1 "$LINENO" 'resolve test systemd parent'
    [[ "$canonical_parent" == "$TEST_ROOT"/* ]] ||
      fail 'Test-mode systemd path resolves outside NOVYRA_TEST_ROOT.' 1 "$LINENO" 'contain test systemd path'
  done
fi

mkdir -p -- "$LOCK_DIR" || fail 'Could not create deployment lock directory.' "$?" "$LINENO" 'mkdir deployment lock directory'
[[ -d "$LOCK_DIR" && ! -L "$LOCK_DIR" && ! -L "$LOCK_FILE" ]] ||
  fail 'Deployment lock path is not a real directory and regular file path.' 1 "$LINENO" 'validate deployment lock path'
(umask 077; : >> "$LOCK_FILE") ||
  fail 'Could not create deployment lock file.' "$?" "$LINENO" 'create deployment lock'
IFS=' ' read -r lock_owner lock_mode < <(stat -c '%u %a' "$LOCK_FILE") ||
  fail 'Cannot inspect deployment lock ownership or permissions.' "$?" "$LINENO" 'stat deployment lock'
[[ "$lock_owner" == "$LOCK_EXPECTED_OWNER" && "$lock_mode" =~ ^[0-7]{3,4}$ ]] ||
  fail 'Deployment lock has unexpected ownership or mode.' 1 "$LINENO" 'validate deployment lock metadata'
(( (8#$lock_mode & 0022) == 0 )) ||
  fail 'Deployment lock is group- or world-writable.' 1 "$LINENO" 'validate deployment lock mode'
exec 9>>"$LOCK_FILE"
flock -n 9 || fail 'Another NOVYRA release operation is in progress.' "$?" "$LINENO" 'flock deployment lock'

validate_release() {
  local directory=$1 sha=$2
  [[ ! -L "$directory" && -d "$directory" && -f "$directory/index.html" &&
    -f "$directory/backend/app/main.py" && -x "$directory/.venv/bin/python" &&
    -f "$directory/.novyra-release" ]] || return 1
  [[ -f "$directory/.release-manifest.json" || -f "$directory/.release-manifest.sha256" ]] || return 1
  python3 "$MANIFEST_TOOL" verify "$directory" "$sha" "$EXPECTED_OWNER"
}

validate_legacy_release() {
  local directory=$1 sha=$2
  [[ ! -L "$directory" && -d "$directory" && -f "$directory/index.html" &&
    -f "$directory/.novyra-release" ]] || return 1
  [[ ! -e "$directory/backend" && ! -e "$directory/.venv" ]] || return 1
  python3 "$MANIFEST_TOOL" verify-legacy "$directory" "$sha" "$EXPECTED_OWNER"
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
  local path=$1 target=$2 temp="$BASE_DIR/.link.tmp.$$.$RANDOM"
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

remove_maintenance() {
  [[ ! -L "$MAINTENANCE_FILE" ]] || return 1
  rm -f -- "$MAINTENANCE_FILE"
}

nginx_start_or_reload() {
  if systemctl is-active --quiet "$NGINX_SERVICE"; then
    systemctl reload "$NGINX_SERVICE"
  else
    systemctl start "$NGINX_SERVICE"
  fi
}

health_payload_valid() {
  python3 -c 'import json,sys; d=json.load(sys.stdin); sys.exit(0 if isinstance(d,dict) and isinstance(d.get("data"),dict) and d["data"].get("status")=="ok" and isinstance(d.get("meta"),dict) and d["meta"].get("api_version")=="v1" else 1)' \
    <<< "$1" >/dev/null 2>&1
}

sanitize_diagnostics() {
  sed -E \
    -e 's#(https?://)[^/@[:space:]]+:[^/@[:space:]]+@#\1[REDACTED]@#g' \
    -e 's/(Bearer[[:space:]]+)[^[:space:]]+/\1[REDACTED]/Ig' \
    -e 's/((password|passwd|token|secret|authorization|api[_-]?key)[[:alnum:]_.-]*[[:space:]]*[=:][[:space:]]*(Bearer[[:space:]]+|Basic[[:space:]]+)?)[^[:space:],;]+/\1[REDACTED]/Ig' \
    -e 's/("[^"]*(password|passwd|token|secret|authorization|api[_-]?key)[^"]*"[[:space:]]*:[[:space:]]*")[^"]*"/\1[REDACTED]"/Ig'
}

diagnostic_command() {
  local label=$1 output='' status=0
  shift
  if output=$("$@" 2>&1); then
    :
  else
    status=$?
  fi
  printf '[NOVYRA release] DIAGNOSTIC (phase=backend-health): %s (exit=%s)\n' "$label" "$status" >&2
  if [[ -n "$output" ]]; then
    if ! printf '%s\n' "$output" | sanitize_diagnostics >&2; then
      printf '[NOVYRA release] DIAGNOSTIC (phase=backend-health): output sanitization failed.\n' >&2
    fi
  else
    printf '[NOVYRA release] DIAGNOSTIC (phase=backend-health): no output.\n' >&2
  fi
}

backend_health_diagnostics() {
  local last_state=$1 last_health=$2 payload response_code response_body
  printf '[NOVYRA release] WARNING (phase=backend-health): readiness timed out; last service state=%s; last health observation=%s.\n' \
    "$last_state" "$last_health" >&2
  diagnostic_command 'systemctl is-active' systemctl is-active "$SERVICE"
  diagnostic_command 'sanitized systemd properties' systemctl show "$SERVICE" --no-pager \
    --property=LoadState,ActiveState,SubState,Result,ExecMainCode,ExecMainStatus,MainPID,User,Group,WorkingDirectory,FragmentPath,ExecStart
  diagnostic_command 'systemctl status' systemctl status --no-pager --full "$SERVICE"
  if command -v journalctl >/dev/null 2>&1; then
    diagnostic_command 'recent service journal' journalctl --no-pager --output=short-iso -n 80 -u "$SERVICE"
  else
    printf '[NOVYRA release] DIAGNOSTIC (phase=backend-health): journalctl is unavailable.\n' >&2
  fi
  if command -v ss >/dev/null 2>&1; then
    diagnostic_command 'backend listening socket' ss -ltn 'sport = :8765'
  else
    printf '[NOVYRA release] DIAGNOSTIC (phase=backend-health): ss is unavailable.\n' >&2
  fi
  if payload=$(curl --fail --silent --show-error --max-time 2 --write-out $'\n%{http_code}' \
    http://127.0.0.1:8765/api/v1/health 2>&1); then
    response_code=${payload##*$'\n'}
    response_body=${payload%$'\n'*}
    if [[ "$response_code" == 200 ]] && health_payload_valid "$response_body"; then
      printf '[NOVYRA release] DIAGNOSTIC (phase=backend-health): endpoint returned HTTP 200 with the expected health schema.\n' >&2
    else
      printf '[NOVYRA release] DIAGNOSTIC (phase=backend-health): endpoint returned HTTP %s with invalid health JSON/schema; response body withheld.\n' \
        "$response_code" >&2
    fi
  else
    response_code=${payload##*$'\n'}
    if [[ "$response_code" =~ ^[0-9]{3}$ ]]; then
      response_body=${payload%$'\n'*}
      printf '[NOVYRA release] DIAGNOSTIC (phase=backend-health): final health request returned HTTP %s; ' \
        "$response_code" >&2
    else
      response_body=$payload
      printf '[NOVYRA release] DIAGNOSTIC (phase=backend-health): final health request failed: ' >&2
    fi
    if ! printf '%s\n' "$response_body" | sanitize_diagnostics >&2; then
      printf '[NOVYRA release] DIAGNOSTIC (phase=backend-health): health request error sanitization failed.\n' >&2
    fi
  fi
}

health_backend_direct() {
  local timeout=30 deadline active_state='inactive' last_health='service is not active'
  local payload response_code response_body
  local poll_interval=1
  if [[ "$TEST_MODE" == 1 ]]; then timeout=2; fi
  deadline=$((SECONDS + timeout))
  while (( SECONDS < deadline )); do
    active_state=$(systemctl is-active "$SERVICE" 2>/dev/null || true)
    [[ -n "$active_state" ]] || active_state='unknown'
    if [[ "$active_state" == active ]]; then
      if payload=$(curl --fail --silent --max-time 2 --write-out $'\n%{http_code}' \
        http://127.0.0.1:8765/api/v1/health 2>/dev/null); then
        response_code=${payload##*$'\n'}
        response_body=${payload%$'\n'*}
        if [[ "$response_code" == 200 ]] && health_payload_valid "$response_body"; then
          return 0
        fi
        last_health="endpoint returned HTTP $response_code with invalid JSON or an unexpected health schema"
      else
        last_health='health endpoint connection or HTTP request failed'
      fi
    else
      last_health='request not attempted because the service is not active'
    fi
    sleep "$poll_interval"
  done
  backend_health_diagnostics "$active_state" "$last_health"
  return 1
}

health_frontend_and_proxy() {
  local payload
  systemctl is-active --quiet "$NGINX_SERVICE" || return 1
  curl --fail --silent --show-error --max-time 6 http://127.0.0.1:8088/ >/dev/null || return 1
  payload=$(curl --fail --silent --show-error --max-time 6 http://127.0.0.1:8088/api/v1/health) || return 1
  health_payload_valid "$payload"
}

health_frontend_only() {
  systemctl is-active --quiet "$NGINX_SERVICE" || return 1
  curl --fail --silent --show-error --max-time 6 http://127.0.0.1:8088/ >/dev/null
}

FAILED_OLD_CURRENT=''
FAILED_OLD_PREVIOUS=''
FAILED_HAD_CURRENT=0
FAILED_HAD_PREVIOUS=0

recovery_step() {
  local reason=$1 command_text=$2 line=${BASH_LINENO[0]:-$LINENO} status
  shift 2
  if "$@"; then
    return 0
  else
    status=$?
    report_error 'recovery' "$reason" "$status" "$line" "$command_text"
    return "$status"
  fi
}

recover_previous() {
  local recovered=0 maintenance_available=0 old_dir=''
  CURRENT_PHASE='recovery'
  if recovery_step 'could not re-establish maintenance mode' 'write maintenance marker' write_maintenance; then
    maintenance_available=1
  elif [[ -f "$MAINTENANCE_FILE" && ! -L "$MAINTENANCE_FILE" ]]; then
    maintenance_available=1
    printf '[NOVYRA release] WARNING (phase=recovery): existing maintenance marker remains active.\n' >&2
  else
    report_error 'recovery' 'maintenance guard is unavailable; continuing pointer and service recovery without response isolation' 1 "$LINENO" 'write maintenance marker'
  fi

  if (( FAILED_HAD_CURRENT )); then
    recovery_step 'could not restore current release pointer' "restore current -> $FAILED_OLD_CURRENT" \
      set_link "$CURRENT_LINK" "$FAILED_OLD_CURRENT" || recovered=1
  else
    recovery_step 'could not remove first-install current pointer' 'remove current pointer' rm -f -- "$CURRENT_LINK" || recovered=1
  fi
  if (( FAILED_HAD_PREVIOUS )); then
    recovery_step 'could not restore previous release pointer' "restore previous -> $FAILED_OLD_PREVIOUS" \
      set_link "$PREVIOUS_LINK" "$FAILED_OLD_PREVIOUS" || recovered=1
  else
    recovery_step 'could not remove first-install previous pointer' 'remove previous pointer' rm -f -- "$PREVIOUS_LINK" || recovered=1
  fi
  recovery_step 'systemd daemon reload failed during recovery' 'systemctl daemon-reload' systemctl daemon-reload || recovered=1

  if (( FAILED_HAD_CURRENT )); then
    old_dir="$BASE_DIR/$FAILED_OLD_CURRENT"
    if [[ -x "$old_dir/.venv/bin/python" ]]; then
      recovery_step 'previous backend restart failed' "systemctl restart $SERVICE" systemctl restart "$SERVICE" || recovered=1
      recovery_step 'previous backend health check failed' 'health_backend_direct' health_backend_direct || recovered=1
    else
      recovery_step 'could not stop backend for legacy release recovery' "systemctl stop $SERVICE" systemctl stop "$SERVICE" || recovered=1
      recovery_step 'could not disable backend for legacy release recovery' "systemctl disable $SERVICE" systemctl disable "$SERVICE" || recovered=1
      if systemctl is-active --quiet "$SERVICE"; then
        report_error 'recovery' 'backend remained active for legacy release' 1 "$LINENO" "systemctl is-active $SERVICE"
        recovered=1
      fi
    fi
  else
    recovery_step 'could not stop backend after failed first install' "systemctl stop $SERVICE" systemctl stop "$SERVICE" || recovered=1
    if systemctl is-active --quiet "$SERVICE"; then
      report_error 'recovery' 'backend remained active without an active release' 1 "$LINENO" "systemctl is-active $SERVICE"
      recovered=1
    fi
  fi

  recovery_step 'Nginx configuration validation failed during recovery' 'nginx -t' nginx -t || recovered=1
  recovery_step 'Nginx reload failed during recovery' "nginx_start_or_reload ($NGINX_SERVICE)" nginx_start_or_reload || recovered=1
  if systemctl is-active --quiet "$NGINX_SERVICE"; then
    :
  else
    report_error 'recovery' 'Nginx is not active after recovery' 1 "$LINENO" "systemctl is-active $NGINX_SERVICE"
    recovered=1
  fi

  if (( FAILED_HAD_CURRENT )); then
    if ! read_link_target "$CURRENT_LINK" >/dev/null; then
      report_error 'recovery' 'restored current release failed integrity validation' 1 "$LINENO" 'validate current release pointer'
      recovered=1
    fi
  elif [[ -e "$CURRENT_LINK" || -L "$CURRENT_LINK" ]]; then
    report_error 'recovery' 'current pointer exists after failed first installation' 1 "$LINENO" 'validate absent current pointer'
    recovered=1
  fi

  if (( recovered == 0 && maintenance_available == 1 && FAILED_HAD_CURRENT )); then
    if recovery_step 'could not exit maintenance mode after verified recovery' 'remove maintenance marker' remove_maintenance; then
      if [[ -x "$old_dir/.venv/bin/python" ]]; then
        recovery_step 'recovered frontend or proxied API health check failed' 'health_frontend_and_proxy' health_frontend_and_proxy || recovered=1
      else
        recovery_step 'recovered legacy frontend health check failed' 'health_frontend_only' health_frontend_only || recovered=1
      fi
      if (( recovered != 0 )); then
        recovery_step 'could not re-enter maintenance after failed final recovery check' 'write maintenance marker' write_maintenance || true
      fi
    else
      recovered=1
    fi
  fi

  if (( recovered == 0 && maintenance_available == 1 && FAILED_HAD_CURRENT )); then
    info 'Automatic recovery succeeded; the previous release is healthy.'
    return 0
  fi
  if (( recovered == 0 && maintenance_available == 1 && !FAILED_HAD_CURRENT )); then
    info 'First-install failure was safely deactivated; no previous release exists and maintenance remains active.'
    return 0
  fi
  report_error 'recovery' 'automatic recovery is incomplete; preserve both releases and inspect pointers, systemd, Nginx, and the installer log' 1 "$LINENO" 'verify recovery state'
  return 1
}

on_exit() {
  local status=$?
  trap - EXIT ERR INT TERM
  if (( status != 0 && ACTIVATION_STARTED && !RECOVERY_STARTED )); then
    ORIGINAL_EXIT=$status
    RECOVERY_STARTED=1
    printf '[NOVYRA release] WARNING (phase=recovery): activation failed; attempting automatic recovery.\n' >&2
    if ! recover_previous; then
      printf '[NOVYRA release] CRITICAL (phase=recovery): recovery failed; original activation exit status %s is preserved.\n' "$ORIGINAL_EXIT" >&2
    fi
    status=$ORIGINAL_EXIT
  fi
  exit "$status"
}

on_signal() {
  local signal_name=$1 status=$2 line=$3
  report_error "$CURRENT_PHASE" "activation interrupted by $signal_name" "$status" "$line" "signal $signal_name"
  exit "$status"
}

trap 'on_error "$?" "$LINENO" "$BASH_COMMAND"' ERR
trap on_exit EXIT
trap 'on_signal INT 130 "$LINENO"' INT
trap 'on_signal TERM 143 "$LINENO"' TERM

CURRENT_PHASE='release-validation'
if ! validate_release "$NEW_DIR" "$SHA"; then
  if validate_legacy_release "$NEW_DIR" "$SHA"; then
    IS_LEGACY_TARGET=1
  else
    fail 'Staged release is incomplete, has invalid integrity metadata, or unsafe ownership/permissions.' 1 "$LINENO" "validate release and manifest $SHA"
  fi
else
  IS_LEGACY_TARGET=0
fi

CURRENT_PHASE='systemd-validation'
[[ -f "$SYSTEMD_UNIT_FILE" && ! -L "$SYSTEMD_UNIT_FILE" ]] ||
  fail "Backend systemd unit is missing or unsafe: $SERVICE." 1 "$LINENO" "test -f $SYSTEMD_UNIT_FILE"
[[ -f "$VERIFY_UNIT_FILE" && ! -L "$VERIFY_UNIT_FILE" ]] ||
  fail 'Systemd verification unit is missing or unsafe.' 1 "$LINENO" "test -f $VERIFY_UNIT_FILE"
run_step 'systemd-validation' 'systemd unit verification failed' "systemd-analyze verify $SERVICE" \
  systemd-analyze verify "$VERIFY_UNIT_FILE" || exit $?

CURRENT_PHASE='nginx-validation'
run_step 'nginx-validation' 'Nginx configuration validation failed' 'nginx -t' nginx -t || exit $?

CURRENT_PHASE='pointer-validation'
OLD_CURRENT=''
OLD_PREVIOUS=''
HAD_CURRENT=0
HAD_PREVIOUS=0
if [[ -L "$CURRENT_LINK" ]]; then
  OLD_CURRENT=$(read_link_target "$CURRENT_LINK") ||
    fail 'Current release link is invalid.' 1 "$LINENO" 'validate current release pointer'
  HAD_CURRENT=1
elif [[ -e "$CURRENT_LINK" ]]; then
  fail 'Current path exists and is not a managed link.' 1 "$LINENO" 'validate current release path'
fi
if [[ -L "$PREVIOUS_LINK" ]]; then
  OLD_PREVIOUS=$(read_link_target "$PREVIOUS_LINK") ||
    fail 'Previous release link is invalid.' 1 "$LINENO" 'validate previous release pointer'
  HAD_PREVIOUS=1
elif [[ -e "$PREVIOUS_LINK" ]]; then
  fail 'Previous path exists and is not a managed link.' 1 "$LINENO" 'validate previous release path'
fi

if (( HAD_CURRENT )) && [[ "$OLD_CURRENT" == "$NEW_TARGET" ]]; then
  run_step 'final-health' 'The active release did not pass health checks' 'health_backend_direct' health_backend_direct || exit $?
  run_step 'final-health' 'The active release did not pass frontend and proxy health checks' \
    'health_frontend_and_proxy' health_frontend_and_proxy || exit $?
  info "Release $SHA is already active and healthy."
  exit 0
fi

FAILED_OLD_CURRENT=$OLD_CURRENT
FAILED_OLD_PREVIOUS=$OLD_PREVIOUS
FAILED_HAD_CURRENT=$HAD_CURRENT
FAILED_HAD_PREVIOUS=$HAD_PREVIOUS
ACTIVATION_STARTED=1

run_step 'maintenance-entry' 'Could not enter maintenance mode' 'write_maintenance' write_maintenance || exit $?
run_step 'maintenance-nginx' 'Nginx could not load the maintenance-guarded configuration' \
  "nginx_start_or_reload ($NGINX_SERVICE)" nginx_start_or_reload || exit $?
if (( HAD_CURRENT )); then
  run_step 'pointer-preservation' 'Could not preserve the current release as previous' \
    "set previous -> $OLD_CURRENT" set_link "$PREVIOUS_LINK" "$OLD_CURRENT" || exit $?
fi
run_step 'pointer-switch' 'Could not atomically switch the unified release pointer' \
  "set current -> $NEW_TARGET" set_link "$CURRENT_LINK" "$NEW_TARGET" || exit $?
run_step 'systemd-reload' 'systemd could not reload the release service definition' \
  'systemctl daemon-reload' systemctl daemon-reload || exit $?
run_step 'systemd-validation' 'Installed systemd unit verification failed after pointer switch' \
  "systemd-analyze verify $SERVICE" systemd-analyze verify "$SYSTEMD_UNIT_FILE" || exit $?

if (( IS_LEGACY_TARGET )); then
  run_step 'backend-stop' 'Could not stop backend while restoring the legacy frontend-only release' \
    "systemctl stop $SERVICE" systemctl stop "$SERVICE" || exit $?
  run_step 'backend-disable' 'Could not disable backend while restoring the legacy frontend-only release' \
    "systemctl disable $SERVICE" systemctl disable "$SERVICE" || exit $?
else
  run_step 'backend-restart' 'Backend service failed to restart' \
    "systemctl restart $SERVICE" systemctl restart "$SERVICE" || exit $?
  run_step 'backend-health' 'Backend API or systemd health check failed' 'health_backend_direct' health_backend_direct || exit $?
fi

CURRENT_PHASE='release-validation'
if (( IS_LEGACY_TARGET )); then
  validate_legacy_release "$NEW_DIR" "$SHA" ||
    fail 'Legacy release integrity or permission check failed after activation.' 1 "$LINENO" "verify legacy release $SHA"
else
  validate_release "$NEW_DIR" "$SHA" ||
    fail 'Release integrity or permission check failed after activation.' 1 "$LINENO" "verify release $SHA"
fi

run_step 'nginx-validation' 'Nginx configuration validation failed after pointer switch' 'nginx -t' nginx -t || exit $?
run_step 'nginx-reload' 'Nginx failed to reload the validated release configuration' \
  "nginx_start_or_reload ($NGINX_SERVICE)" nginx_start_or_reload || exit $?
run_step 'maintenance-exit' 'Could not leave maintenance mode after activation' \
  'remove_maintenance' remove_maintenance || exit $?
if (( IS_LEGACY_TARGET )); then
  run_step 'final-health' 'Frontend readiness check failed after legacy activation' \
    'health_frontend_only' health_frontend_only || exit $?
else
  run_step 'final-health' 'Frontend or reverse-proxy health check failed after activation' \
    'health_frontend_and_proxy' health_frontend_and_proxy || exit $?
fi

ACTIVATION_STARTED=0
CURRENT_PHASE='complete'
if (( IS_LEGACY_TARGET )); then
  info "Legacy frontend-only release $SHA is restored and responding; backend API is disabled."
else
  info "Unified frontend/backend release $SHA is active and healthy."
fi
