#!/usr/bin/env bash
set -Eeuo pipefail
IFS=$'\n\t'

SCRIPT_DIR=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)
PROJECT_DIR=$(cd -- "$SCRIPT_DIR/.." && pwd -P)
BASH_BIN=${BASH:-bash}
TEST_ROOT=$(mktemp -d "${TMPDIR:-/tmp}/novyra-installer-tests.XXXXXX")
REMOTE_DIR="$TEST_ROOT/origin.git"
SEED_DIR="$TEST_ROOT/seed"
MOCK_BIN="$TEST_ROOT/bin"
INSTALL_ROOT="$TEST_ROOT/install"
REAL_MKTEMP=$(command -v mktemp)
REAL_MV=$(command -v mv)
REAL_PYTHON3=$(command -v python3 || true)

cleanup() {
  case "$TEST_ROOT" in
    "${TMPDIR:-/tmp}"/novyra-installer-tests.*) rm -rf -- "$TEST_ROOT" ;;
    *) printf 'Refusing to remove unexpected test path: %s\n' "$TEST_ROOT" >&2; return 1 ;;
  esac
}
trap cleanup EXIT

fail() { printf 'FAIL: %s\n' "$*" >&2; exit 1; }
pass() { printf 'PASS: %s\n' "$*"; }

expect_exit() {
  local expected=$1 label=$2
  shift 2
  local output status
  set +e
  output=$("$BASH_BIN" "$PROJECT_DIR/install.sh" "$@" 2>&1)
  status=$?
  set -e
  if [[ "$status" -ne "$expected" ]]; then
    printf '%s\n' "$output" >&2
    fail "$label: expected exit $expected, got $status"
  fi
  printf '%s\n' "$output"
}

run_activation_helper() {
  local sha=$1 lock_dir=${2:-"$TEST_ROOT/locks"}
  NOVYRA_TEST_MODE=1 \
    NOVYRA_TEST_ROOT="$TEST_ROOT" \
    NOVYRA_RELEASE_EXPECTED_UID="$(id -u)" \
    NOVYRA_LOCK_DIR="$lock_dir" \
    NOVYRA_SYSTEMD_UNIT_FILE="$TEST_ROOT/systemd/novyra-backend.service" \
    NOVYRA_SYSTEMD_VERIFY_FILE="$TEST_ROOT/systemd-verify/novyra-backend.service" \
    "$BASH_BIN" "$INSTALL_ROOT/repository/deploy/release-activate.sh" "$INSTALL_ROOT" "$sha"
}

expect_helper_exit() {
  local expected=$1 sha=$2 label=$3 lock_dir=${4:-"$TEST_ROOT/locks"}
  local output status
  set +e
  output=$(run_activation_helper "$sha" "$lock_dir" 2>&1)
  status=$?
  set -e
  if [[ "$status" -ne "$expected" ]]; then
    printf '%s\n' "$output" >&2
    fail "$label: expected exit $expected, got $status"
  fi
  printf '%s\n' "$output"
}

export NOVYRA_TEST_MODE=1
export NOVYRA_TEST_ROOT="$TEST_ROOT"
export NOVYRA_TEST_OS_ID=debian
export NOVYRA_TEST_ARCH=amd64
export NOVYRA_BASE_DIR="$INSTALL_ROOT"
export NOVYRA_NGINX_AVAILABLE_DIR="$TEST_ROOT/nginx/available"
export NOVYRA_NGINX_ENABLED_DIR="$TEST_ROOT/nginx/enabled"
export NOVYRA_SYSTEMD_UNIT_DIR="$TEST_ROOT/systemd"
export MOCK_BASE_DIR="$INSTALL_ROOT"
export MOCK_LOG="$TEST_ROOT/mock-commands.log"
export MOCK_NGINX_ACTIVE_FILE="$TEST_ROOT/nginx-active"
export MOCK_BACKEND_ACTIVE_FILE="$TEST_ROOT/backend-active"
export PATH="$MOCK_BIN:$PATH"

mkdir -p "$MOCK_BIN" "$SEED_DIR" "$TEST_ROOT/nginx"

