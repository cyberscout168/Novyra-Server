#!/usr/bin/env bash
set -Eeuo pipefail
IFS=$'\n\t'

readonly APP_NAME='NOVYRA Server'
readonly REMOTE_URL='https://github.com/cyberscout168/Novyra-Server.git'
readonly TARGET_BRANCH='main'
readonly EXIT_INVALID=2
readonly EXIT_UNSUPPORTED=3
readonly EXIT_DEPENDENCY=4
readonly EXIT_GIT=5
readonly EXIT_BUILD=6
readonly EXIT_DEPLOY=7
readonly EXIT_PRIVILEGE=8

BASE_DIR=${NOVYRA_BASE_DIR:-/opt/novyra-server}
REPOSITORY_DIR="$BASE_DIR/repository"
RELEASES_DIR="$BASE_DIR/releases"
CURRENT_LINK="$BASE_DIR/current"
PREVIOUS_LINK="$BASE_DIR/previous"
NGINX_AVAILABLE_DIR=${NOVYRA_NGINX_AVAILABLE_DIR:-/etc/nginx/sites-available}
NGINX_ENABLED_DIR=${NOVYRA_NGINX_ENABLED_DIR:-/etc/nginx/sites-enabled}
SYSTEMD_UNIT_DIR=${NOVYRA_SYSTEMD_UNIT_DIR:-/etc/systemd/system}
NGINX_SITE='novyra-server.conf'
BACKEND_SERVICE='novyra-backend.service'
TEST_MODE=${NOVYRA_TEST_MODE:-0}
TEST_ROOT=${NOVYRA_TEST_ROOT:-}

BUILD_USER=''
BUILD_GROUP=''
BUILD_HOME=''
BUILD_UID=''
STAGING_DIR=''
NGINX_TEMP=''
NGINX_LEGACY_TEMP=''
NGINX_BACKUP_PATH=''
SYSTEMD_UNIT_TEMP=''
NGINX_CONFIG_CREATED=0
NGINX_LINK_CREATED=0
NGINX_CONFIG_UPDATED=0
KEEP_NGINX_CONFIG=0
SYSTEMD_UNIT_CREATED=0
SYSTEMD_ENABLED_CREATED=0
KEEP_SYSTEMD_UNIT=0
PREPARED_RELEASE_DIR=''

log() { printf '[NOVYRA] %s\n' "$*"; }
info() { printf '[NOVYRA] INFO: %s\n' "$*"; }
warn() { printf '[NOVYRA] WARNING: %s\n' "$*" >&2; }
error() { printf '[NOVYRA] ERROR: %s\n' "$*" >&2; }

die() {
  local code=$1
  shift
  error "$*"
  exit "$code"
}

on_error() {
  local code=$1
  local line=$2
  trap - ERR
  error "An unexpected command failed near line $line (exit $code). The active release was not intentionally removed."
  exit "$code"
}

cleanup() {
  if [[ -n "$STAGING_DIR" && "$STAGING_DIR" == "$RELEASES_DIR"/.staging-* && -d "$STAGING_DIR" ]]; then
    rm -rf -- "$STAGING_DIR"
  fi
  if [[ -n "$NGINX_TEMP" && -f "$NGINX_TEMP" ]]; then
    rm -f -- "$NGINX_TEMP"
  fi
  if [[ -n "$NGINX_LEGACY_TEMP" && -f "$NGINX_LEGACY_TEMP" ]]; then rm -f -- "$NGINX_LEGACY_TEMP"; fi
  if [[ -n "$SYSTEMD_UNIT_TEMP" && -f "$SYSTEMD_UNIT_TEMP" ]]; then rm -f -- "$SYSTEMD_UNIT_TEMP"; fi
  if [[ "$KEEP_NGINX_CONFIG" -ne 1 ]]; then
    if [[ "$NGINX_LINK_CREATED" -eq 1 && -L "$NGINX_ENABLED_DIR/$NGINX_SITE" ]]; then
      rm -f -- "$NGINX_ENABLED_DIR/$NGINX_SITE"
    fi
    if [[ "$NGINX_CONFIG_CREATED" -eq 1 && -f "$NGINX_AVAILABLE_DIR/$NGINX_SITE" ]]; then
      rm -f -- "$NGINX_AVAILABLE_DIR/$NGINX_SITE"
    fi
  fi
  if [[ "$KEEP_SYSTEMD_UNIT" -ne 1 ]]; then
    if [[ "$SYSTEMD_ENABLED_CREATED" -eq 1 ]]; then systemctl disable "$BACKEND_SERVICE" >/dev/null 2>&1 || true; fi
    if [[ "$SYSTEMD_UNIT_CREATED" -eq 1 && -f "$SYSTEMD_UNIT_DIR/$BACKEND_SERVICE" ]]; then
      rm -f -- "$SYSTEMD_UNIT_DIR/$BACKEND_SERVICE"
      systemctl daemon-reload >/dev/null 2>&1 || true
    fi
  fi
}

trap 'on_error "$?" "$LINENO"' ERR
trap cleanup EXIT

show_help() {
  cat <<'HELP'
NOVYRA Server installer

Usage:
  ./install.sh [install|update|rollback|status|help]

Commands:
  install   Clone/validate main, build frontend and backend, deploy one release.
  update    Refuse local changes, fast-forward main, stage and activate one release.
  rollback  Switch to the previous known-good release.
  status    Report repository and active-release status without changing anything.
  help      Show this help.

With no command, a missing installation is installed. For a recognized active
installation, an interactive terminal asks whether to update; otherwise no
change is made and the explicit update command is shown.

System installation and updates require root. Run with sudo from a normal
account so Git and npm builds run as that account, never as root:
  sudo ./install.sh install
  sudo ./install.sh update

Default paths:
  /opt/novyra-server/repository
  /opt/novyra-server/releases/release-<commit>
  /opt/novyra-server/current -> active release
  /etc/nginx/sites-available/novyra-server.conf
  /etc/nginx/sites-enabled/novyra-server.conf

The site listens on 127.0.0.1:8088 only. See docs/INSTALLATION.md,
docs/UPDATING.md, and docs/ROLLBACK.md before operating a production host.
HELP
}

valid_absolute_path() {
  local value=$1
  [[ "$value" =~ ^/[A-Za-z0-9._/-]+$ ]] && [[ ! "$value" =~ (^|/)\.\.(/|$) ]]
}

