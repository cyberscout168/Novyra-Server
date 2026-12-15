import assert from 'node:assert/strict';
import { readFile } from 'node:fs/promises';
import { test } from 'node:test';

const activation = await readFile(new URL('../deploy/release-activate.sh', import.meta.url), 'utf8');
const service = await readFile(new URL('../deploy/systemd/novyra-backend.service.in', import.meta.url), 'utf8');
const nginx = await readFile(new URL('../deploy/nginx/novyra-server.conf', import.meta.url), 'utf8');
const installer = await readFile(new URL('../install.sh', import.meta.url), 'utf8');
const smoke = await readFile(new URL('./installer-smoke.sh', import.meta.url), 'utf8');

test('release helper validates manifest and file permissions before switching', () => {
  assert.match(activation, /sha256sum --check --status \.release-manifest\.sha256/);
  assert.match(activation, /-perm \/022/);
  assert.match(activation, /-type l -print -quit/);
  assert.match(activation, /unexpected_owner/);
  assert.match(activation, /unreadable/);
  assert.match(installer, /release integrity manifest/);
  assert.match(installer, /-type l -print -quit/);
  assert.match(installer, /BASE_DIR must not be group- or world-writable/);
  assert.match(installer, /Validated unified frontend\/backend release/);
});

test('activation enters maintenance and restores both pointers after failure', () => {
  assert.match(activation, /write_maintenance/);
  assert.match(activation, /set_link "\$CURRENT_LINK" "\$NEW_TARGET"/);
  assert.match(activation, /recover_previous/);
  assert.match(activation, /restore.*health checks passed/i);
  assert.match(activation, /health_frontend_and_proxy/);
  assert.match(activation, /curl.*127\.0\.0\.1:8765/);
  assert.match(activation, /curl.*127\.0\.0\.1:8088/);
  assert.match(installer, /activate_release "\$previous"/);
});

test('recovery restores pointers even when it cannot refresh maintenance mode', () => {
  const recovery = activation.match(/recover_previous\(\) \{([\s\S]*?)\n\}/)?.[1];
  assert.ok(recovery);
  const pointerRestore = recovery.indexOf('set_link "$CURRENT_LINK"');
  assert.ok(pointerRestore > 0);
  assert.doesNotMatch(recovery.slice(0, pointerRestore), /return 1/);
  assert.match(recovery, /maintenance guard was unavailable/);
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

test('installer smoke harness includes build, Nginx, service, and dirty-tree failure paths', () => {
  assert.match(smoke, /MOCK_NPM_FAIL_BUILD/);
  assert.match(smoke, /MOCK_NGINX_FAIL_TEST/);
  assert.match(smoke, /MOCK_SYSTEMCTL_FAIL_RELOAD/);
  assert.match(smoke, /dirty working tree protection/);
  assert.match(smoke, /divergence refusal/);
  assert.match(smoke, /MOCK_SYSTEMCTL_FAIL_BACKEND_RESTART/);
  assert.match(smoke, /MOCK_CURL_FAIL_HEALTH/);
  assert.match(smoke, /health-check failure restores the prior release/);
});

test('release operations retain releases and use bounded temporary files', () => {
  assert.doesNotMatch(activation, /rm\s+-rf\s+.*releases/i);
  assert.doesNotMatch(installer, /git\s+(reset|clean)\b/);
  assert.match(activation, /mktemp "\$BASE_DIR\/\.maintenance\.tmp\.XXXXXX"/);
  assert.match(installer, /STAGING_DIR=\$\(mktemp -d "\$RELEASES_DIR\/\.staging-/);
});