cat > "$MOCK_BIN/npm" <<'MOCK_NPM'
#!/usr/bin/env bash
set -euo pipefail
prefix=''
while (($#)); do
  if [[ "$1" == --prefix ]]; then prefix=$2; shift 2; else break; fi
done
action=${1:-}
subaction=${2:-}
printf 'npm %s %s\n' "$action" "$subaction" >> "$MOCK_LOG"
if [[ "$action $subaction" == 'run build' && "${MOCK_NPM_FAIL_BUILD:-0}" == 1 ]]; then
  printf 'mock build failure\n' >&2
  exit 23
fi
if [[ "$action $subaction" == 'run build' ]]; then
  sha=$(git -C "$prefix" rev-parse HEAD)
  rm -rf -- "$prefix/dist"
  mkdir -p "$prefix/dist/assets"
  printf '<html><body>demo %s</body></html>\n' "$sha" > "$prefix/dist/index.html"
  printf 'sample asset\n' > "$prefix/dist/assets/app.js"
fi
MOCK_NPM

cat > "$MOCK_BIN/nginx" <<'MOCK_NGINX'
#!/usr/bin/env bash
set -euo pipefail
printf 'nginx %s\n' "$*" >> "$MOCK_LOG"
if [[ "${1:-}" == -t && "${MOCK_NGINX_FAIL_TEST:-0}" == 1 ]]; then
  printf 'mock nginx config failure\n' >&2
  exit 1
fi
MOCK_NGINX

cat > "$MOCK_BIN/systemd-analyze" <<'MOCK_SYSTEMD_ANALYZE'
#!/usr/bin/env bash
set -euo pipefail
printf 'systemd-analyze %s\n' "$*" >> "$MOCK_LOG"
if [[ "${MOCK_SYSTEMD_ANALYZE_FAIL:-0}" == 1 ]]; then
  printf 'mock systemd unit verification failure\n' >&2
  exit 1
fi
MOCK_SYSTEMD_ANALYZE

cat > "$MOCK_BIN/systemctl" <<'MOCK_SYSTEMCTL'
#!/usr/bin/env bash
set -euo pipefail
printf 'systemctl %s\n' "$*" >> "$MOCK_LOG"
action=${1:-}
shift || true
[[ "${1:-}" == --quiet ]] && shift
unit=${1:-}
case "$action" in
  is-active)
    case "$unit" in
      nginx|nginx.service) [[ -f "$MOCK_NGINX_ACTIVE_FILE" ]] ;;
      novyra-backend.service) [[ -f "$MOCK_BACKEND_ACTIVE_FILE" ]] ;;
      *) exit 1 ;;
    esac
    ;;
  is-enabled) [[ -f "$MOCK_BASE_DIR/systemd-enabled" ]] ;;
  enable) touch "$MOCK_BASE_DIR/systemd-enabled" ;;
  disable) rm -f -- "$MOCK_BASE_DIR/systemd-enabled" ;;
  show)
    printf 'LoadState=loaded\nActiveState=%s\nSubState=running\nResult=success\nUser=novyra\nGroup=novyra\nWorkingDirectory=%s\nFragmentPath=novyra-backend.service\nExecStart=/release/.venv/bin/python -m backend.app\n' \
      "$([[ -f "$MOCK_BACKEND_ACTIVE_FILE" ]] && printf active || printf inactive)" "$MOCK_BASE_DIR/current"
    ;;
  status) printf 'mock novyra-backend.service status\n' ;;
  daemon-reload) ;;
  start|restart)
    case "$unit" in
      novyra-backend.service)
        if [[ "$action" == restart && "${MOCK_SYSTEMCTL_INTERRUPT_ON_RESTART:-0}" == 1 &&
              ! -e "$MOCK_ROOT/systemctl-interrupted" ]]; then
          touch "$MOCK_ROOT/systemctl-interrupted"
          touch "$MOCK_BACKEND_ACTIVE_FILE"
          kill -TERM "$PPID"
          exit 0
        fi
        if [[ "$action" == restart && "${MOCK_SYSTEMCTL_FAIL_BACKEND_RESTART_ALWAYS:-0}" == 1 ]]; then
          exit 1
        fi
        if [[ "$action" == restart && "${MOCK_SYSTEMCTL_FAIL_BACKEND_RESTART:-0}" == 1 && ! -e "$MOCK_ROOT/backend-restart-failed" ]]; then
          touch "$MOCK_ROOT/backend-restart-failed"
          exit 1
        fi
        touch "$MOCK_BACKEND_ACTIVE_FILE"
        ;;
      nginx|nginx.service) touch "$MOCK_NGINX_ACTIVE_FILE" ;;
      *) exit 2 ;;
    esac
    ;;
  stop) rm -f -- "$MOCK_BACKEND_ACTIVE_FILE" ;;
  reload)
    if [[ "${MOCK_SYSTEMCTL_FAIL_RELOAD:-0}" == 1 && ! -e "$MOCK_ROOT/nginx-reload-failed" ]]; then
      touch "$MOCK_ROOT/nginx-reload-failed"
      exit 1
    fi
    [[ "$unit" == nginx || "$unit" == nginx.service ]] || exit 2
    if [[ "${MOCK_REQUIRE_NGINX_CLEANUP_RELOAD:-0}" == 1 &&
          ! -e "$NOVYRA_NGINX_AVAILABLE_DIR/novyra-server.conf" &&
          ! -L "$NOVYRA_NGINX_ENABLED_DIR/novyra-server.conf" ]]; then
      touch "$MOCK_ROOT/nginx-cleanup-reloaded"
    fi
    touch "$MOCK_NGINX_ACTIVE_FILE"
    ;;
  *) exit 2 ;;
esac
MOCK_SYSTEMCTL

cat > "$MOCK_BIN/mv" <<'MOCK_MV'
#!/usr/bin/env bash
set -euo pipefail
destination=${@: -1}
if [[ "$destination" == "$MOCK_BASE_DIR/current" &&
      "${MOCK_MV_FAIL_CURRENT_SWITCH:-0}" == 1 &&
      ! -e "$MOCK_ROOT/current-switch-failed" ]]; then
  touch "$MOCK_ROOT/current-switch-failed"
  printf 'mock atomic current pointer switch failure\n' >&2
  exit 1