validate_paths() {
  local path
  for path in "$BASE_DIR" "$NGINX_AVAILABLE_DIR" "$NGINX_ENABLED_DIR" "$SYSTEMD_UNIT_DIR"; do
    valid_absolute_path "$path" || die "$EXIT_INVALID" "Unsafe or unsupported path: $path"
  done

  if [[ "$TEST_MODE" == 1 ]]; then
    [[ "$EUID" -ne 0 ]] || die "$EXIT_PRIVILEGE" 'Test mode refuses to run as root.'
    [[ -n "$TEST_ROOT" && -d "$TEST_ROOT" ]] || die "$EXIT_INVALID" 'NOVYRA_TEST_ROOT must name an existing temporary directory in test mode.'
    TEST_ROOT=$(cd -- "$TEST_ROOT" && pwd -P)
    for path in "$BASE_DIR" "$NGINX_AVAILABLE_DIR" "$NGINX_ENABLED_DIR" "$SYSTEMD_UNIT_DIR"; do
      [[ "$path" == "$TEST_ROOT" || "$path" == "$TEST_ROOT"/* ]] || die "$EXIT_INVALID" "Test-mode path is outside NOVYRA_TEST_ROOT: $path"
    done
  elif [[ "$TEST_MODE" != 0 ]]; then
    die "$EXIT_INVALID" 'NOVYRA_TEST_MODE must be unset or set to 1.'
  fi
}

require_root() {
  [[ "$TEST_MODE" == 1 ]] && return
  [[ "$EUID" -eq 0 ]] || die "$EXIT_PRIVILEGE" 'System installation changes /opt and Nginx configuration. Re-run with sudo from a normal account.'
}

determine_build_user() {
  if [[ "$TEST_MODE" == 1 ]]; then
    BUILD_USER=$(id -un)
    BUILD_GROUP=$(id -g)
    BUILD_HOME=${HOME:-/tmp}
    BUILD_UID=$(id -u)
    return
  fi

  if [[ "$EUID" -eq 0 ]]; then
    BUILD_USER=${SUDO_USER:-${NOVYRA_BUILD_USER:-}}
    [[ -n "$BUILD_USER" && "$BUILD_USER" != root ]] || die "$EXIT_PRIVILEGE" 'Do not build the frontend as root. Run sudo from the account that should own the repository, or set NOVYRA_BUILD_USER explicitly.'
    command -v runuser >/dev/null 2>&1 || die "$EXIT_DEPENDENCY" 'runuser is required to run Git and npm as the unprivileged build account.'
    local passwd_entry
    passwd_entry=$(getent passwd "$BUILD_USER") || die "$EXIT_PRIVILEGE" "Build account does not exist: $BUILD_USER"
    BUILD_HOME=$(printf '%s\n' "$passwd_entry" | cut -d: -f6)
    BUILD_UID=$(id -u "$BUILD_USER")
    BUILD_GROUP=$(id -gn "$BUILD_USER")
    [[ -n "$BUILD_HOME" && -d "$BUILD_HOME" ]] || die "$EXIT_PRIVILEGE" "Build account has no usable home directory: $BUILD_USER"
  else
    BUILD_USER=$(id -un)
    BUILD_GROUP=$(id -gn)
    BUILD_HOME=${HOME:-/tmp}
    BUILD_UID=$(id -u)
  fi
}

run_as_build_user() {
  if [[ "$EUID" -eq 0 && "$TEST_MODE" != 1 ]]; then
    runuser -u "$BUILD_USER" -- env HOME="$BUILD_HOME" "$@"
  else
    "$@"
  fi
}

detect_platform() {
  if [[ "$TEST_MODE" == 1 ]]; then
    [[ "${NOVYRA_TEST_OS_ID:-debian}" == debian ]] || die "$EXIT_UNSUPPORTED" 'Test OS must be Debian.'
    PLATFORM_ARCH=${NOVYRA_TEST_ARCH:-test-architecture}
    log "Test platform: Debian / $PLATFORM_ARCH"
    return
  fi

  [[ "$(uname -s)" == Linux ]] || die "$EXIT_UNSUPPORTED" 'This installer supports Debian-based Linux only.'
  local release_file=${NOVYRA_OS_RELEASE_FILE:-/etc/os-release}
  [[ -r "$release_file" ]] || die "$EXIT_UNSUPPORTED" "Cannot read operating-system identity: $release_file"

  local os_id='' os_like='' key value token compatible=0
  while IFS='=' read -r key value; do
    case "$key" in
      ID) os_id=${value%\"}; os_id=${os_id#\"}; os_id=${os_id%\'}; os_id=${os_id#\'} ;;
      ID_LIKE) os_like=${value%\"}; os_like=${os_like#\"}; os_like=${os_like%\'}; os_like=${os_like#\'} ;;
    esac
  done < "$release_file"

  [[ "$os_id" =~ ^[a-zA-Z0-9._-]+$ ]] || die "$EXIT_UNSUPPORTED" 'The operating system ID is missing or invalid.'
  if [[ "$os_id" == debian ]]; then
    compatible=1
  else
    for token in $os_like; do
      [[ "$token" == debian ]] && compatible=1
    done
  fi
  [[ "$compatible" -eq 1 ]] || die "$EXIT_UNSUPPORTED" "Unsupported distribution '$os_id'. Debian or a Debian derivative is required."

  if command -v dpkg >/dev/null 2>&1; then
    PLATFORM_ARCH=$(dpkg --print-architecture)
  else
    case "$(uname -m)" in
      x86_64) PLATFORM_ARCH=amd64 ;;
      aarch64) PLATFORM_ARCH=arm64 ;;
      armv7l) PLATFORM_ARCH=armhf ;;
      *) PLATFORM_ARCH=$(uname -m) ;;
    esac
  fi
  log "Detected Debian-compatible system: $os_id / $PLATFORM_ARCH"
}

check_dependencies() {
  local missing=() command_name
  for command_name in git node npm python3 curl flock nginx systemctl install mktemp readlink stat sha256sum; do
    command -v "$command_name" >/dev/null 2>&1 || missing+=("$command_name")
  done
  if [[ "$EUID" -eq 0 && "$TEST_MODE" != 1 ]]; then
    command -v runuser >/dev/null 2>&1 || missing+=(runuser)
    command -v getent >/dev/null 2>&1 || missing+=(getent)
  fi
  if ((${#missing[@]} > 0)); then
    die "$EXIT_DEPENDENCY" "Missing required commands: ${missing[*]}. Install Git, a supported Node.js/npm version, and Nginx, then retry. No packages were installed by this script."
  fi
  info 'Git, Node.js, npm, Python, curl, Nginx, and systemd command checks passed.'
}

ensure_directories() {
  [[ ! -L "$BASE_DIR" && ! -L "$REPOSITORY_DIR" && ! -L "$RELEASES_DIR" ]] || die "$EXIT_DEPLOY" 'A managed application directory is a symlink. Inspect it manually; installer paths are never followed through an existing symlink.'
  [[ ! -e "$BASE_DIR" || -d "$BASE_DIR" ]] || die "$EXIT_DEPLOY" "$BASE_DIR exists and is not a directory. Nothing was changed."
  [[ ! -e "$REPOSITORY_DIR" || -d "$REPOSITORY_DIR" ]] || die "$EXIT_DEPLOY" "$REPOSITORY_DIR exists and is not a directory. Nothing was changed."
  [[ ! -e "$RELEASES_DIR" || -d "$RELEASES_DIR" ]] || die "$EXIT_DEPLOY" "$RELEASES_DIR exists and is not a directory. Nothing was changed."
  if [[ "$EUID" -eq 0 ]]; then
    [[ -d "$BASE_DIR" ]] || install -d -m 0755 "$BASE_DIR"
    [[ -d "$REPOSITORY_DIR" ]] || install -d -m 0755 -o "$BUILD_USER" -g "$BUILD_GROUP" "$REPOSITORY_DIR"
    [[ -d "$RELEASES_DIR" ]] || install -d -m 0755 "$RELEASES_DIR"
  else
    mkdir -p -- "$BASE_DIR" "$REPOSITORY_DIR" "$RELEASES_DIR"
  fi
  if [[ "$TEST_MODE" != 1 ]]; then
    local base_metadata base_owner base_mode releases_metadata releases_owner releases_mode
    base_metadata=$(stat -c '%u %a' "$BASE_DIR") || die "$EXIT_DEPLOY" "Cannot inspect application-directory ownership: $BASE_DIR"
    IFS=' ' read -r base_owner base_mode <<< "$base_metadata"
    [[ "$base_owner" == 0 ]] || die "$EXIT_DEPLOY" "$BASE_DIR must be owned by root. No ownership changes were made."
    (( (8#$base_mode & 0022) == 0 )) || die "$EXIT_DEPLOY" "$BASE_DIR must not be group- or world-writable. No permission changes were made."
    releases_metadata=$(stat -c '%u %a' "$RELEASES_DIR") || die "$EXIT_DEPLOY" "Cannot inspect release-directory ownership: $RELEASES_DIR"
    IFS=' ' read -r releases_owner releases_mode <<< "$releases_metadata"
    [[ "$releases_owner" == 0 ]] || die "$EXIT_DEPLOY" "$RELEASES_DIR must be owned by root. Inspect and repair ownership deliberately; no ownership changes were made."
    (( (8#$releases_mode & 0022) == 0 )) || die "$EXIT_DEPLOY" "$RELEASES_DIR must not be group- or world-writable. Repair its permissions deliberately; no mode changes were made."
  fi
  run_as_build_user test -w "$REPOSITORY_DIR" || die "$EXIT_PRIVILEGE" "Build account '$BUILD_USER' cannot write $REPOSITORY_DIR. No recursive ownership changes were made; repair that directory deliberately and retry."
}

acquire_operation_lock() {
  local lock_file="$BASE_DIR/.installer.lock"
  [[ ! -L "$lock_file" && ( ! -e "$lock_file" || -f "$lock_file" ) ]] || die "$EXIT_DEPLOY" 'The installer lock path is not a regular file; inspect it manually.'
  (umask 077; : >> "$lock_file") || die "$EXIT_DEPLOY" 'Could not create the NOVYRA installer lock file.'
  exec 8>"$lock_file"
  flock -n 8 || die "$EXIT_DEPLOY" 'Another NOVYRA install, update, or rollback is already running.'
}

validate_remote_url() {
  local remote_url=$1
  case "$remote_url" in
    https://github.com/cyberscout168/Novyra-Server.git|https://github.com/cyberscout168/Novyra-Server|git@github.com:cyberscout168/Novyra-Server.git|git@github.com:cyberscout168/Novyra-Server)
      ;;
    *) die "$EXIT_GIT" 'Repository origin is not the official NOVYRA Server repository. Its URL was not printed; inspect it locally and restore the official origin before retrying.' ;;
  esac
}

validate_repository() {
  [[ -d "$REPOSITORY_DIR/.git" ]] || die "$EXIT_GIT" "$REPOSITORY_DIR is not a standard Git checkout. Move or inspect it manually; the installer will not overwrite it."
  run_as_build_user git -C "$REPOSITORY_DIR" rev-parse --is-inside-work-tree >/dev/null 2>&1 || die "$EXIT_GIT" 'The application repository is not valid Git metadata.'
  local remote_url branch
  remote_url=$(run_as_build_user git -C "$REPOSITORY_DIR" config --get remote.origin.url) || die "$EXIT_GIT" 'The repository has no origin remote.'
  validate_remote_url "$remote_url"
  branch=$(run_as_build_user git -C "$REPOSITORY_DIR" branch --show-current) || die "$EXIT_GIT" 'Cannot determine the local Git branch.'
  [[ "$branch" == "$TARGET_BRANCH" ]] || die "$EXIT_GIT" "Expected branch '$TARGET_BRANCH', found '$branch'. Switch branches manually before continuing."
  local changes
  changes=$(run_as_build_user git -C "$REPOSITORY_DIR" status --porcelain=v1 --untracked-files=all) || die "$EXIT_GIT" 'Cannot inspect the repository working tree.'
  [[ -z "$changes" ]] || die "$EXIT_GIT" 'The repository has uncommitted or untracked changes. Save or commit them manually before updating; no changes were overwritten.'
}

clone_repository() {
  if [[ -e "$REPOSITORY_DIR/.git" ]]; then
    validate_repository
    return
  fi
  [[ ! -L "$REPOSITORY_DIR" ]] || die "$EXIT_GIT" 'The repository path is a symlink; inspect it manually before installation.'
  if [[ -d "$REPOSITORY_DIR" ]]; then
    local existing
    existing=$(find "$REPOSITORY_DIR" -mindepth 1 -maxdepth 1 -print -quit)
    [[ -z "$existing" ]] || die "$EXIT_GIT" "$REPOSITORY_DIR is non-empty but is not a recognized checkout. Nothing was overwritten."
  elif [[ -e "$REPOSITORY_DIR" ]]; then
    die "$EXIT_GIT" "$REPOSITORY_DIR exists and is not a directory. Nothing was overwritten."
  fi
  info "Cloning $REMOTE_URL ($TARGET_BRANCH) as $BUILD_USER."
  run_as_build_user git clone --origin origin --single-branch --branch "$TARGET_BRANCH" "$REMOTE_URL" "$REPOSITORY_DIR" || die "$EXIT_GIT" 'Git clone failed. Check DNS, TLS, and repository access, then retry.'
  validate_repository
}

fetch_fast_forward() {
  validate_repository
  info "Fetching origin/$TARGET_BRANCH."
  run_as_build_user git -C "$REPOSITORY_DIR" fetch --no-tags origin "refs/heads/$TARGET_BRANCH" || die "$EXIT_GIT" 'Git fetch failed. The active release was left unchanged.'
  local local_sha remote_sha
  local_sha=$(run_as_build_user git -C "$REPOSITORY_DIR" rev-parse HEAD) || die "$EXIT_GIT" 'Cannot read the local commit.'
  remote_sha=$(run_as_build_user git -C "$REPOSITORY_DIR" rev-parse FETCH_HEAD) || die "$EXIT_GIT" 'Cannot read the fetched remote commit.'
  [[ "$remote_sha" =~ ^[0-9a-fA-F]{40,64}$ ]] || die "$EXIT_GIT" 'The fetched branch did not resolve to a valid commit SHA.'

  if [[ "$local_sha" == "$remote_sha" ]]; then
    info "Repository is already at $local_sha."
    return
  fi
  run_as_build_user git -C "$REPOSITORY_DIR" merge-base --is-ancestor "$local_sha" "$remote_sha" || die "$EXIT_GIT" "Local main ($local_sha) is ahead of or has diverged from origin/main ($remote_sha). No merge or reset was performed; inspect the history and recover manually."
  run_as_build_user git -C "$REPOSITORY_DIR" merge --ff-only "$remote_sha" || die "$EXIT_GIT" 'Fast-forward failed. No reset or forced update was attempted.'
  info "Repository fast-forwarded to $remote_sha."
}

verify_project_requirements() {
  local package_file="$REPOSITORY_DIR/package.json"
  [[ -f "$package_file" ]] || die "$EXIT_BUILD" 'package.json is missing from the repository.'

  local node_version
  node_version=$(run_as_build_user node -p 'process.versions.node') || die "$EXIT_DEPENDENCY" 'Cannot determine the build account Node.js version.'
  if ! run_as_build_user node - "$package_file" "$node_version" <<'NODE'
const fs = require('node:fs');
const [, , packagePath, versionText] = process.argv;
const pkg = JSON.parse(fs.readFileSync(packagePath, 'utf8'));
const spec = pkg.engines?.node;
const version = versionText.split('.').map(Number);
const compare = (a, b) => {
  for (let i = 0; i < 3; i += 1) {
    if ((a[i] ?? 0) !== (b[i] ?? 0)) return (a[i] ?? 0) > (b[i] ?? 0) ? 1 : -1;
  }
  return 0;
};
const satisfies = (range) => {
  const caret = range.match(/^\^(\d+)\.(\d+)\.(\d+)$/);
  if (caret) {
    const minimum = caret.slice(1).map(Number);
    const ceiling = [minimum[0] + 1, 0, 0];
    return compare(version, minimum) >= 0 && compare(version, ceiling) < 0;
  }
  const lower = range.match(/^>=(\d+)\.(\d+)\.(\d+)$/);
  if (lower) return compare(version, lower.slice(1).map(Number)) >= 0;
  return false;
};
if (typeof spec !== 'string' || !spec.split('||').some((part) => satisfies(part.trim()))) {
  process.stderr.write(`Node.js ${versionText} does not satisfy package.json engines.node (${spec ?? 'not declared'}).\n`);
  process.exit(1);
}
for (const script of ['typecheck', 'build']) {
  if (typeof pkg.scripts?.[script] !== 'string' || pkg.scripts[script].length === 0) {
    process.stderr.write(`Required npm script is missing: ${script}\n`);
    process.exit(1);
  }
}
NODE
  then
    die "$EXIT_DEPENDENCY" "Node.js $node_version is incompatible with package.json or the required typecheck/build scripts are missing. Install a supported Node.js version (Vite 6: ^18, ^20, or >=22)."
  fi
  info "Node.js $node_version satisfies package.json; typecheck and build scripts are present."

  [[ -f "$REPOSITORY_DIR/pyproject.toml" && -f "$REPOSITORY_DIR/backend/app/main.py" ]] || die "$EXIT_BUILD" 'Backend package metadata or API entry point is missing.'
  local python_version
  python_version=$(run_as_build_user python3 -c 'import sys; print(f"{sys.version_info.major}.{sys.version_info.minor}")') || die "$EXIT_DEPENDENCY" 'Cannot determine the build account Python version.'
  if ! run_as_build_user python3 - "$python_version" "$REPOSITORY_DIR/backend" <<'PY'
import ast
import pathlib
import sys

major, minor = map(int, sys.argv[1].split("."))
if (major, minor) < (3, 11):
    raise SystemExit(f"Python {major}.{minor} is below the required Python 3.11.")
for source in pathlib.Path(sys.argv[2]).rglob("*.py"):
    ast.parse(source.read_text(encoding="utf-8"), filename=str(source))
PY
  then
    die "$EXIT_DEPENDENCY" "Python $python_version is unsupported or backend Python syntax validation failed; Python 3.11+ is required."
  fi
  info "Python $python_version satisfies the backend runtime requirement and backend syntax validation passed."
}

build_application() {
  info 'Installing locked frontend dependencies as an unprivileged account.'
  run_as_build_user npm --prefix "$REPOSITORY_DIR" ci || die "$EXIT_BUILD" 'npm ci failed. The active release remains unchanged.'
  info 'Running the project TypeScript check.'
  run_as_build_user npm --prefix "$REPOSITORY_DIR" run typecheck || die "$EXIT_BUILD" 'TypeScript validation failed. The active release remains unchanged.'
  info 'Building the production frontend.'
  run_as_build_user npm --prefix "$REPOSITORY_DIR" run build || die "$EXIT_BUILD" 'Production build failed. The active release remains unchanged.'
  [[ -f "$REPOSITORY_DIR/dist/index.html" ]] || die "$EXIT_BUILD" 'Build completed without dist/index.html; refusing to deploy an incomplete output.'
  local symlink
  symlink=$(find "$REPOSITORY_DIR/dist" -type l -print -quit)
  [[ -z "$symlink" ]] || die "$EXIT_BUILD" "Build output contains a symlink ($symlink); refusing to serve content outside the release directory."
  info 'TypeScript check and production build passed.'
}

validate_release_dir() {
  local directory=$1 expected_sha=$2 marker owner mode writable symlink unexpected_owner unreadable
  [[ ! -L "$directory" && -d "$directory" && -f "$directory/index.html" && -f "$directory/backend/app/main.py" && -x "$directory/.venv/bin/python" && -f "$directory/.release-manifest.sha256" && -f "$directory/.novyra-release" ]] || return 1
  IFS= read -r marker < "$directory/.novyra-release" || return 1
  [[ "$marker" == "$expected_sha" ]] || return 1
  symlink=$(find "$directory" -xdev -type l -print -quit) || return 1
  [[ -z "$symlink" ]] || return 1
  if [[ "$TEST_MODE" != 1 ]]; then
    read -r owner mode < <(stat -c '%u %a' "$directory") || return 1
    [[ "$owner" == 0 ]] || return 1
    (( (8#$mode & 0022) == 0 )) || return 1
    unexpected_owner=$(find "$directory" -xdev ! -uid 0 -print -quit) || return 1
    [[ -z "$unexpected_owner" ]] || return 1
  fi
  writable=$(find "$directory" -xdev -perm /022 -print -quit) || return 1
  [[ -z "$writable" ]] || return 1
  unreadable=$(find "$directory" -xdev -type f ! -perm -004 -print -quit) || return 1
  [[ -z "$unreadable" ]] || return 1
  unreadable=$(find "$directory" -xdev -type d ! -perm -001 -print -quit) || return 1
  [[ -z "$unreadable" ]] || return 1
  (cd -- "$directory" && sha256sum --check --status .release-manifest.sha256)
}

validate_legacy_release_dir() {
  local directory=$1 expected_sha=$2 marker owner mode writable symlink unexpected_owner unreadable
  [[ ! -L "$directory" && -d "$directory" && -f "$directory/index.html" && -f "$directory/.novyra-release" ]] || return 1
  [[ ! -e "$directory/backend" && ! -e "$directory/.venv" ]] || return 1
  IFS= read -r marker < "$directory/.novyra-release" || return 1
  [[ "$marker" == "$expected_sha" ]] || return 1
  symlink=$(find "$directory" -xdev -type l -print -quit) || return 1
  [[ -z "$symlink" ]] || return 1
  if [[ "$TEST_MODE" != 1 ]]; then
    read -r owner mode < <(stat -c '%u %a' "$directory") || return 1
    [[ "$owner" == 0 ]] || return 1
    (( (8#$mode & 0022) == 0 )) || return 1
    unexpected_owner=$(find "$directory" -xdev ! -uid 0 -print -quit) || return 1
    [[ -z "$unexpected_owner" ]] || return 1
  fi
  writable=$(find "$directory" -xdev -perm /022 -print -quit) || return 1
  [[ -z "$writable" ]] || return 1
  unreadable=$(find "$directory" -xdev -type f ! -perm -004 -print -quit) || return 1
  [[ -z "$unreadable" ]] || return 1
  unreadable=$(find "$directory" -xdev -type d ! -perm -001 -print -quit) || return 1
  [[ -z "$unreadable" ]]
}

prepare_release() {
  local sha=$1
  local release_dir="$RELEASES_DIR/release-$sha"
  if [[ -e "$release_dir" || -L "$release_dir" ]]; then
    [[ ! -L "$release_dir" ]] || die "$EXIT_DEPLOY" "Release path is an unexpected symlink: $release_dir"
    validate_release_dir "$release_dir" "$sha" || die "$EXIT_DEPLOY" "Release directory exists but is incomplete or has a different marker: $release_dir. It was not overwritten."
    info "Reusing validated release $sha."
    PREPARED_RELEASE_DIR=$release_dir
    return
  fi

  STAGING_DIR=$(mktemp -d "$RELEASES_DIR/.staging-$sha.XXXXXX") || die "$EXIT_DEPLOY" 'Could not create a staging release directory.'
  cp -R --preserve=mode,timestamps -- "$REPOSITORY_DIR/dist/." "$STAGING_DIR/" || die "$EXIT_DEPLOY" 'Could not copy frontend output into the staging release.'
  cp -R --preserve=mode,timestamps -- "$REPOSITORY_DIR/backend" "$STAGING_DIR/backend" || die "$EXIT_DEPLOY" 'Could not copy backend source into the staging release.'
  cp --preserve=mode,timestamps -- "$REPOSITORY_DIR/pyproject.toml" "$STAGING_DIR/pyproject.toml" || die "$EXIT_DEPLOY" 'Could not copy backend package metadata into the staging release.'
  chmod 0755 "$STAGING_DIR"
  if [[ "$EUID" -eq 0 && "$TEST_MODE" != 1 ]]; then chown -R "$BUILD_USER:$BUILD_GROUP" "$STAGING_DIR"; fi

  info "Building the backend runtime inside staged release $sha."
  run_as_build_user python3 -m venv "$STAGING_DIR/.venv" || die "$EXIT_BUILD" 'Could not create the release-local Python environment.'
  run_as_build_user env -i \
    HOME="$BUILD_HOME" \
    PATH='/usr/local/bin:/usr/bin:/bin' \
    PIP_CONFIG_FILE=/dev/null \
    PIP_INDEX_URL=https://pypi.org/simple \
    PIP_EXTRA_INDEX_URL= \
    PIP_FIND_LINKS= \
    PIP_NO_INDEX=0 \
    PIP_NO_INPUT=1 \
    PIP_DISABLE_PIP_VERSION_CHECK=1 \
    PYTHONNOUSERSITE=1 \
    "$STAGING_DIR/.venv/bin/python" -m pip install --disable-pip-version-check --no-input "$STAGING_DIR" || die "$EXIT_BUILD" 'Backend dependency/package installation failed; the active release was not changed.'
  run_as_build_user "$STAGING_DIR/.venv/bin/python" -c 'from backend.app.main import app; assert any(route.path == "/api/v1/health" for route in app.routes)' || die "$EXIT_BUILD" 'Backend import or health-route validation failed; the active release was not changed.'

  printf '%s\n' "$sha" > "$STAGING_DIR/.novyra-release" || die "$EXIT_DEPLOY" 'Could not write release integrity metadata.'
  (cd -- "$STAGING_DIR" && find . -type f ! -name .novyra-release ! -name .release-manifest.sha256 -print0 | LC_ALL=C sort -z | xargs -0 sha256sum) > "$STAGING_DIR/.release-manifest.sha256" || die "$EXIT_DEPLOY" 'Could not create the release integrity manifest.'
  chmod -R a-w,go+rX "$STAGING_DIR" || die "$EXIT_DEPLOY" 'Could not make the validated release read-only.'
  chmod 0644 "$STAGING_DIR/.novyra-release"
  chmod 0644 "$STAGING_DIR/.release-manifest.sha256"
  if [[ "$EUID" -eq 0 && "$TEST_MODE" != 1 ]]; then chown -R root:root "$STAGING_DIR"; fi

  local unreadable writable
  unreadable=$(find "$STAGING_DIR" -type f ! -perm -004 -print -quit)
  [[ -z "$unreadable" ]] || die "$EXIT_DEPLOY" "Release file is not readable by Nginx/backend: $unreadable"
  unreadable=$(find "$STAGING_DIR" -type d ! -perm -001 -print -quit)
  [[ -z "$unreadable" ]] || die "$EXIT_DEPLOY" "Release directory is not traversable by Nginx/backend: $unreadable"
  writable=$(find "$STAGING_DIR" -xdev -perm /022 -print -quit)
  [[ -z "$writable" ]] || die "$EXIT_DEPLOY" "Release path is group/world-writable: $writable"
  validate_release_dir "$STAGING_DIR" "$sha" || die "$EXIT_DEPLOY" 'The staged frontend/backend release failed integrity validation.'
  mv -- "$STAGING_DIR" "$release_dir" || die "$EXIT_DEPLOY" 'Could not atomically finalize the validated release.'
  STAGING_DIR=''
  info "Validated unified frontend/backend release $sha."
  PREPARED_RELEASE_DIR=$release_dir
}

render_nginx_site() {
  local template="$REPOSITORY_DIR/deploy/nginx/novyra-server.conf"
  local root_value=$CURRENT_LINK
  local maintenance_value="$BASE_DIR/.maintenance"
  [[ -f "$template" ]] || die "$EXIT_DEPLOY" "Nginx template is missing: $template"
  NGINX_TEMP=$(mktemp "$NGINX_AVAILABLE_DIR/.novyra-server.conf.XXXXXX") || die "$EXIT_DEPLOY" 'Could not create a temporary Nginx configuration.'
  sed -e "s|@NOVYRA_ROOT@|$root_value|g" -e "s|@NOVYRA_MAINTENANCE_FILE@|$maintenance_value|g" "$template" > "$NGINX_TEMP" || die "$EXIT_DEPLOY" 'Could not render Nginx configuration.'
}

render_legacy_nginx_site() {
  local template="$REPOSITORY_DIR/deploy/nginx/novyra-server-legacy.conf"
  [[ -f "$template" ]] || die "$EXIT_DEPLOY" 'The known legacy Nginx template is missing; existing configuration will not be replaced.'
  NGINX_LEGACY_TEMP=$(mktemp "$NGINX_AVAILABLE_DIR/.novyra-legacy.conf.XXXXXX") || die "$EXIT_DEPLOY" 'Could not create a temporary legacy Nginx comparison file.'
  sed "s|@NOVYRA_ROOT@|$CURRENT_LINK|g" "$template" > "$NGINX_LEGACY_TEMP" || die "$EXIT_DEPLOY" 'Could not render the legacy Nginx comparison file.'
}

install_nginx_site() {
  local available="$NGINX_AVAILABLE_DIR/$NGINX_SITE"
  local enabled="$NGINX_ENABLED_DIR/$NGINX_SITE"
  local existing_target
  mkdir -p -- "$NGINX_AVAILABLE_DIR" "$NGINX_ENABLED_DIR" || die "$EXIT_DEPLOY" 'Could not create the dedicated Nginx site directories.'
  render_nginx_site

  if [[ -e "$available" || -L "$available" ]]; then
    [[ -f "$available" && ! -L "$available" ]] || die "$EXIT_DEPLOY" "Refusing to replace a non-regular Nginx site path: $available"
    if ! cmp -s -- "$NGINX_TEMP" "$available"; then
      render_legacy_nginx_site
      cmp -s -- "$NGINX_LEGACY_TEMP" "$available" || die "$EXIT_DEPLOY" "A customized or unrecognized Nginx configuration already exists at $available. It was not modified."
      NGINX_BACKUP_PATH="$available.legacy-backup"
      if [[ -e "$NGINX_BACKUP_PATH" || -L "$NGINX_BACKUP_PATH" ]]; then
        [[ -f "$NGINX_BACKUP_PATH" && ! -L "$NGINX_BACKUP_PATH" ]] || die "$EXIT_DEPLOY" 'The legacy configuration backup path is not a regular file.'
        cmp -s -- "$NGINX_BACKUP_PATH" "$available" || die "$EXIT_DEPLOY" 'A different legacy backup already exists; it was preserved.'
      else
        cp -p -- "$available" "$NGINX_BACKUP_PATH" || die "$EXIT_DEPLOY" 'Could not preserve the existing managed Nginx configuration.'
      fi
      install -m 0644 -- "$NGINX_TEMP" "$available" || die "$EXIT_DEPLOY" 'Could not atomically install the unified frontend/backend Nginx configuration.'
      NGINX_CONFIG_UPDATED=1
    fi
  else
    install -m 0644 -- "$NGINX_TEMP" "$available" || die "$EXIT_DEPLOY" 'Could not install the dedicated Nginx site file.'
    NGINX_CONFIG_CREATED=1
  fi

  if [[ -e "$enabled" || -L "$enabled" ]]; then
    [[ -L "$enabled" ]] || die "$EXIT_DEPLOY" "Refusing to replace an existing Nginx site entry: $enabled"
    existing_target=$(readlink -- "$enabled") || die "$EXIT_DEPLOY" "Cannot inspect Nginx site link: $enabled"
    [[ "$existing_target" == "$available" ]] || die "$EXIT_DEPLOY" "Nginx site link points elsewhere ($existing_target); it was not changed."
  else
    ln -s -- "$available" "$enabled" || die "$EXIT_DEPLOY" 'Could not enable the NOVYRA Nginx site.'
    NGINX_LINK_CREATED=1
  fi

  info 'Validating Nginx configuration before changing the active release.'
  if ! nginx -t; then
    if [[ "$NGINX_CONFIG_UPDATED" -eq 1 && -n "$NGINX_BACKUP_PATH" && -f "$NGINX_BACKUP_PATH" ]]; then install -m 0644 -- "$NGINX_BACKUP_PATH" "$available"; fi
    die "$EXIT_DEPLOY" 'nginx -t failed. The active release is unchanged; legacy configuration was restored when migrated.'
  fi
}

install_backend_unit() {
  local template="$REPOSITORY_DIR/deploy/systemd/novyra-backend.service.in"
  local destination="$SYSTEMD_UNIT_DIR/$BACKEND_SERVICE"
  mkdir -p -- "$SYSTEMD_UNIT_DIR" || die "$EXIT_DEPLOY" 'Could not access the systemd unit directory.'
  [[ -f "$template" ]] || die "$EXIT_DEPLOY" 'The backend systemd unit template is missing.'
  SYSTEMD_UNIT_TEMP=$(mktemp "$SYSTEMD_UNIT_DIR/.novyra-backend.service.XXXXXX") || die "$EXIT_DEPLOY" 'Could not create a temporary systemd unit.'
  sed "s|@NOVYRA_CURRENT@|$CURRENT_LINK|g" "$template" > "$SYSTEMD_UNIT_TEMP" || die "$EXIT_DEPLOY" 'Could not render the backend systemd unit.'
  chmod 0644 "$SYSTEMD_UNIT_TEMP"
  if [[ -e "$destination" || -L "$destination" ]]; then
    [[ -f "$destination" && ! -L "$destination" ]] || die "$EXIT_DEPLOY" 'Refusing to replace a non-regular backend systemd unit path.'
    cmp -s -- "$SYSTEMD_UNIT_TEMP" "$destination" || die "$EXIT_DEPLOY" 'A different unit already exists at novyra-backend.service. It was not overwritten.'
  else
    install -m 0644 -- "$SYSTEMD_UNIT_TEMP" "$destination" || die "$EXIT_DEPLOY" 'Could not install the NOVYRA backend service unit.'
    SYSTEMD_UNIT_CREATED=1
  fi
  rm -f -- "$SYSTEMD_UNIT_TEMP"
  SYSTEMD_UNIT_TEMP=''
  if ! systemctl is-enabled --quiet "$BACKEND_SERVICE"; then
    systemctl enable "$BACKEND_SERVICE" || die "$EXIT_DEPLOY" 'Could not enable the NOVYRA backend service for startup.'
    SYSTEMD_ENABLED_CREATED=1
  fi
  systemctl daemon-reload || die "$EXIT_DEPLOY" 'systemd could not load the NOVYRA backend service unit.'
  info 'Backend service unit validated and enabled.'
}

validate_release_link() {
  local link=$1 target sha
  [[ -L "$link" ]] || return 1
  target=$(readlink -- "$link") || return 1
  [[ "$target" =~ ^releases/release-([0-9a-fA-F]{40,64})$ ]] || return 1
  sha=${BASH_REMATCH[1]}
  validate_release_dir "$BASE_DIR/$target" "$sha" || validate_legacy_release_dir "$BASE_DIR/$target" "$sha" || return 1
  printf '%s\n' "$target"
}

atomic_link() {
  local path=$1 target=$2 name temp
  name=${path##*/}
  temp="$BASE_DIR/.$name.tmp.$$"
  [[ ! -e "$temp" && ! -L "$temp" ]] || return 1
  ln -s -- "$target" "$temp" || return 1
  if ! mv -Tf -- "$temp" "$path"; then
    rm -f -- "$temp"
    return 1
  fi
}

restore_link() {
  local path=$1 existed=$2 old_target=$3
  if [[ "$existed" -eq 1 ]]; then
    atomic_link "$path" "$old_target"
  elif [[ -L "$path" ]]; then
    rm -f -- "$path"
  else
    [[ ! -e "$path" ]]
  fi
}

reload_nginx() {
  if systemctl is-active --quiet nginx; then
    systemctl reload nginx
  else
    systemctl start nginx
  fi
}

activate_release() {
  local new_target=$1 sha=${1#releases/release-} expected_owner=0
  [[ "$new_target" =~ ^releases/release-[0-9a-fA-F]{40,64}$ ]] || die "$EXIT_DEPLOY" 'Invalid release target.'
  if [[ "$TEST_MODE" == 1 ]]; then
    expected_owner=$BUILD_UID
    NOVYRA_RELEASE_EXPECTED_UID=$expected_owner NOVYRA_LOCK_DIR="$TEST_ROOT/locks" bash "$REPOSITORY_DIR/deploy/release-activate.sh" "$BASE_DIR" "$sha" \
      || die "$EXIT_DEPLOY" 'Unified release activation or recovery failed; inspect the explicit release helper output.'
  else
    NOVYRA_RELEASE_EXPECTED_UID=$expected_owner bash "$REPOSITORY_DIR/deploy/release-activate.sh" "$BASE_DIR" "$sha" \
      || die "$EXIT_DEPLOY" 'Unified release activation or recovery failed; inspect the explicit release helper output.'
  fi
  KEEP_NGINX_CONFIG=1
  KEEP_SYSTEMD_UNIT=1
  log "Unified frontend/backend release $sha is active and healthy."
}

show_status() {
  log 'Installation status'
  if [[ -d "$REPOSITORY_DIR/.git" ]]; then
    local commit branch remote_url
    commit=$(git -C "$REPOSITORY_DIR" rev-parse HEAD 2>/dev/null || true)
    branch=$(git -C "$REPOSITORY_DIR" branch --show-current 2>/dev/null || true)
    remote_url=$(git -C "$REPOSITORY_DIR" config --get remote.origin.url 2>/dev/null || true)
    printf '  Repository: %s\n  Branch: %s\n  Commit: %s\n' "$REPOSITORY_DIR" "${branch:-unknown}" "${commit:-unknown}"
    if [[ "$remote_url" == "$REMOTE_URL" || "$remote_url" == https://github.com/cyberscout168/Novyra-Server || "$remote_url" == git@github.com:cyberscout168/Novyra-Server.git || "$remote_url" == git@github.com:cyberscout168/Novyra-Server ]]; then
      printf '  Origin: official NOVYRA Server repository\n'
    elif [[ -n "$remote_url" ]]; then
      printf '  Origin: unrecognized (redacted)\n'
    fi
  else
    printf '  Repository: not installed\n'
  fi

  if [[ -L "$CURRENT_LINK" ]]; then
    local active
    if active=$(validate_release_link "$CURRENT_LINK"); then
      local sha=${active#releases/release-}
      printf '  Active release: %s\n  Access: http://127.0.0.1:8088/ (local only)\n' "$sha"
      if [[ -f "$BASE_DIR/$active/.venv/bin/python" ]]; then printf '  Release type: unified frontend/backend\n'; else printf '  Release type: legacy frontend-only (API unavailable)\n'; fi
      if [[ -L "$PREVIOUS_LINK" ]]; then
        local previous
        previous=$(validate_release_link "$PREVIOUS_LINK" 2>/dev/null || true)
        printf '  Previous release: %s\n' "${previous#releases/release-}"
      else
        printf '  Previous release: none\n'
      fi
    else
      printf '  Active release: invalid or incomplete symlink\n'
      return "$EXIT_DEPLOY"
    fi
  elif [[ -e "$CURRENT_LINK" ]]; then
    printf '  Active release: unmanaged path exists; inspect manually\n'
    return "$EXIT_DEPLOY"
  else
    printf '  Active release: not installed\n'
  fi

  if command -v systemctl >/dev/null 2>&1 && systemctl is-active --quiet nginx; then
    printf '  Nginx: active\n'
  else
    printf '  Nginx: not active or unavailable\n'
  fi
  if command -v systemctl >/dev/null 2>&1 && systemctl is-active --quiet "$BACKEND_SERVICE"; then
    printf '  Backend systemd: active\n'
  else
    printf '  Backend systemd: not active or unavailable\n'
  fi
  if [[ -L "$CURRENT_LINK" ]] && command -v curl >/dev/null 2>&1; then
    if curl --fail --silent --max-time 3 http://127.0.0.1:8765/api/v1/health | python3 -c 'import json,sys; d=json.load(sys.stdin); sys.exit(0 if d.get("data",{}).get("status")=="ok" and d.get("meta",{}).get("api_version")=="v1" else 1)' >/dev/null 2>&1; then
      printf '  Backend API: healthy\n'
    else
      printf '  Backend API: unhealthy or unavailable\n'
    fi
    if curl --fail --silent --max-time 3 http://127.0.0.1:8088/ >/dev/null 2>&1 && curl --fail --silent --max-time 3 http://127.0.0.1:8088/api/v1/health | python3 -c 'import json,sys; d=json.load(sys.stdin); sys.exit(0 if d.get("data",{}).get("status")=="ok" else 1)' >/dev/null 2>&1; then
      printf '  Frontend and Nginx API proxy: responding\n'
    else
      printf '  Frontend or Nginx API proxy: unhealthy or unavailable\n'
    fi
  fi
}

run_install_or_update() {
  local mode=$1
  validate_paths
  require_root
  determine_build_user
  detect_platform
  check_dependencies

  if [[ "$mode" == update && ! -d "$REPOSITORY_DIR/.git" ]]; then
    die "$EXIT_GIT" 'No recognized NOVYRA repository exists. Run ./install.sh install first.'
  fi
  if [[ "$mode" == install && -L "$CURRENT_LINK" ]]; then
    log 'NOVYRA already has an active release. Use ./install.sh update to deploy a newer version.'
    return
  fi
  if [[ "$mode" == install && -e "$CURRENT_LINK" ]]; then
    die "$EXIT_DEPLOY" 'The active path exists but is not a managed release symlink. Nothing was overwritten.'
  fi

  ensure_directories
  acquire_operation_lock
  if [[ -d "$REPOSITORY_DIR/.git" ]]; then
    info 'Validating existing repository before any update.'
    validate_repository
    fetch_fast_forward
  else
    clone_repository
  fi
  verify_project_requirements
  build_application

  local sha release_dir release_target
  sha=$(run_as_build_user git -C "$REPOSITORY_DIR" rev-parse HEAD) || die "$EXIT_GIT" 'Cannot identify the built repository commit.'
  prepare_release "$sha"
  release_dir=$PREPARED_RELEASE_DIR
  release_target="releases/${release_dir##*/}"

  install_nginx_site
  install_backend_unit
  activate_release "$release_target"
  log "Installation complete. Active commit: $sha"
  log 'Open http://127.0.0.1:8088 on the server, or use the documented SSH tunnel from an administrator workstation.'
  log 'Previous releases are retained. Run ./install.sh rollback to restore the prior release.'
}

run_rollback() {
  validate_paths
  require_root
  acquire_operation_lock
  detect_platform
  check_dependencies
  [[ -L "$CURRENT_LINK" ]] || die "$EXIT_DEPLOY" 'There is no active NOVYRA release to roll back.'
  [[ -L "$PREVIOUS_LINK" ]] || die "$EXIT_DEPLOY" 'There is no recorded previous release to restore.'

  local current previous
  current=$(validate_release_link "$CURRENT_LINK") || die "$EXIT_DEPLOY" 'The current release link is invalid; no change was made.'
  previous=$(validate_release_link "$PREVIOUS_LINK") || die "$EXIT_DEPLOY" 'The previous release link is invalid; no change was made.'
  [[ "$current" != "$previous" ]] || die "$EXIT_DEPLOY" 'Current and previous point to the same release; no rollback is needed.'
  [[ -f "$NGINX_AVAILABLE_DIR/$NGINX_SITE" && -L "$NGINX_ENABLED_DIR/$NGINX_SITE" ]] || die "$EXIT_DEPLOY" 'The managed Nginx site is missing; repair it before rollback.'
  nginx -t || die "$EXIT_DEPLOY" 'nginx -t failed; the active release was not changed.'
  activate_release "$previous"
  local sha=${previous#releases/release-}
  log "Rollback complete. Active commit: $sha"
}

default_action() {
  validate_paths
  if [[ -L "$CURRENT_LINK" && -d "$REPOSITORY_DIR/.git" ]]; then
    if [[ -t 0 ]]; then
      printf '[NOVYRA] An installation exists. Update it now? [y/N] '
      local answer
      IFS= read -r answer || answer=''
      case "$answer" in
        y|Y|yes|YES) run_install_or_update update ;;
        *) show_status ;;
      esac
    else
      info 'An installation already exists. No changes made; run ./install.sh update to update it.'
      show_status
    fi
  else
    run_install_or_update install
  fi
}

main() {
  printf '\n  NOVYRA SERVER  ·  INSTALLER\n\n'
  case "${1:-}" in
    help) [[ "$#" -eq 1 ]] || die "$EXIT_INVALID" 'help accepts no additional arguments.'; show_help ;;
    status) [[ "$#" -eq 1 ]] || die "$EXIT_INVALID" 'status accepts no additional arguments.'; validate_paths; show_status ;;
    install) [[ "$#" -eq 1 ]] || die "$EXIT_INVALID" 'install accepts no additional arguments.'; run_install_or_update install ;;
    update) [[ "$#" -eq 1 ]] || die "$EXIT_INVALID" 'update accepts no additional arguments.'; run_install_or_update update ;;
    rollback) [[ "$#" -eq 1 ]] || die "$EXIT_INVALID" 'rollback accepts no additional arguments.'; run_rollback ;;
    '') [[ "$#" -eq 0 ]] || die "$EXIT_INVALID" 'Unexpected arguments.'; default_action ;;
    *) die "$EXIT_INVALID" "Unknown command: $1. Run ./install.sh help." ;;
  esac
}

main "$@"
