#!/usr/bin/env bash
set -Eeuo pipefail
IFS=$'\n\t'

SCRIPT_DIR=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)
PROJECT_DIR=$(cd -- "$SCRIPT_DIR/.." && pwd -P)
source "$PROJECT_DIR/deploy/build-user.sh"

fail() { printf 'FAIL: %s\n' "$*" >&2; exit 1; }
pass() { printf 'PASS: %s\n' "$*"; }

[[ "$(uname -s)" == Linux ]] || fail 'Run this npm integration regression only in isolated Debian 13.'
[[ -r /etc/os-release ]] || fail 'Cannot read Linux distribution identity.'
. /etc/os-release
[[ "${ID:-}" == debian && "${VERSION_ID:-}" == 13 ]] ||
  fail 'Run this npm integration regression only in isolated Debian 13.'
command -v npm >/dev/null 2>&1 || fail 'npm is required.'

TEST_ROOT=''
TEST_MODE=0
export NPM_TOKEN='novyra-test-marker'

cleanup_test() {
  local status=$?
  trap - EXIT
  if ! cleanup_npm_config; then
    printf 'FAIL: Could not remove isolated npm configuration.\n' >&2
    status=1
  fi
  if [[ -n "$TEST_ROOT" ]]; then
    case "$TEST_ROOT" in
      /tmp/novyra-build-user-tests.*) rm -rf -- "$TEST_ROOT" ;;
      *) printf 'Refusing to remove unexpected test path: %s\n' "$TEST_ROOT" >&2; status=1 ;;
    esac
  fi
  exit "$status"
}
trap cleanup_test EXIT

if [[ "$EUID" -eq 0 ]]; then
  BUILD_USER=${NOVYRA_TEST_BUILD_USER:-${SUDO_USER:-}}
  [[ -n "$BUILD_USER" && "$BUILD_USER" != root ]] ||
    fail 'When run as root, set NOVYRA_TEST_BUILD_USER to an existing unprivileged account.'
  command -v runuser >/dev/null 2>&1 || fail 'runuser is required for root-to-build-user testing.'
  BUILD_UID=$(id -u "$BUILD_USER")
  BUILD_GROUP=$(id -gn "$BUILD_USER")
else
  BUILD_USER=$(id -un)
  BUILD_GROUP=$(id -gn)
  BUILD_UID=$(id -u)
fi
TEST_ROOT=$(mktemp -d /tmp/novyra-build-user-tests.XXXXXX)
if [[ "$EUID" -eq 0 ]]; then chmod 0711 "$TEST_ROOT"; fi
BUILD_HOME="$TEST_ROOT/home"
FIXTURE="$TEST_ROOT/npm-fixture"

mkdir -m 0700 "$BUILD_HOME" "$FIXTURE"
if [[ "$EUID" -eq 0 ]]; then
  chown "$BUILD_UID:$BUILD_GROUP" "$BUILD_HOME" "$FIXTURE"
fi
printf 'registry=https://invalid.example/\n' > "$BUILD_HOME/.npmrc"
cat > "$FIXTURE/package.json" <<'JSON'
{"name":"novyra-npm-config-probe","version":"1.0.0","private":true}
JSON
cat > "$FIXTURE/package-lock.json" <<'JSON'
{"name":"novyra-npm-config-probe","version":"1.0.0","lockfileVersion":3,"requires":true,"packages":{"":{"name":"novyra-npm-config-probe","version":"1.0.0"}}}
JSON
if [[ "$EUID" -eq 0 ]]; then
  chown "$BUILD_UID:$BUILD_GROUP" "$BUILD_HOME/.npmrc" "$FIXTURE/package.json" "$FIXTURE/package-lock.json"
fi
before_npmrc=$(sha256sum "$BUILD_HOME/.npmrc")

prepare_npm_config || fail 'Could not prepare isolated npm config.'
first_config_dir=$NPM_CONFIG_TEMP_DIR
[[ "$NPM_USER_CONFIG_FILE" != "$NPM_GLOBAL_CONFIG_FILE" ]] || fail 'npm config files must have distinct paths.'
[[ "$NPM_USER_CONFIG_FILE" != /dev/null && "$NPM_GLOBAL_CONFIG_FILE" != /dev/null ]] ||
  fail 'npm config files must not reuse /dev/null.'

directory_metadata=$(stat -c '%u %a' "$NPM_CONFIG_TEMP_DIR")
IFS=' ' read -r directory_owner directory_mode <<< "$directory_metadata"
if [[ "$EUID" -eq 0 ]]; then
  expected_directory_owner=0
  expected_directory_mode=711