fi
exec "$REAL_MV" "$@"
MOCK_MV

cat > "$MOCK_BIN/python3" <<'MOCK_PYTHON'
#!/usr/bin/env bash
set -euo pipefail
if [[ "${1:-}" == -c ]]; then
  case "${2:-}" in
    *sys.version_info*) printf '3.11\n' ;;
    *"import json"*)
      health_payload=$(cat)
      [[ "$health_payload" == *'"status":"ok"'* && "$health_payload" == *'"api_version":"v1"'* ]]
      ;;
    *"from backend.app.main"*) ;;
    *) exit 0 ;;
  esac
elif [[ "${1:-}" == -m && "${2:-}" == venv ]]; then
  if [[ "${3:-}" == --copies ]]; then venv_dir=$4; else venv_dir=$3; fi
  mkdir -p "$venv_dir/bin" "$venv_dir/lib"
  if [[ "${MOCK_VENV_LIB64_TYPE:-symlink}" == directory ]]; then
    mkdir "$venv_dir/lib64"
  else
    ln -s lib "$venv_dir/lib64"
  fi
  cat > "$venv_dir/bin/python" <<'VENV_PYTHON'
#!/usr/bin/env bash
exit 0
VENV_PYTHON
  chmod +x "$venv_dir/bin/python"
elif [[ "${1:-}" == */release-manifest.py ]]; then
  [[ -n "$REAL_PYTHON3" ]] || exit 1
  exec "$REAL_PYTHON3" "$@"
elif [[ "${1:-}" == - ]]; then
  cat >/dev/null
fi
MOCK_PYTHON

cat > "$MOCK_BIN/curl" <<'MOCK_CURL'
#!/usr/bin/env bash
set -euo pipefail
write_out=0
for arg in "$@"; do
  [[ "$arg" != --write-out ]] || write_out=1
  url=$arg
done
if [[ "$url" == */api/v1/health ]]; then
  health_call_count=0
  [[ ! -f "$MOCK_ROOT/health-call-count" ]] || health_call_count=$(<"$MOCK_ROOT/health-call-count")
  health_call_count=$((health_call_count + 1))
  printf '%s\n' "$health_call_count" > "$MOCK_ROOT/health-call-count"
  if [[ "${MOCK_CURL_FAIL_HEALTH_FIRST_N:-0}" =~ ^[0-9]+$ ]] &&
     (( health_call_count <= MOCK_CURL_FAIL_HEALTH_FIRST_N )); then
    printf 'mock backend not ready yet\n' >&2
    [[ "$write_out" -ne 1 ]] || printf '\n000'
    exit 22
  fi
  if [[ "${MOCK_CURL_INVALID_HEALTH:-0}" == 1 ]]; then
    printf '{"data":{"status":"degraded"},"meta":{"api_version":"v1"}}\n'
    [[ "$write_out" -ne 1 ]] || printf '200'
    exit 0
  fi
fi
if [[ "$url" == */8088/ && "${MOCK_CURL_FAIL_FRONTEND:-0}" == 1 && ! -e "$MOCK_ROOT/frontend-failed" ]]; then
  touch "$MOCK_ROOT/frontend-failed"
  exit 22
fi
case "$url" in
  */api/v1/health)
    printf '{"data":{"status":"ok"},"meta":{"api_version":"v1"}}\n'
    [[ "$write_out" -ne 1 ]] || printf '200'
    ;;
  *) printf '<html><body>NOVYRA fixture</body></html>\n' ;;
esac
MOCK_CURL
cat > "$MOCK_BIN/journalctl" <<'MOCK_JOURNALCTL'
#!/usr/bin/env bash
set -euo pipefail
printf 'journalctl %s\n' "$*" >> "$MOCK_LOG"
printf 'mock journal token=mock-secret-marker Authorization: Bearer mock-bearer {"token":"json-secret-marker"}\n'
MOCK_JOURNALCTL
cat > "$MOCK_BIN/ss" <<'MOCK_SS'
#!/usr/bin/env bash
set -euo pipefail
printf 'ss %s\n' "$*" >> "$MOCK_LOG"
printf 'State Recv-Q Send-Q Local Address:Port Peer Address:Port\n'
MOCK_SS
cat > "$MOCK_BIN/mktemp" <<'MOCK_MKTEMP'
#!/usr/bin/env bash
set -euo pipefail
if [[ "${1:-}" == "$MOCK_BASE_DIR/.maintenance.tmp.XXXXXX" ]]; then
  if [[ "${MOCK_MKTEMP_FAIL_MAINTENANCE_ONCE:-0}" == 1 && -e "$MOCK_ROOT/maintenance-created" && ! -e "$MOCK_ROOT/maintenance-failed" ]]; then
    touch "$MOCK_ROOT/maintenance-failed"
    exit 1
  fi
  touch "$MOCK_ROOT/maintenance-created"
fi
exec "$REAL_MKTEMP" "$@"
MOCK_MKTEMP
chmod +x "$MOCK_BIN/npm" "$MOCK_BIN/nginx" "$MOCK_BIN/systemd-analyze" "$MOCK_BIN/systemctl" "$MOCK_BIN/mv" "$MOCK_BIN/python3" "$MOCK_BIN/curl" "$MOCK_BIN/journalctl" "$MOCK_BIN/ss" "$MOCK_BIN/mktemp"
export MOCK_ROOT="$TEST_ROOT"
export REAL_MKTEMP
export REAL_MV

