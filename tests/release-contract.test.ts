import assert from 'node:assert/strict';
import { readFile } from 'node:fs/promises';
import { test } from 'node:test';

const activation = await readFile(new URL('../deploy/release-activate.sh', import.meta.url), 'utf8');
const service = await readFile(new URL('../deploy/systemd/novyra-backend.service.in', import.meta.url), 'utf8');
const nginx = await readFile(new URL('../deploy/nginx/novyra-server.conf', import.meta.url), 'utf8');
const installer = await readFile(new URL('../install.sh', import.meta.url), 'utf8');
const bootstrap = await readFile(new URL('../bootstrap.sh', import.meta.url), 'utf8');
const manifest = await readFile(new URL('../deploy/release-manifest.py', import.meta.url), 'utf8');
const buildUser = await readFile(new URL('../deploy/build-user.sh', import.meta.url), 'utf8');
const smoke = await readFile(new URL('./installer-smoke.sh', import.meta.url), 'utf8');
const buildUserTest = await readFile(new URL('./build-user-config.sh', import.meta.url), 'utf8');

test('release helper validates complete manifest metadata before switching', () => {
  assert.match(activation, /python3 "\$MANIFEST_TOOL" verify/);
  assert.match(activation, /MANIFEST_TOOL="\$SCRIPT_DIR\/release-manifest\.py"/);
  assert.match(manifest, /release contents or metadata do not match the manifest/);
  assert.match(manifest, /unexpected hard links/);
  assert.match(manifest, /O_NOFOLLOW/);
  assert.match(manifest, /unsupported special file in release/);
  assert.match(installer, /release integrity manifest/);
  assert.match(installer, /release-manifest\.py" create/);
  assert.match(installer, /IFS=' ' read -r base_owner base_mode/);
  assert.match(installer, /IFS=' ' read -r releases_owner releases_mode/);
  assert.match(activation, /IFS=' ' read -r base_owner base_mode/);
  assert.match(activation, /IFS=' ' read -r releases_owner releases_mode/);
  assert.match(activation, /LOCK_DIR='\/run\/lock'/);
  assert.match(installer, /BASE_DIR must not be group- or world-writable/);
  assert.match(installer, /Validated unified frontend\/backend release/);
});

test('release validator accepts only contained relative virtual-environment symlinks', () => {
  assert.match(manifest, /symlink is only permitted inside the release virtual environment/);
  assert.match(manifest, /symlink target must be contained and relative/);
  assert.match(manifest, /release symlink target escapes the release/);
  assert.match(manifest, /release symlink is broken or cyclic/);
  assert.match(manifest, /entry\["target"\] = _safe_symlink_target/);
  assert.match(installer, /python3 -m venv --copies/);
  assert.match(smoke, /contained venv symlink validation/);
});

test('bootstrap is restricted to Debian 13 amd64 and installs only missing packages', () => {
  assert.match(bootstrap, /Only Debian 13 \(Trixie\) is supported/);
  assert.match(bootstrap, /Only Debian amd64 is supported/);
  assert.match(bootstrap, /run_apt install --yes --no-install-recommends --no-remove --no-upgrade/);
  assert.match(bootstrap, /env -i "\$\{installer_environment\[@\]\}"/);
  assert.match(bootstrap, /node_version_satisfies/);
  assert.match(bootstrap, /package\.json engines\.node/);
  assert.match(bootstrap, /run_apt update/);
});

test('activation enters maintenance and restores both pointers after failure', () => {
  assert.match(activation, /\[NOVYRA release\] ERROR \(phase=/);
  assert.match(activation, /original activation exit status .* is preserved/);
  assert.match(activation, /write_maintenance/);
  assert.match(activation, /set_link "\$CURRENT_LINK" "\$NEW_TARGET"/);
  assert.match(activation, /recover_previous/);
  assert.match(activation, /Automatic recovery succeeded; the previous release is healthy/i);
  assert.match(activation, /health_frontend_and_proxy/);
  assert.match(activation, /curl[\s\S]*?127\.0\.0\.1:8765/);
  assert.match(activation, /curl.*127\.0\.0\.1:8088/);
  assert.match(installer, /activate_release "\$previous"/);
});

test('recovery restores pointers even when it cannot refresh maintenance mode', () => {
  const recovery = activation.match(/recover_previous\(\) \{([\s\S]*?)\n\}/)?.[1];
  assert.ok(recovery);
  const pointerRestore = recovery.indexOf('set_link "$CURRENT_LINK"');
  assert.ok(pointerRestore > 0);
  assert.doesNotMatch(recovery.slice(0, pointerRestore), /return 1/);
  assert.match(recovery, /maintenance guard is unavailable/);
  assert.match(smoke, /MOCK_MKTEMP_FAIL_MAINTENANCE_ONCE/);
  assert.match(smoke, /maintenance-guard failure still restores prior release pointers/);
});

test('service and reverse proxy retain loopback-only, unprivileged boundaries', () => {
  assert.match(service, /DynamicUser=yes/);
  assert.match(service, /NoNewPrivileges=yes/);
  assert.match(service, /ProtectSystem=strict/);
  assert.match(service, /MemoryMax=512M/);
  assert.match(service, /StartLimitBurst=5/);
  assert.match(service, /CapabilityBoundingSet=/);
  assert.match(nginx, /listen 127\.0\.0\.1:8088/);
  assert.match(nginx, /proxy_pass http:\/\/127\.0\.0\.1:8765/);
  assert.match(nginx, /client_max_body_size 1k/);
  assert.match(nginx, /client_header_timeout 5s/);
  assert.match(nginx, /@NOVYRA_MAINTENANCE_FILE@/);
  assert.match(installer, /env -i/);
  assert.match(installer, /PIP_INDEX_URL=https:\/\/pypi\.org\/simple/);
});

test('installer logging and test-mode operations are isolated', () => {
  assert.match(installer, /\/var\/log\/novyra/);
  assert.match(installer, /tee -a -- "\$INSTALL_LOG"/);
  assert.match(installer, /Test-mode installer lock escaped NOVYRA_TEST_ROOT/);
  assert.match(installer, /requires an isolated \$mock_name mock inside NOVYRA_TEST_ROOT/);
  assert.match(installer, /systemd-analyze verify "\$SYSTEMD_VERIFY_TEMP"/);
  assert.match(smoke, /test helper refuses production lock paths/);
  assert.match(smoke, /first-install failure deactivates the staged release/);
});

test('installer smoke harness exercises activation and recovery failure paths', () => {
  assert.match(smoke, /MOCK_NPM_FAIL_BUILD/);
  assert.match(smoke, /MOCK_SYSTEMD_ANALYZE_FAIL/);
  assert.match(smoke, /MOCK_NGINX_FAIL_TEST/);
  assert.match(smoke, /MOCK_SYSTEMCTL_FAIL_RELOAD/);
  assert.match(smoke, /MOCK_MV_FAIL_CURRENT_SWITCH/);
  assert.match(smoke, /MOCK_SYSTEMCTL_FAIL_BACKEND_RESTART_ALWAYS/);
  assert.match(smoke, /MOCK_SYSTEMCTL_INTERRUPT_ON_RESTART/);
  assert.match(smoke, /invalid release manifest/);
  assert.match(smoke, /invalid release permissions/);
  assert.match(smoke, /invalid virtual-environment symlink/);
  assert.match(smoke, /dirty working tree protection/);
  assert.match(smoke, /divergence refusal/);
  assert.match(smoke, /MOCK_SYSTEMCTL_FAIL_BACKEND_RESTART/);
  assert.match(smoke, /MOCK_CURL_FAIL_HEALTH/);
  assert.match(smoke, /backend readiness timeout collects sanitized diagnostics and restores the prior release/);
});

test('backend readiness is bounded, schema-checked, and diagnosed without exposing response bodies', () => {
  assert.match(activation, /local timeout=30/);
  assert.match(activation, /health_payload_valid/);
  assert.match(activation, /response_code" == 200/);
  assert.match(activation, /systemctl show/);
  assert.match(activation, /systemctl status/);
  assert.match(activation, /recent service journal/);
  assert.match(activation, /ss -ltn 'sport = :8765'/);
  assert.match(activation, /response body withheld/);
  assert.match(activation, /for required_mock in systemctl systemd-analyze nginx curl journalctl ss/);
  assert.match(smoke, /install with transient backend readiness delay/);
  assert.match(smoke, /MOCK_CURL_INVALID_HEALTH/);
  assert.match(smoke, /recent service journal/);
  assert.match(smoke, /backend listening socket/);
  assert.match(smoke, /mock-secret-marker/);
  assert.match(smoke, /backend readiness diagnostics did not redact sensitive journal values/);
});

test('failed first install removes temporary service and Nginx state safely', () => {
  assert.match(installer, /Removed and reloaded the temporary Nginx site/);
  assert.match(smoke, /failed first install left a stale backend enablement or unit file/);
  assert.match(smoke, /failed first install did not remove and reload its temporary Nginx site/);
  assert.match(smoke, /is-enabled\) \[\[ -f "\$MOCK_BASE_DIR\/systemd-enabled" \]\]/);
});

test('npm build commands use distinct private configs and have an isolated Debian regression test', () => {
  assert.match(installer, /source "\$SCRIPT_DIR\/deploy\/build-user\.sh"/);
  assert.match(installer, /prepare_npm_config \|\| die/);
  assert.match(installer, /if ! cleanup_npm_config/);
  assert.match(buildUser, /NPM_CONFIG_USERCONFIG=\$NPM_USER_CONFIG_FILE/);
  assert.match(buildUser, /NPM_CONFIG_GLOBALCONFIG=\$NPM_GLOBAL_CONFIG_FILE/);
  assert.doesNotMatch(buildUser, /NPM_CONFIG_(USER|GLOBAL)CONFIG=\/dev\/null/);
  assert.match(buildUser, /mktemp -d "\$temp_template"/);
  assert.match(buildUser, /cleanup_npm_config\(\)/);
  assert.match(buildUserTest, /npm --prefix "\$FIXTURE" ci --ignore-scripts --no-audit --no-fund --offline/);
  assert.ok(buildUserTest.includes('[[ "${ID:-}" == debian && "${VERSION_ID:-}" == 13 ]]'));
  assert.match(buildUserTest, /existing build-account \.npmrc remains unchanged/);
  assert.match(buildUserTest, /Concurrent build invocations receive distinct temporary config directories/);
});

test('release operations retain releases and use bounded temporary files', () => {
  assert.doesNotMatch(activation, /rm\s+-rf\s+.*releases/i);
  assert.doesNotMatch(installer, /git\s+(reset|clean)\b/);
  assert.match(activation, /mktemp "\$BASE_DIR\/\.maintenance\.tmp\.XXXXXX"/);
  assert.match(installer, /STAGING_DIR=\$\(mktemp -d "\$RELEASES_DIR\/\.staging-/);
});
