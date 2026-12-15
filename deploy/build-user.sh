#!/usr/bin/env bash

NPM_CONFIG_TEMP_DIR=''
NPM_USER_CONFIG_FILE=''
NPM_GLOBAL_CONFIG_FILE=''

prepare_npm_config() {
  local temp_template expected_owner expected_directory_owner= expected_directory_mode
  local directory_metadata directory_owner directory_mode
  local user_metadata user_owner user_mode global_metadata global_owner global_mode

  [[ -z "$NPM_CONFIG_TEMP_DIR" ]] || {
    printf '[NOVYRA] ERROR: npm configuration is already prepared.\n' >&2
    return 1
  }
  if [[ "${TEST_MODE:-0}" == 1 ]]; then
    [[ -n "${TEST_ROOT:-}" && -d "$TEST_ROOT" && ! -L "$TEST_ROOT" ]] || {
      printf '[NOVYRA] ERROR: Test-mode npm configuration requires a real NOVYRA_TEST_ROOT.\n' >&2
      return 1
    }
    temp_template="$TEST_ROOT/.npm-config.XXXXXX"
  else
    [[ -d /tmp && ! -L /tmp ]] || {
      printf '[NOVYRA] ERROR: /tmp is not a real directory for temporary npm configuration.\n' >&2
      return 1
    }
    temp_template='/tmp/novyra-npm-config.XXXXXX'
  fi

  NPM_CONFIG_TEMP_DIR=$(mktemp -d "$temp_template") || {
    printf '[NOVYRA] ERROR: Could not create isolated temporary npm configuration.\n' >&2
    return 1
  }
  NPM_USER_CONFIG_FILE="$NPM_CONFIG_TEMP_DIR/user.npmrc"
  NPM_GLOBAL_CONFIG_FILE="$NPM_CONFIG_TEMP_DIR/global.npmrc"

  if ! (umask 077; : > "$NPM_USER_CONFIG_FILE" && : > "$NPM_GLOBAL_CONFIG_FILE"); then
    printf '[NOVYRA] ERROR: Could not create isolated npm configuration files.\n' >&2
    cleanup_npm_config || printf '[NOVYRA] WARNING: Could not clean incomplete npm configuration files.\n' >&2
    return 1
  fi
  expected_owner=$BUILD_UID
  expected_directory_owner=$BUILD_UID
  expected_directory_mode=700
  if [[ "$EUID" -eq 0 && "${TEST_MODE:-0}" != 1 ]]; then
    if ! chmod 0600 "$NPM_USER_CONFIG_FILE" "$NPM_GLOBAL_CONFIG_FILE" ||
       ! chown "$BUILD_UID:$BUILD_GROUP" "$NPM_USER_CONFIG_FILE" "$NPM_GLOBAL_CONFIG_FILE" ||
       ! chmod 0711 "$NPM_CONFIG_TEMP_DIR"; then
      printf '[NOVYRA] ERROR: Could not assign temporary npm configuration to the build account.\n' >&2
      cleanup_npm_config || printf '[NOVYRA] WARNING: Could not clean incomplete npm configuration files.\n' >&2
      return 1
    fi
    expected_directory_owner=0
    expected_directory_mode=711
  else
    if ! chmod 0700 "$NPM_CONFIG_TEMP_DIR" || ! chmod 0600 "$NPM_USER_CONFIG_FILE" "$NPM_GLOBAL_CONFIG_FILE"; then
      printf '[NOVYRA] ERROR: Could not restrict temporary npm configuration permissions.\n' >&2
      cleanup_npm_config || printf '[NOVYRA] WARNING: Could not clean incomplete npm configuration files.\n' >&2
      return 1
    fi
  fi

  directory_metadata=$(stat -c '%u %a' "$NPM_CONFIG_TEMP_DIR") || {
    printf '[NOVYRA] ERROR: Could not inspect temporary npm configuration directory.\n' >&2
    cleanup_npm_config || printf '[NOVYRA] WARNING: Could not clean npm configuration after inspection failure.\n' >&2
    return 1
  }
  IFS=' ' read -r directory_owner directory_mode <<< "$directory_metadata"
  user_metadata=$(stat -c '%u %a' "$NPM_USER_CONFIG_FILE") || {
    printf '[NOVYRA] ERROR: Could not inspect temporary npm user configuration.\n' >&2
    cleanup_npm_config || printf '[NOVYRA] WARNING: Could not clean npm configuration after inspection failure.\n' >&2
    return 1
  }
  IFS=' ' read -r user_owner user_mode <<< "$user_metadata"
  global_metadata=$(stat -c '%u %a' "$NPM_GLOBAL_CONFIG_FILE") || {
    printf '[NOVYRA] ERROR: Could not inspect temporary npm global configuration.\n' >&2
    cleanup_npm_config || printf '[NOVYRA] WARNING: Could not clean npm configuration after inspection failure.\n' >&2
    return 1
  }
  IFS=' ' read -r global_owner global_mode <<< "$global_metadata"
  if [[ -L "$NPM_CONFIG_TEMP_DIR" || -L "$NPM_USER_CONFIG_FILE" || -L "$NPM_GLOBAL_CONFIG_FILE" ||
        "$directory_owner" != "$expected_directory_owner" || "$directory_mode" != "$expected_directory_mode" ||
        "$user_owner" != "$expected_owner" || "$user_mode" != 600 ||
        "$global_owner" != "$expected_owner" || "$global_mode" != 600 ||
        "$NPM_USER_CONFIG_FILE" == "$NPM_GLOBAL_CONFIG_FILE" ]]; then
    printf '[NOVYRA] ERROR: Temporary npm configuration failed ownership or permission validation.\n' >&2
    cleanup_npm_config || printf '[NOVYRA] WARNING: Could not clean invalid npm configuration files.\n' >&2
    return 1
  fi
}