set +e
isolation_output=$(NOVYRA_TEST_MODE=1 \
  NOVYRA_TEST_ROOT="$TEST_ROOT" \
  NOVYRA_LOCK_DIR=/run/lock \
  PATH="$PATH" \
  "$BASH_BIN" "$PROJECT_DIR/deploy/release-activate.sh" "$TEST_ROOT/no-release" "$(printf 'a%.0s' {1..40})" 2>&1)
isolation_status=$?
set -e
[[ "$isolation_status" -eq 1 &&
   "$isolation_output" == *'phase=test-isolation'* &&
   "$isolation_output" == *'must be NOVYRA_TEST_ROOT/locks'* ]] ||
  fail 'release helper did not refuse a production lock directory in test mode'
pass 'test mode rejects production lock paths before touching managed state'

git init --bare --initial-branch=main "$REMOTE_DIR" >/dev/null
git init --initial-branch=main "$SEED_DIR" >/dev/null
git -C "$SEED_DIR" config user.name 'NOVYRA Installer Test'
git -C "$SEED_DIR" config user.email 'installer-test@example.invalid'
cp "$PROJECT_DIR/install.sh" "$SEED_DIR/install.sh"
mkdir -p "$SEED_DIR/deploy/nginx"
cp "$PROJECT_DIR/deploy/nginx/novyra-server.conf" "$SEED_DIR/deploy/nginx/novyra-server.conf"
mkdir -p "$SEED_DIR/deploy/systemd" "$SEED_DIR/backend/app"
cp "$PROJECT_DIR/deploy/systemd/novyra-backend.service.in" "$SEED_DIR/deploy/systemd/novyra-backend.service.in"
cp "$PROJECT_DIR/deploy/release-activate.sh" "$SEED_DIR/deploy/release-activate.sh"
cp "$PROJECT_DIR/deploy/release-manifest.py" "$SEED_DIR/deploy/release-manifest.py"
printf 'from fastapi import FastAPI\napp = FastAPI()\n' > "$SEED_DIR/backend/app/main.py"
printf '[project]\nname = "novyra-fixture"\nversion = "0.1.0"\nrequires-python = ">=3.11"\n' > "$SEED_DIR/pyproject.toml"
cat > "$SEED_DIR/package.json" <<'PACKAGE'
{"name":"installer-fixture","private":true,"engines":{"node":"^18.0.0 || ^20.0.0 || >=22.0.0"},"scripts":{"typecheck":"true","build":"true"}}
PACKAGE
printf 'first commit\n' > "$SEED_DIR/sample.txt"
git -C "$SEED_DIR" add .
git -C "$SEED_DIR" commit -m 'fixture: initial release' >/dev/null
git -C "$SEED_DIR" remote add origin "$REMOTE_DIR"
git -C "$SEED_DIR" push -u origin main >/dev/null

# Redirect only the installer's official URL to an isolated local bare fixture.
export GIT_CONFIG_COUNT=1
export GIT_CONFIG_KEY_0="url.$REMOTE_DIR.insteadOf"
export GIT_CONFIG_VALUE_0='https://github.com/cyberscout168/Novyra-Server.git'

expect_exit 0 'help' help >/dev/null
pass 'help command'
expect_exit 2 'invalid argument' not-a-command >/dev/null
pass 'invalid argument exit code'
status_before=$(expect_exit 0 'status before install' status)
[[ "$status_before" == *'Active release: not installed'* ]] || fail 'status did not report an absent installation'
pass 'status when not installed'

mkdir "$TEST_ROOT/symlink-target"
if ! ln -s symlink-target "$TEST_ROOT/symlink-probe" 2>/dev/null || [[ ! -L "$TEST_ROOT/symlink-probe" ]] || [[ "$(readlink "$TEST_ROOT/symlink-probe" 2>/dev/null || true)" != symlink-target ]]; then
  printf 'SKIP: full deployment tests require POSIX symlink support; the current host shell/filesystem cannot create/read such links.\n' >&2
  exit 77
fi
rm -f -- "$TEST_ROOT/symlink-probe"

mkdir "$TEST_ROOT/unsafe-base-target"
ln -s unsafe-base-target "$TEST_ROOT/unsafe-base"
set +e
symlink_isolation_output=$(NOVYRA_TEST_MODE=1 \
  NOVYRA_TEST_ROOT="$TEST_ROOT" \
  NOVYRA_LOCK_DIR="$TEST_ROOT/locks" \
  PATH="$PATH" \
  "$BASH_BIN" "$PROJECT_DIR/deploy/release-activate.sh" "$TEST_ROOT/unsafe-base" "$(printf 'a%.0s' {1..40})" 2>&1)
symlink_isolation_status=$?
set -e
[[ "$symlink_isolation_status" -eq 1 &&
   "$symlink_isolation_output" == *'phase=test-isolation'* &&
   "$symlink_isolation_output" == *'contains a symlink component'* ]] ||
  fail 'test helper followed a base-directory symlink'
