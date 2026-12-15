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
  is-enabled) [[ -f "$MOCK_ROOT/systemd-enabled" ]] ;;
  enable) touch "$MOCK_ROOT/systemd-enabled" ;;
  disable) rm -f -- "$MOCK_ROOT/systemd-enabled" ;;
  daemon-reload) ;;
  start|restart)
    case "$unit" in
      novyra-backend.service)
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
    touch "$MOCK_NGINX_ACTIVE_FILE"
    ;;
  *) exit 2 ;;
esac
MOCK_SYSTEMCTL

cat > "$MOCK_BIN/python3" <<'MOCK_PYTHON'
#!/usr/bin/env bash
set -euo pipefail
if [[ "${1:-}" == -c ]]; then
  case "${2:-}" in
    *sys.version_info*) printf '3.11\n' ;;
    *"import json"*) cat >/dev/null ;;
    *"from backend.app.main"*) ;;
    *) exit 0 ;;
  esac
elif [[ "${1:-}" == -m && "${2:-}" == venv ]]; then
  if [[ "${3:-}" == --copies ]]; then venv_dir=$4; else venv_dir=$3; fi
  mkdir -p "$venv_dir/bin" "$venv_dir/lib"
  ln -s lib "$venv_dir/lib64"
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
for arg in "$@"; do url=$arg; done
if [[ "$url" == */api/v1/health && "${MOCK_CURL_FAIL_HEALTH:-0}" == 1 && ! -e "$MOCK_ROOT/health-failed" ]]; then
  touch "$MOCK_ROOT/health-failed"
  exit 22
fi
if [[ "$url" == */8088/ && "${MOCK_CURL_FAIL_FRONTEND:-0}" == 1 && ! -e "$MOCK_ROOT/frontend-failed" ]]; then
  touch "$MOCK_ROOT/frontend-failed"
  exit 22
fi
case "$url" in
  */api/v1/health) printf '{"data":{"status":"ok"},"meta":{"api_version":"v1"}}\n' ;;
  *) printf '<html><body>NOVYRA fixture</body></html>\n' ;;
esac
MOCK_CURL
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
chmod +x "$MOCK_BIN/npm" "$MOCK_BIN/nginx" "$MOCK_BIN/systemctl" "$MOCK_BIN/python3" "$MOCK_BIN/curl" "$MOCK_BIN/mktemp"
export MOCK_ROOT="$TEST_ROOT"
export REAL_MKTEMP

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

expect_exit 0 'install' install >/dev/null
FIRST_SHA=$(git -C "$INSTALL_ROOT/repository" rev-parse HEAD)
FIRST_LINK=$(readlink "$INSTALL_ROOT/current")
[[ "$FIRST_LINK" == "releases/release-$FIRST_SHA" ]] || fail 'first install did not activate the built commit'
[[ -f "$INSTALL_ROOT/releases/release-$FIRST_SHA/index.html" ]] || fail 'first release does not contain index.html'
[[ -L "$INSTALL_ROOT/releases/release-$FIRST_SHA/.venv/lib64" ]] || fail 'release-local venv did not preserve its contained lib64 alias'
[[ -L "$TEST_ROOT/nginx/enabled/novyra-server.conf" ]] || fail 'dedicated Nginx site was not enabled'
pass 'first-time clone, contained venv symlink validation, build, release, Nginx test, and activation'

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

export MOCK_NGINX_FAIL_TEST=1
expect_exit 7 'nginx validation failure' update >/dev/null
[[ "$(readlink "$INSTALL_ROOT/current")" == "releases/release-$FIRST_SHA" ]] || fail 'Nginx validation failure replaced the active release'
unset MOCK_NGINX_FAIL_TEST
pass 'Nginx validation failure preserves the active release'

export MOCK_SYSTEMCTL_FAIL_BACKEND_RESTART=1
restart_failure=$(expect_exit 7 'backend restart failure' update)
[[ "$(readlink "$INSTALL_ROOT/current")" == "releases/release-$FIRST_SHA" ]] || fail 'backend restart failure did not restore the prior release'
[[ "$restart_failure" == *'Previous release restored and health checks passed.'* ]] || fail 'backend restart failure recovery was not reported healthy'
unset MOCK_SYSTEMCTL_FAIL_BACKEND_RESTART
pass 'backend restart failure restores the prior release'

export MOCK_CURL_FAIL_HEALTH=1
health_failure=$(expect_exit 7 'backend health failure' update)
[[ "$(readlink "$INSTALL_ROOT/current")" == "releases/release-$FIRST_SHA" ]] || fail 'backend health failure did not restore the prior release'
[[ "$health_failure" == *'Previous release restored and health checks passed.'* ]] || fail 'backend health failure recovery was not reported healthy'
unset MOCK_CURL_FAIL_HEALTH
pass 'health-check failure restores the prior release'

rm -f -- "$MOCK_ROOT/maintenance-created" "$MOCK_ROOT/maintenance-failed"
export MOCK_CURL_FAIL_FRONTEND=1
export MOCK_MKTEMP_FAIL_MAINTENANCE_ONCE=1
guard_failure=$(expect_exit 7 'maintenance refresh failure during recovery' update)
[[ "$(readlink "$INSTALL_ROOT/current")" == "releases/release-$FIRST_SHA" ]] || fail 'maintenance refresh failure prevented pointer restoration'
[[ "$guard_failure" == *'prior release pointers and service were restored, but the maintenance guard was unavailable'* ]] || fail 'maintenance refresh failure recovery result was not reported'
unset MOCK_CURL_FAIL_FRONTEND MOCK_MKTEMP_FAIL_MAINTENANCE_ONCE
pass 'maintenance-guard failure still restores prior release pointers'

expect_exit 0 'successful update' update >/dev/null
[[ "$(readlink "$INSTALL_ROOT/current")" == "releases/release-$SECOND_SHA" ]] || fail 'successful update did not activate the remote commit'
[[ -d "$INSTALL_ROOT/releases/release-$FIRST_SHA" ]] || fail 'previous release was not retained'
pass 'fast-forward update and previous release retention'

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
[[ "$reload_failure" == *'Previous release restored and health checks passed.'* ]] || fail 'reload failure recovery was not reported healthy'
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