else
  expected_directory_owner=$BUILD_UID
  expected_directory_mode=700
fi
[[ "$directory_owner" == "$expected_directory_owner" && "$directory_mode" == "$expected_directory_mode" ]] ||
  fail 'Temporary npm config directory has unsafe ownership or mode.'
for config_file in "$NPM_USER_CONFIG_FILE" "$NPM_GLOBAL_CONFIG_FILE"; do
  [[ -f "$config_file" && ! -L "$config_file" ]] || fail 'npm config path is not a regular file.'
  file_metadata=$(stat -c '%u %a' "$config_file")
  IFS=' ' read -r file_owner file_mode <<< "$file_metadata"
  [[ "$file_owner" == "$BUILD_UID" && "$file_mode" == 600 ]] ||
    fail 'Temporary npm config file has unsafe ownership or mode.'
done

effective_user_config=$(run_as_build_user npm config get userconfig)
effective_global_config=$(run_as_build_user npm config get globalconfig)
[[ "$effective_user_config" == "$NPM_USER_CONFIG_FILE" ]] || fail 'npm did not use the isolated user config.'
[[ "$effective_global_config" == "$NPM_GLOBAL_CONFIG_FILE" ]] || fail 'npm did not use the isolated global config.'
effective_uid=$(run_as_build_user id -u)
[[ "$effective_uid" == "$BUILD_UID" ]] || fail 'Build command ran under the wrong account.'

environment_output=$(run_as_build_user /usr/bin/env)
if grep -q '^NPM_TOKEN=' <<< "$environment_output"; then
  fail 'Inherited npm credentials reached the build process.'
fi

run_as_build_user npm --prefix "$FIXTURE" ci --ignore-scripts --no-audit --no-fund --offline
pass 'npm ci succeeds through the filtered build-user environment.'

after_npmrc=$(sha256sum "$BUILD_HOME/.npmrc")
[[ "$before_npmrc" == "$after_npmrc" ]] || fail 'Existing build-account .npmrc was modified.'
pass 'The existing build-account .npmrc remains unchanged.'

second_path_file="$TEST_ROOT/second-config-path"
(
  NPM_CONFIG_TEMP_DIR=''
  NPM_USER_CONFIG_FILE=''
  NPM_GLOBAL_CONFIG_FILE=''
  prepare_npm_config || exit 1
  printf '%s\n' "$NPM_CONFIG_TEMP_DIR" > "$second_path_file"
  sleep 1
  cleanup_npm_config
) &
second_pid=$!
for attempt in 1 2 3 4 5 6 7 8 9 10; do
  [[ -s "$second_path_file" ]] && break
  sleep 0.1
done
[[ -s "$second_path_file" ]] || fail 'Concurrent config preparation did not complete.'
second_config_dir=$(<"$second_path_file")
[[ "$second_config_dir" != "$first_config_dir" ]] || fail 'Concurrent build invocations reused a config directory.'
wait "$second_pid" || fail 'Concurrent config cleanup failed.'
pass 'Concurrent build invocations receive distinct temporary config directories.'

if run_as_build_user bash -c 'exit 37'; then
  fail 'Build-user command failure was not propagated.'
else
  command_status=$?
fi
[[ "$command_status" -eq 37 ]] || fail "Build-user command exit status changed to $command_status."
pass 'Build-user command exit status is preserved.'

TEST_MODE=1
BUILD_UID=$(id -u)
prepare_npm_config || fail 'Could not prepare test-mode npm config.'
test_config_dir=$NPM_CONFIG_TEMP_DIR
[[ "$test_config_dir" == "$TEST_ROOT"/.npm-config.* ]] ||
  fail 'Test-mode npm configuration escaped NOVYRA_TEST_ROOT.'
cleanup_npm_config || fail 'Could not clean test-mode npm config.'
TEST_MODE=0
[[ ! -e "$test_config_dir" && -z "$NPM_CONFIG_TEMP_DIR" &&
   -z "$NPM_USER_CONFIG_FILE" && -z "$NPM_GLOBAL_CONFIG_FILE" ]] ||
  fail 'Test-mode npm configuration was not fully cleaned.'
pass 'Test-mode npm configuration is confined to its isolated root.'

cleanup_npm_config || fail 'Could not clean production npm config.'
[[ ! -e "$first_config_dir" && ! -L "$first_config_dir" ]] ||
  fail 'Temporary npm configuration remained after cleanup.'
pass 'Temporary npm config files are removed without changing the user config.'