[[ ! -e "$TEST_ROOT/unsafe-base-target/locks" ]] ||
  fail 'test helper wrote a deployment lock through a base-directory symlink'
pass 'test mode rejects symlinked base paths before touching managed state'

rm -f -- "$MOCK_ROOT/health-call-count"
export MOCK_CURL_FAIL_HEALTH_FIRST_N=1
expect_exit 0 'install with transient backend readiness delay' install >/dev/null
unset MOCK_CURL_FAIL_HEALTH_FIRST_N
FIRST_SHA=$(git -C "$INSTALL_ROOT/repository" rev-parse HEAD)
FIRST_LINK=$(readlink "$INSTALL_ROOT/current")
[[ "$FIRST_LINK" == "releases/release-$FIRST_SHA" ]] || fail 'first install did not activate the built commit'
[[ -f "$INSTALL_ROOT/releases/release-$FIRST_SHA/index.html" ]] || fail 'first release does not contain index.html'
[[ -L "$INSTALL_ROOT/releases/release-$FIRST_SHA/.venv/lib64" ]] || fail 'release-local venv did not preserve its contained lib64 alias'
[[ -L "$TEST_ROOT/nginx/enabled/novyra-server.conf" ]] || fail 'dedicated Nginx site was not enabled'
[[ -f "$TEST_ROOT/logs/installer.log" ]] || fail 'installer did not create its persistent test log'
grep -Eq '^\[[0-9T:+-]+\] \[NOVYRA\] INFO \[phase=' "$TEST_ROOT/logs/installer.log" ||
  fail 'installer log did not contain timestamped phases'
case "$(uname -s)" in
  MINGW*|MSYS*|CYGWIN*) ;;
  *)
    [[ "$(stat -c '%a' "$TEST_ROOT/logs/installer.log")" == 600 ]] ||
      fail 'installer log permissions are not private'
    ;;
esac
[[ -f "$INSTALL_ROOT/.installer.lock" && -f "$TEST_ROOT/locks/novyra-server-deploy.lock" ]] ||
  fail 'installer/helper locks were not contained in the test root'
mkdir "$TEST_ROOT/systemd-verify"
cp "$TEST_ROOT/systemd/novyra-backend.service" "$TEST_ROOT/systemd-verify/novyra-backend.service"
pass 'first install retries transient backend readiness; contained venv symlink validation and health activation pass'

lock_escape=$(expect_helper_exit 1 "$FIRST_SHA" 'test lock isolation' /run/lock)
[[ "$lock_escape" == *'phase=test-isolation'* &&
   "$lock_escape" == *'must be NOVYRA_TEST_ROOT/locks'* ]] ||
  fail 'test helper did not refuse an out-of-root lock directory'
pass 'test helper refuses production lock paths'

saved_unit="$TEST_ROOT/saved-backend.service"
cp "$TEST_ROOT/systemd/novyra-backend.service" "$saved_unit"
rm -f "$TEST_ROOT/systemd/novyra-backend.service"
missing_unit=$(expect_helper_exit 1 "$FIRST_SHA" 'missing backend systemd unit')
[[ "$missing_unit" == *'phase=systemd-validation'* && "$missing_unit" == *'missing or unsafe'* ]] ||
  fail 'missing backend service unit was not reported in the systemd validation phase'
[[ "$(readlink "$INSTALL_ROOT/current")" == "releases/release-$FIRST_SHA" ]] ||
  fail 'missing service unit changed the current release'
mv "$saved_unit" "$TEST_ROOT/systemd/novyra-backend.service"
pass 'missing backend unit fails before release activation'

export MOCK_NGINX_FAIL_TEST=1
helper_nginx_failure=$(expect_helper_exit 1 "$FIRST_SHA" 'activation Nginx configuration failure')
[[ "$helper_nginx_failure" == *'phase=nginx-validation'* &&
   "$helper_nginx_failure" == *'command="nginx -t"'* ]] ||
  fail 'activation did not report the exact Nginx validation failure'
unset MOCK_NGINX_FAIL_TEST
[[ "$(readlink "$INSTALL_ROOT/current")" == "releases/release-$FIRST_SHA" ]] ||
  fail 'Nginx configuration validation changed the active release'
pass 'activation validates Nginx before changing the current pointer'

release_dir="$INSTALL_ROOT/releases/release-$FIRST_SHA"
chmod 0755 "$release_dir"
cp "$release_dir/.release-manifest.json" "$TEST_ROOT/original-manifest.json"
printf 'invalid\n' >> "$release_dir/.release-manifest.json"
chmod 0555 "$release_dir"
invalid_manifest=$(expect_helper_exit 1 "$FIRST_SHA" 'invalid release manifest')
[[ "$invalid_manifest" == *'phase=release-validation'* ]] ||
  fail 'invalid release manifest did not report release-validation phase'
chmod 0755 "$release_dir"
cp "$TEST_ROOT/original-manifest.json" "$release_dir/.release-manifest.json"
chmod 0644 "$release_dir/.release-manifest.json"
chmod 0555 "$release_dir"
[[ "$(readlink "$INSTALL_ROOT/current")" == "releases/release-$FIRST_SHA" ]] ||
  fail 'invalid manifest test changed the current release'
