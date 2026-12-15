#!/usr/bin/env bash
set -Eeuo pipefail
IFS=$'\n\t'
PATH='/usr/sbin:/usr/bin:/sbin:/bin'
export PATH

readonly SAFE_PATH='/usr/sbin:/usr/bin:/sbin:/bin'
readonly SCRIPT_PATH=${BASH_SOURCE[0]}
SCRIPT_DIR=''
BUILD_USER=''
BUILD_HOME=''
NODE_RANGE=''
PYTHON_REQUIREMENT=''
MISSING_PACKAGES=()

log() { printf '[NOVYRA bootstrap] %s\n' "$*"; }
error() { printf '[NOVYRA bootstrap] ERROR: %s\n' "$*" >&2; }

fail() {
  error "$*"
  exit 1
}

run_apt() {
  /usr/bin/env -i PATH="$SAFE_PATH" DEBIAN_FRONTEND=noninteractive /usr/bin/apt-get "$@"
}

run_apt_cache() {
  /usr/bin/env -i PATH="$SAFE_PATH" /usr/bin/apt-cache "$@"
}

determine_build_user() {
  if [[ -n "${SUDO_USER:-}" && "$SUDO_USER" != root ]]; then
    BUILD_USER=$SUDO_USER
  elif [[ -n "${NOVYRA_BUILD_USER:-}" ]]; then
    BUILD_USER=$NOVYRA_BUILD_USER
  else
    fail 'Cannot identify the non-root build account; run with sudo or set NOVYRA_BUILD_USER explicitly.'
  fi
  [[ "$BUILD_USER" =~ ^[a-z_][a-z0-9_-]*$ ]] || fail 'The original build-account name is invalid.'
  local passwd_entry uid
  passwd_entry=$(getent passwd "$BUILD_USER") || fail "Build account '$BUILD_USER' does not exist."
  IFS=':' read -r _ _ uid _ _ BUILD_HOME _ <<< "$passwd_entry"
  [[ "$uid" =~ ^[0-9]+$ && "$uid" -gt 0 && "$BUILD_USER" != root ]] ||
    fail 'A non-root build account is required.'
  [[ "$BUILD_HOME" == /* && -d "$BUILD_HOME" ]] ||
    fail "Build account '$BUILD_USER' has no usable home directory."
}

detect_platform() {
  [[ "$EUID" -eq 0 ]] || fail 'Run this bootstrap through sudo from a normal account.'
  [[ ! -L "$SCRIPT_PATH" ]] || fail 'The bootstrap script must not be a symlink.'
  [[ -f "$SCRIPT_PATH" && -f "$SCRIPT_DIR/install.sh" && ! -L "$SCRIPT_DIR/install.sh" ]] ||
    fail 'The bootstrap and installer must be regular files in the same project directory.'
  [[ -f "$SCRIPT_DIR/package.json" && ! -L "$SCRIPT_DIR/package.json" ]] ||
    fail 'package.json is missing or unsafe.'
  [[ -f "$SCRIPT_DIR/pyproject.toml" && ! -L "$SCRIPT_DIR/pyproject.toml" ]] ||
    fail 'pyproject.toml is missing or unsafe.'

  local os_id='' version_id='' codename='' key value
  [[ -r /etc/os-release ]] || fail 'Cannot read /etc/os-release.'
  while IFS='=' read -r key value; do
    value=${value#\"}
    value=${value%\"}
    value=${value#\'}
    value=${value%\'}
    case "$key" in
      ID) os_id=$value ;;
      VERSION_ID) version_id=$value ;;
      VERSION_CODENAME) codename=$value ;;
    esac
  done < /etc/os-release
  [[ "$os_id" == debian && "$version_id" == 13 && "$codename" == trixie ]] ||
    fail "Only Debian 13 (Trixie) is supported; detected ID='$os_id', VERSION_ID='$version_id', codename='$codename'."
  [[ "$(/usr/bin/dpkg --print-architecture)" == amd64 ]] ||
    fail 'Only Debian amd64 is supported by this bootstrap.'
  [[ -x /usr/bin/apt-get && -x /usr/bin/apt-cache && -x /usr/bin/dpkg-query ]] ||
    fail 'APT and dpkg tools are unavailable.'
}

read_project_requirements() {
  local python_pattern='^>=[0-9]+\.[0-9]+$'
  local version_pattern='[0-9]+\.[0-9]+\.[0-9]+'
  local caret_pattern="^\^${version_pattern}$"
  local lower_pattern="^>=${version_pattern}$"
  NODE_RANGE=$(sed -nE 's/^[[:space:]]*"node":[[:space:]]*"([^"]+)".*/\1/p' "$SCRIPT_DIR/package.json")
  [[ -n "$NODE_RANGE" ]] || fail 'Could not read package.json engines.node.'
  PYTHON_REQUIREMENT=$(sed -nE 's/^[[:space:]]*requires-python[[:space:]]*=[[:space:]]*"([^"]+)".*/\1/p' "$SCRIPT_DIR/pyproject.toml")
  [[ "$PYTHON_REQUIREMENT" =~ $python_pattern ]] ||
    fail "Unsupported pyproject.toml requires-python declaration: ${PYTHON_REQUIREMENT:-missing}."
  local -a clauses
  IFS='|' read -r -a clauses <<< "$NODE_RANGE"
  local clause
  for clause in "${clauses[@]}"; do
    clause=${clause//[[:space:]]/}
    [[ "$clause" =~ $caret_pattern || "$clause" =~ $lower_pattern ]] ||
      fail "Unsupported package.json engines.node clause: $clause."
  done
}

node_version_satisfies() {
  local version=$1 clause minimum major
  local caret_pattern='^\^([0-9]+\.[0-9]+\.[0-9]+)$'
  local lower_pattern='^>=([0-9]+\.[0-9]+\.[0-9]+)$'
  local -a clauses
  IFS='|' read -r -a clauses <<< "$NODE_RANGE"
  for clause in "${clauses[@]}"; do
    clause=${clause//[[:space:]]/}
    if [[ "$clause" =~ $caret_pattern ]]; then
      minimum=${BASH_REMATCH[1]}
      major=${minimum%%.*}
      /usr/bin/dpkg --compare-versions "$version" ge "$minimum" &&
        /usr/bin/dpkg --compare-versions "$version" lt "$((major + 1)).0.0" && return 0
    elif [[ "$clause" =~ $lower_pattern ]]; then
      /usr/bin/dpkg --compare-versions "$version" ge "${BASH_REMATCH[1]}" && return 0
    fi
  done
  return 1
}

version_from_package_candidate() {
  local package=$1 policy candidate
  policy=$(run_apt_cache policy "$package") || fail "Could not inspect APT candidate for $package."
  candidate=$(printf '%s\n' "$policy" | sed -n 's/^[[:space:]]*Candidate: //p')
  [[ -n "$candidate" && "$candidate" != '(none)' ]] ||
    fail "No APT candidate is available for required package $package."
  candidate=${candidate#*:}
  if [[ "$candidate" =~ ^([0-9]+\.[0-9]+\.[0-9]+) ]]; then
    printf '%s\n' "${BASH_REMATCH[1]}"
  elif [[ "$candidate" =~ ^([0-9]+\.[0-9]+) ]]; then
    printf '%s\n' "${BASH_REMATCH[1]}"
  else
    fail "Cannot parse the APT candidate version for $package: $candidate"
  fi
}

verify_candidate_versions() {
  local node_candidate npm_candidate python_candidate python_minimum=${PYTHON_REQUIREMENT#>=}
  if package_is_missing nodejs; then
    node_candidate=$(version_from_package_candidate nodejs)
    node_version_satisfies "$node_candidate" ||
      fail "Debian's nodejs candidate $node_candidate does not satisfy package.json engines.node ($NODE_RANGE)."
  fi
  if package_is_missing npm; then
    npm_candidate=$(version_from_package_candidate npm)
    /usr/bin/dpkg --compare-versions "$npm_candidate" ge 9.0.0 ||
      fail "Debian's npm candidate $npm_candidate is too old for the repository lockfile."
  fi
  if package_is_missing python3; then
    python_candidate=$(version_from_package_candidate python3)
    /usr/bin/dpkg --compare-versions "$python_candidate" ge "$python_minimum" ||
      fail "Debian's python3 candidate $python_candidate does not satisfy pyproject.toml ($PYTHON_REQUIREMENT)."
  fi
}

package_is_missing() {
  local candidate=$1 package
  for package in "${MISSING_PACKAGES[@]}"; do
    [[ "$package" == "$candidate" ]] && return 0
  done
  return 1
}

add_package() {
  local package=$1
  package_is_missing "$package" || MISSING_PACKAGES+=("$package")
}

add_missing_package() {
  local command_name=$1 package=$2
  if ! command -v "$command_name" >/dev/null 2>&1; then
    add_package "$package"
  fi
}

inspect_dependencies() {
  MISSING_PACKAGES=()
  add_missing_package git git
  add_missing_package node nodejs
  add_missing_package npm npm
  add_missing_package python3 python3
  add_missing_package curl curl
  add_missing_package flock util-linux
  add_missing_package nginx nginx
  add_missing_package systemctl systemd
  add_missing_package systemd-analyze systemd
  add_missing_package install coreutils
  add_missing_package mktemp coreutils
  add_missing_package readlink coreutils
  add_missing_package stat coreutils
  add_missing_package sha256sum coreutils
  add_missing_package chmod coreutils
  add_missing_package chown coreutils
  add_missing_package find findutils
  add_missing_package runuser util-linux
  add_missing_package getent libc-bin
  if command -v python3 >/dev/null 2>&1; then
    python3 -m venv --help >/dev/null 2>&1 || add_package python3-venv
    python3 -m pip --version >/dev/null 2>&1 || add_package python3-pip
    python3 -c 'import sys; raise SystemExit(0 if sys.version_info >= (3, 11) else 1)' ||
      fail 'The installed Python is below the project minimum; it will not be replaced or upgraded.'
  else
    add_package python3-venv
    add_package python3-pip
  fi
  if command -v node >/dev/null 2>&1; then
    local node_version
    node_version=$(node -p 'process.versions.node') || fail 'Could not read the installed Node.js version.'
    node_version_satisfies "$node_version" ||
      fail "Installed Node.js $node_version does not satisfy package.json engines.node ($NODE_RANGE); it will not be replaced."
  fi
  if command -v npm >/dev/null 2>&1; then
    local npm_version
    npm_version=$(npm --version) || fail 'Could not read the installed npm version.'
    [[ "$npm_version" =~ ^[0-9]+\.[0-9]+\.[0-9]+ ]] || fail "Cannot parse installed npm version: $npm_version."
    /usr/bin/dpkg --compare-versions "${BASH_REMATCH[0]}" ge 9.0.0 ||
      fail "Installed npm $npm_version is too old for the repository lockfile; it will not be replaced."
  fi
  /usr/bin/dpkg-query -W -f='${db:Status-Status}' ca-certificates 2>/dev/null | grep -qx installed ||
    add_package ca-certificates
}

check_python_requirement() {
  local current=$1 version_minimum=${PYTHON_REQUIREMENT#>=}
  /usr/bin/dpkg --compare-versions "$current" ge "$version_minimum" ||
    fail "Python $current does not satisfy pyproject.toml ($PYTHON_REQUIREMENT)."
}

check_final_dependencies() {
  local command_name
  for command_name in \
    git node npm python3 curl flock nginx systemctl systemd-analyze install mktemp readlink stat sha256sum \
    chmod chown find runuser getent; do
    command -v "$command_name" >/dev/null 2>&1 ||
      fail "Required command is still missing after package setup: $command_name."
  done
  python3 -m venv --help >/dev/null 2>&1 || fail 'python3-venv is unavailable after package setup.'
  python3 -m pip --version >/dev/null 2>&1 || fail 'python3-pip is unavailable after package setup.'
  local node_version npm_version python_version
  node_version=$(node -p 'process.versions.node') || fail 'Could not read Node.js version after package setup.'
  node_version_satisfies "$node_version" ||
    fail "Node.js $node_version does not satisfy package.json engines.node ($NODE_RANGE)."
  npm_version=$(npm --version) || fail 'Could not read npm version after package setup.'
  [[ "$npm_version" =~ ^[0-9]+\.[0-9]+\.[0-9]+ ]] || fail "Cannot parse npm version after package setup: $npm_version."
  /usr/bin/dpkg --compare-versions "${BASH_REMATCH[0]}" ge 9.0.0 ||
    fail "npm $npm_version is too old for package-lock.json."
  python_version=$(python3 -c 'import sys; print(f"{sys.version_info.major}.{sys.version_info.minor}")') ||
    fail 'Could not read Python version after package setup.'
  check_python_requirement "$python_version"
  /usr/bin/dpkg-query -W -f='${db:Status-Status}' ca-certificates 2>/dev/null | grep -qx installed ||
    fail 'The ca-certificates package is not installed.'
}

main() {
  [[ $# -eq 0 ]] || fail 'Usage: sudo bash bootstrap.sh'
  SCRIPT_DIR=$(cd -- "$(dirname -- "$SCRIPT_PATH")" && pwd -P)
  detect_platform
  determine_build_user
  read_project_requirements

  if command -v python3 >/dev/null 2>&1; then
    local python_version
    python_version=$(python3 -c 'import sys; print(f"{sys.version_info.major}.{sys.version_info.minor}")') ||
      fail 'Could not determine the installed Python version.'
    check_python_requirement "$python_version"
  fi

  inspect_dependencies
  if ((${#MISSING_PACKAGES[@]} > 0)); then
    log "Missing dependencies: $(printf '%s ' "${MISSING_PACKAGES[@]}")"
    log 'Refreshing the configured Debian package indexes; package sources will not be modified.'
    run_apt update ||
      fail 'APT update failed; check Debian sources, DNS, network, and signatures. No sources were changed.'
    verify_candidate_versions
    log 'Installing only missing supported Debian packages without removing packages.'
    run_apt install --yes --no-install-recommends --no-remove --no-upgrade "${MISSING_PACKAGES[@]}" ||
      fail 'APT package installation failed. No package sources were changed; review the APT output before retrying.'
  else
    log 'All required Debian packages are already available; no APT operation is needed.'
  fi

  check_final_dependencies
  local -a installer_environment=(
    "PATH=$SAFE_PATH"
    'HOME=/root'
    "SUDO_USER=$BUILD_USER"
  )
  log "Dependencies verified. Starting installer with build account '$BUILD_USER'."
  if /usr/bin/env -i "${installer_environment[@]}" /bin/bash "$SCRIPT_DIR/install.sh" install; then
    log 'NOVYRA installation command completed.'
  else
    local status=$?
    fail "Installer exited with status $status; correct the reported issue before retrying."
  fi
}

main "$@"