cleanup_npm_config() {
  local expected_prefix path
  [[ -n "$NPM_CONFIG_TEMP_DIR" ]] || return 0

  if [[ "${TEST_MODE:-0}" == 1 ]]; then
    [[ -n "${TEST_ROOT:-}" && -d "$TEST_ROOT" && ! -L "$TEST_ROOT" ]] || return 1
    expected_prefix="$TEST_ROOT/.npm-config."
  else
    expected_prefix='/tmp/novyra-npm-config.'
  fi
  case "$NPM_CONFIG_TEMP_DIR" in
    "$expected_prefix"*) ;;
    *) printf '[NOVYRA] ERROR: Refusing to clean an unexpected npm configuration path.\n' >&2; return 1 ;;
  esac
  [[ "$NPM_USER_CONFIG_FILE" == "$NPM_CONFIG_TEMP_DIR/user.npmrc" &&
     "$NPM_GLOBAL_CONFIG_FILE" == "$NPM_CONFIG_TEMP_DIR/global.npmrc" &&
     -d "$NPM_CONFIG_TEMP_DIR" && ! -L "$NPM_CONFIG_TEMP_DIR" ]] || {
    printf '[NOVYRA] ERROR: Refusing to clean an invalid npm configuration directory.\n' >&2
    return 1
  }
  for path in "$NPM_USER_CONFIG_FILE" "$NPM_GLOBAL_CONFIG_FILE"; do
    if [[ -e "$path" || -L "$path" ]]; then
      [[ ! -d "$path" ]] || {
        printf '[NOVYRA] ERROR: Refusing to remove a directory in temporary npm configuration.\n' >&2
        return 1
      }
      rm -f -- "$path" || return 1
    fi
  done
  rmdir -- "$NPM_CONFIG_TEMP_DIR" || return 1
  NPM_CONFIG_TEMP_DIR=''
  NPM_USER_CONFIG_FILE=''
  NPM_GLOBAL_CONFIG_FILE=''
}

run_as_build_user() {
  if [[ "$TEST_MODE" == 1 ]]; then
    "$@"
    return
  fi
  local -a clean_environment=(
    "-i"
    "HOME=$BUILD_HOME"
    "PATH=$PATH"
    "LANG=${LANG:-C.UTF-8}"
    "GIT_TERMINAL_PROMPT=0"
    "NPM_CONFIG_USERCONFIG=$NPM_USER_CONFIG_FILE"
    "NPM_CONFIG_GLOBALCONFIG=$NPM_GLOBAL_CONFIG_FILE"
    "PYTHONNOUSERSITE=1"
  )
  if [[ "$EUID" -eq 0 ]]; then
    runuser -u "$BUILD_USER" -- /usr/bin/env "${clean_environment[@]}" "$@"
  else
    /usr/bin/env "${clean_environment[@]}" "$@"
  fi
}