pass 'invalid manifest is rejected before activation'

chmod 0666 "$release_dir/backend/app/main.py"
invalid_permissions=$(expect_helper_exit 1 "$FIRST_SHA" 'invalid release permissions')
[[ "$invalid_permissions" == *'phase=release-validation'* ]] ||
  fail 'invalid release permissions did not report release-validation phase'
chmod 0644 "$release_dir/backend/app/main.py"
[[ "$(readlink "$INSTALL_ROOT/current")" == "releases/release-$FIRST_SHA" ]] ||
  fail 'invalid permissions test changed the current release'
pass 'invalid release permissions are rejected before activation'

chmod 0755 "$release_dir"
rm -f "$release_dir/.venv/lib64"
ln -s /etc/passwd "$release_dir/.venv/lib64"
chmod 0555 "$release_dir"
invalid_symlink=$(expect_helper_exit 1 "$FIRST_SHA" 'invalid virtual-environment symlink')
[[ "$invalid_symlink" == *'phase=release-validation'* ]] ||
  fail 'invalid symlink did not report release-validation phase'
chmod 0755 "$release_dir"
rm -f "$release_dir/.venv/lib64"
ln -s lib "$release_dir/.venv/lib64"
chmod 0555 "$release_dir"
[[ "$(readlink "$INSTALL_ROOT/current")" == "releases/release-$FIRST_SHA" ]] ||
  fail 'invalid symlink test changed the current release'
pass 'escaping symlink is rejected while contained venv symlinks remain valid'

FIRST_FAILURE_ROOT="$TEST_ROOT/first-failure"
mkdir -p "$FIRST_FAILURE_ROOT"
rm -f "$MOCK_BACKEND_ACTIVE_FILE" "$MOCK_ROOT/backend-restart-failed"
set +e
first_failure_output=$(NOVYRA_BASE_DIR="$FIRST_FAILURE_ROOT/install" \
  NOVYRA_NGINX_AVAILABLE_DIR="$FIRST_FAILURE_ROOT/nginx/available" \
  NOVYRA_NGINX_ENABLED_DIR="$FIRST_FAILURE_ROOT/nginx/enabled" \
  NOVYRA_SYSTEMD_UNIT_DIR="$FIRST_FAILURE_ROOT/systemd" \
  MOCK_BASE_DIR="$FIRST_FAILURE_ROOT/install" \
  MOCK_REQUIRE_NGINX_CLEANUP_RELOAD=1 \
  MOCK_SYSTEMCTL_FAIL_BACKEND_RESTART=1 \
  "$BASH_BIN" "$PROJECT_DIR/install.sh" install 2>&1)
first_failure_status=$?
set -e
[[ "$first_failure_status" -eq 7 ]] || fail "first-install activation failure expected exit 7, got $first_failure_status"
[[ ! -e "$FIRST_FAILURE_ROOT/install/current" && ! -L "$FIRST_FAILURE_ROOT/install/current" ]] ||
  fail 'failed first install left a current release pointer'
[[ ! -e "$FIRST_FAILURE_ROOT/install/previous" && ! -L "$FIRST_FAILURE_ROOT/install/previous" ]] ||
  fail 'failed first install created a fake previous release pointer'
[[ -f "$FIRST_FAILURE_ROOT/install/.maintenance" ]] ||
  fail 'failed first install removed maintenance without a known-good release'
[[ ! -e "$FIRST_FAILURE_ROOT/install/systemd-enabled" &&
   ! -e "$FIRST_FAILURE_ROOT/systemd/novyra-backend.service" ]] ||
  fail 'failed first install left a stale backend enablement or unit file'
[[ ! -e "$FIRST_FAILURE_ROOT/nginx/available/novyra-server.conf" &&
   ! -L "$FIRST_FAILURE_ROOT/nginx/enabled/novyra-server.conf" &&
   -f "$MOCK_ROOT/nginx-cleanup-reloaded" ]] ||
  fail 'failed first install did not remove and reload its temporary Nginx site'
[[ "$first_failure_output" == *'no previous release exists and maintenance remains active'* ]] ||
  fail 'first-install recovery result was not reported'
pass 'first-install failure deactivates the staged release without a fake previous pointer'

printf 'second commit\n' >> "$SEED_DIR/sample.txt"
git -C "$SEED_DIR" add sample.txt
git -C "$SEED_DIR" commit -m 'fixture: second release' >/dev/null
git -C "$SEED_DIR" push origin main >/dev/null
SECOND_SHA=$(git -C "$SEED_DIR" rev-parse HEAD)

printf 'local user work\n' > "$INSTALL_ROOT/repository/local-user-file.txt"
before_dirty=$(readlink "$INSTALL_ROOT/current")
expect_exit 5 'dirty working tree' update >/dev/null
[[ "$(readlink "$INSTALL_ROOT/current")" == "$before_dirty" ]] || fail 'dirty-tree refusal changed the active release'
rm -f -- "$INSTALL_ROOT/repository/local-user-file.txt"
pass 'dirty working tree protection'

export MOCK_NPM_FAIL_BUILD=1
expect_exit 6 'failed build' update >/dev/null
[[ "$(readlink "$INSTALL_ROOT/current")" == "releases/release-$FIRST_SHA" ]] || fail 'failed build replaced the active release'
unset MOCK_NPM_FAIL_BUILD
pass 'build failure preserves the active release'

export MOCK_SYSTEMD_ANALYZE_FAIL=1
export MOCK_VENV_LIB64_TYPE=directory
unit_failure=$(expect_exit 7 'systemd unit verification failure' update)
[[ "$(readlink "$INSTALL_ROOT/current")" == "releases/release-$FIRST_SHA" ]] ||
  fail 'systemd unit verification failure changed the active release'
[[ "$unit_failure" == *'systemd-analyze rejected the staged backend service unit'* ]] ||
  fail 'systemd unit verification failure was not explicit'
unset MOCK_SYSTEMD_ANALYZE_FAIL
pass 'systemd unit validation failure preserves the active release'

export MOCK_NGINX_FAIL_TEST=1
expect_exit 7 'nginx validation failure' update >/dev/null
[[ "$(readlink "$INSTALL_ROOT/current")" == "releases/release-$FIRST_SHA" ]] || fail 'Nginx validation failure replaced the active release'
unset MOCK_NGINX_FAIL_TEST
pass 'Nginx validation failure preserves the active release'

export MOCK_MV_FAIL_CURRENT_SWITCH=1
pointer_failure=$(expect_exit 7 'current pointer switch failure' update)
[[ "$(readlink "$INSTALL_ROOT/current")" == "releases/release-$FIRST_SHA" ]] ||
  fail 'current pointer switch failure did not preserve the prior release'
[[ "$pointer_failure" == *'phase=pointer-switch'* &&
   "$pointer_failure" == *'Automatic recovery succeeded'* ]] ||
  fail 'current pointer switch failure or recovery result was not diagnosed'
unset MOCK_MV_FAIL_CURRENT_SWITCH
pass 'atomic current-pointer switch failure recovers the prior release'

export MOCK_SYSTEMCTL_FAIL_BACKEND_RESTART=1
restart_failure=$(expect_exit 7 'backend restart failure' update)
[[ "$(readlink "$INSTALL_ROOT/current")" == "releases/release-$FIRST_SHA" ]] || fail 'backend restart failure did not restore the prior release'
[[ "$restart_failure" == *'Automatic recovery succeeded; the previous release is healthy.'* ]] ||
  fail 'backend restart failure recovery was not reported healthy'
unset MOCK_SYSTEMCTL_FAIL_BACKEND_RESTART
pass 'backend restart failure restores the prior release'

export MOCK_SYSTEMCTL_INTERRUPT_ON_RESTART=1
interrupted_activation=$(expect_exit 7 'interrupted activation' update)
[[ "$(readlink "$INSTALL_ROOT/current")" == "releases/release-$FIRST_SHA" ]] ||
  fail 'interrupted activation did not restore the prior release'
[[ "$interrupted_activation" == *'activation interrupted by SIGTERM'* &&
   "$interrupted_activation" == *'Automatic recovery succeeded'* ]] ||
  fail 'interrupted activation or recovery was not diagnosed'
unset MOCK_SYSTEMCTL_INTERRUPT_ON_RESTART
pass 'SIGTERM during activation triggers recovery and preserves the original interruption'

rm -f -- "$MOCK_ROOT/health-call-count"
export MOCK_CURL_FAIL_HEALTH_FIRST_N=2
health_failure=$(expect_exit 7 'backend health failure' update)
[[ "$(readlink "$INSTALL_ROOT/current")" == "releases/release-$FIRST_SHA" ]] || fail 'backend health failure did not restore the prior release'
[[ "$health_failure" == *'Automatic recovery succeeded; the previous release is healthy.'* ]] ||
  fail 'backend health failure recovery was not reported healthy'
[[ "$health_failure" == *'readiness timed out'* &&
   "$health_failure" == *'recent service journal'* &&
   "$health_failure" == *'backend listening socket'* ]] ||
  fail 'backend readiness timeout did not collect systemd, journal, and socket diagnostics'
[[ "$health_failure" == *'token=[REDACTED]'* &&
   "$health_failure" == *'Bearer [REDACTED]'* &&
   "$health_failure" == *'"token":"[REDACTED]"'* &&
   "$health_failure" != *'mock-secret-marker'* &&
   "$health_failure" != *'mock-bearer'* &&
   "$health_failure" != *'json-secret-marker'* ]] ||
  fail 'backend readiness diagnostics did not redact sensitive journal values'
unset MOCK_CURL_FAIL_HEALTH_FIRST_N
pass 'backend readiness timeout collects sanitized diagnostics and restores the prior release'

export MOCK_CURL_INVALID_HEALTH=1
invalid_health=$(expect_exit 7 'invalid backend health response' update)
[[ "$(readlink "$INSTALL_ROOT/current")" == "releases/release-$FIRST_SHA" ]] ||
  fail 'invalid backend health response did not restore the prior release pointer'
[[ "$invalid_health" == *'invalid JSON or an unexpected health schema'* &&
   "$invalid_health" == *'HTTP 200 with invalid health JSON/schema'* &&
   "$invalid_health" == *'recovery is incomplete'* ]] ||
  fail 'invalid backend health response was accepted or not diagnosed'
unset MOCK_CURL_INVALID_HEALTH
pass 'invalid backend health schema is rejected and leaves maintenance active when recovery health fails'

export MOCK_SYSTEMCTL_FAIL_BACKEND_RESTART_ALWAYS=1
recovery_failure=$(expect_exit 7 'automatic recovery failure' update)
[[ "$(readlink "$INSTALL_ROOT/current")" == "releases/release-$FIRST_SHA" ]] ||
  fail 'recovery failure did not restore the prior release pointer'
[[ "$recovery_failure" == *'phase=recovery'* &&
   "$recovery_failure" == *'recovery is incomplete'* &&
   "$recovery_failure" == *'original activation exit status 1 is preserved'* ]] ||
  fail 'recovery failure was not reported clearly'
unset MOCK_SYSTEMCTL_FAIL_BACKEND_RESTART_ALWAYS
pass 'automatic recovery failures are reported without replacing the original nonzero result'

rm -f -- "$MOCK_ROOT/maintenance-created" "$MOCK_ROOT/maintenance-failed"
export MOCK_CURL_FAIL_FRONTEND=1
export MOCK_MKTEMP_FAIL_MAINTENANCE_ONCE=1
guard_failure=$(expect_exit 7 'maintenance refresh failure during recovery' update)
[[ "$(readlink "$INSTALL_ROOT/current")" == "releases/release-$FIRST_SHA" ]] || fail 'maintenance refresh failure prevented pointer restoration'
[[ "$guard_failure" == *'maintenance guard is unavailable'* &&
   "$guard_failure" == *'recovery is incomplete'* ]] ||
  fail 'maintenance refresh failure was not reported as an incomplete recovery'
unset MOCK_CURL_FAIL_FRONTEND MOCK_MKTEMP_FAIL_MAINTENANCE_ONCE
pass 'maintenance-guard failure still restores prior release pointers'

expect_exit 0 'successful update' update >/dev/null
[[ "$(readlink "$INSTALL_ROOT/current")" == "releases/release-$SECOND_SHA" ]] || fail 'successful update did not activate the remote commit'
[[ -d "$INSTALL_ROOT/releases/release-$FIRST_SHA" ]] || fail 'previous release was not retained'
[[ -d "$INSTALL_ROOT/releases/release-$SECOND_SHA/.venv/lib64" &&
   ! -L "$INSTALL_ROOT/releases/release-$SECOND_SHA/.venv/lib64" ]] ||
  fail 'virtual-environment lib64 directory was not accepted'
unset MOCK_VENV_LIB64_TYPE
pass 'fast-forward update, previous release retention, and venv lib64 directory validation'

expect_exit 0 'rollback' rollback >/dev/null
[[ "$(readlink "$INSTALL_ROOT/current")" == "releases/release-$FIRST_SHA" ]] || fail 'rollback did not restore the previous release'
pass 'rollback command'

printf 'third commit\n' >> "$SEED_DIR/sample.txt"
git -C "$SEED_DIR" add sample.txt
git -C "$SEED_DIR" commit -m 'fixture: third release' >/dev/null
git -C "$SEED_DIR" push origin main >/dev/null
THIRD_SHA=$(git -C "$SEED_DIR" rev-parse HEAD)
export MOCK_SYSTEMCTL_FAIL_RELOAD=1
reload_failure=$(expect_exit 7 'reload failure' update)
[[ "$(readlink "$INSTALL_ROOT/current")" == "releases/release-$FIRST_SHA" ]] || fail 'reload failure did not restore the prior release'
[[ "$reload_failure" == *'Automatic recovery succeeded; the previous release is healthy.'* ]] ||
  fail 'reload failure recovery was not reported healthy'
unset MOCK_SYSTEMCTL_FAIL_RELOAD
pass 'Nginx reload failure restores the prior release'

# Create an unpushed local commit, then advance the remote on a different path.
git -C "$INSTALL_ROOT/repository" config user.name 'NOVYRA Installer Test'
git -C "$INSTALL_ROOT/repository" config user.email 'installer-test@example.invalid'
printf 'local divergent commit\n' >> "$INSTALL_ROOT/repository/sample.txt"
git -C "$INSTALL_ROOT/repository" add sample.txt
git -C "$INSTALL_ROOT/repository" commit -m 'fixture: local divergence' >/dev/null
printf 'remote divergent commit\n' >> "$SEED_DIR/sample.txt"
git -C "$SEED_DIR" add sample.txt
git -C "$SEED_DIR" commit -m 'fixture: remote divergence' >/dev/null
git -C "$SEED_DIR" push origin main >/dev/null
before_divergence=$(readlink "$INSTALL_ROOT/current")
expect_exit 5 'diverged history' update >/dev/null
[[ "$(readlink "$INSTALL_ROOT/current")" == "$before_divergence" ]] || fail 'diverged history changed active release'
pass 'fast-forward-only divergence refusal'

status_after=$(expect_exit 0 'status after install' status)
[[ "$status_after" == *"$FIRST_SHA"* ]] || fail 'status did not report the active release'
pass 'status of installed release'
printf '\nAll installer smoke checks passed.\n'
