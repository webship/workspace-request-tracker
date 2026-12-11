import test, { after } from 'node:test';
import assert from 'node:assert';
import fs from 'fs';
import os from 'os';
import path from 'path';
import { spawnSync } from 'child_process';

import { assistantContext, PLATFORM, COMMANDS, AGENTS, SKILLS, AI_COMMANDS, PROMPTS } from '../src/index';

// Compiled, these tests run from dist/tests, so the package root is one folder further up.
const PKG = fs.existsSync(path.join(__dirname, '..', 'package.json')) ? path.join(__dirname, '..') : path.join(__dirname, '..', '..');
const read = (f: string) => fs.readFileSync(path.join(PKG, f), 'utf8');
const pkg = JSON.parse(read('package.json'));
const manifest = pkg.workspacePlugin;
const FUN = read('scripts/functions/fun-request-tracker.sh');
const FUN_PATH = path.join(PKG, 'scripts', 'functions', 'fun-request-tracker.sh');
const made: string[] = [];
after(() => { for (const d of made) fs.rmSync(d, { recursive: true, force: true }); });

/** A bash run with the plugin's functions sourced, in a folder of its own, its stand-ins defined after them. */
function bash(script: string, env: Record<string, string> = {}) {
  const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'rt-fun-'));
  made.push(dir);
  const r = spawnSync('bash', ['-c', `set -u ; cd "${dir}" ; source "${FUN_PATH}" ; ${script}`], { encoding: 'utf8', env: { PATH: process.env.PATH || '/usr/bin:/bin', HOME: dir, ...env } });
  return { dir, status: r.status, out: `${r.stdout}${r.stderr}` };
}

test('the manifest names the platform, and every file it names ships', () => {
  assert.strictEqual(manifest.name, PLATFORM);
  assert.strictEqual(pkg.name, '@webship.co/workspace-request-tracker');
  const named = [...manifest.commands.files, ...manifest.scripts.functions, ...manifest.scripts.args, ...manifest.scripts.machine,
    ...manifest.ai.agents, ...manifest.ai.skills, ...manifest.ai.commands, ...manifest.ai.prompts, ...manifest.features, manifest.settingsTemplate, manifest.labels];
  for (const f of named) assert.ok(fs.existsSync(path.join(PKG, f)), `${f} is in the package`);
  for (const f of named) assert.ok(pkg.files.includes(f.split('/')[0]), `${f} is published with the package`);
  assert.deepStrictEqual(manifest.commands.files.map((f: string) => path.basename(f)), COMMANDS);
  assert.deepStrictEqual(manifest.ai.agents.map((f: string) => path.basename(f, '.md')), AGENTS);
  assert.deepStrictEqual(manifest.ai.skills.map((f: string) => path.basename(f)), SKILLS);
  assert.deepStrictEqual(manifest.ai.commands.map((f: string) => path.basename(f, '.md')), AI_COMMANDS);
  assert.deepStrictEqual(manifest.ai.prompts.map((f: string) => path.basename(f, '.md')), PROMPTS);
  assert.deepStrictEqual(manifest.commands.types, ['sites']);
  assert.deepStrictEqual(manifest.typeActions, { 'request-tracker': ['sites', 'code'] });
  for (const f of ['scripts/request-tracker.Dockerfile', 'scripts/request-tracker-site.pl', 'scripts/request-tracker-serve.sh', 'scripts/docker-compose.request-tracker.yaml']) {
    assert.ok(manifest.scripts.machine.includes(f), `${f} is placed with the plugin`);
  }
  assert.strictEqual(manifest.featuresSite, 'cmd-request-tracker-project.sh ci-request-tracker --install --add-users --sample-content --runtime docker');
  assert.deepStrictEqual(pkg.dependencies, { '@webship.co/workspace-tracker': '^1.0.3' });
});

test('every command finds the workspace by itself, names its folder, and sources its args from where the installer puts them', () => {
  for (const f of manifest.commands.files) {
    const src = read(f);
    assert.match(src, /^#!\/usr\/bin\/env bash/);
    assert.match(src, /WORKSPACE_SCRIPTS="\$\{WORKSPACE_SCRIPTS:-\$\(cd "\$\(dirname "\$\{BASH_SOURCE\[0\]\}"\)\/\.\.\/core\/scripts" && pwd\)\}"/);
    assert.match(src, /workspace\.__WORKSPACE__\.settings\.yml/);
    assert.match(src, /source \$\{WORKSPACE_SCRIPTS\}\/plugins\/request-tracker\/args\/arg-[a-z-]+\.sh \|\| exit 1 ;/);
    const last = src.trim().split('\n').pop() as string;
    assert.match(FUN, new RegExp(`^function ${last.replace(/ ;$/, '')}\\(\\)`, 'm'), `${f} ends by calling a function the plugin defines`);
  }
  assert.match(read('commands/cmd-request-tracker-project.sh'), /^# workspace-name: Request Tracker \(ticket tracking\)$/m);
  assert.doesNotMatch(read('commands/cmd-tools-request-tracker-cli.sh'), /^# workspace-name:/m);
});

test('every shell script parses; the site script answers its verbs through RT\'s own objects', () => {
  for (const f of [...manifest.commands.files, ...manifest.scripts.functions, ...manifest.scripts.args, 'scripts/request-tracker-serve.sh']) {
    const r = spawnSync('bash', ['-n', path.join(PKG, f)], { encoding: 'utf8' });
    assert.strictEqual(r.status, 0, `${f}: ${r.stderr}`);
  }
  const pl = read('scripts/request-tracker-site.pl');
  for (const verb of ['admin', 'queue', 'accounts', 'token', 'sample', 'cancel', 'counts', 'list', 'tidy']) assert.match(pl, new RegExp(`${verb} => \\\\&`), `the site script answers ${verb}`);
  assert.match(pl, /if \(!\$user->IsPassword\(\$in->\{password\}\)\)/, 'a password is set only when it differs');
  assert.match(pl, /RT::AuthToken->new/, 'the auth token made with RT\'s own code');
  assert.match(pl, /RT::Shredder->new/, 'test tickets removed with RT\'s own shredder');
  assert.doesNotMatch(pl, /ARGV\[[1-9]\]/, 'nothing but the verb on the command line');
});

test('the core\'s tools find the functions under the plugin\'s own name, with its dash', () => {
  const r = bash('for f in set_request-tracker_users add_request-tracker_users cancel_request-tracker_users testing_configure_request-tracker request-tracker_is_project request_tracker_build request_tracker_cli_tool ; do declare -F "$f" > /dev/null && echo "has $f" ; done ; set_request-tracker_users ; echo "users: ${users[*]}"');
  assert.strictEqual(r.status, 0, r.out);
  for (const f of ['set_request-tracker_users', 'add_request-tracker_users', 'cancel_request-tracker_users', 'testing_configure_request-tracker', 'request-tracker_is_project']) assert.match(r.out, new RegExp(`^has ${f}$`, 'm'));
  assert.match(r.out, /^users: owner developer requester viewer$/m);
  assert.doesNotMatch(FUN, /^function rt_/m, 'no function of the plugin takes the runtime layer\'s rt_ names');
});

test('the runtimes: DDEV, Docker Compose, Podman and Kubernetes; another is refused before anything is changed', () => {
  assert.match(read('scripts/args/arg-request-tracker.sh'), /choices=\['ddev', 'docker', 'podman', 'kubernetes'\]/);
  const build = FUN.slice(FUN.indexOf('function request_tracker_build()'));
  const guard = build.indexOf('case "${runtime}" in');
  assert.ok(guard > 0 && guard < build.indexOf('drop_database') && guard < build.indexOf('ddev config'));
  const write = FUN.slice(FUN.indexOf('function request_tracker_write_config()'), FUN.indexOf('function request_tracker_exec()'));
  assert.match(write, /rt_claim request-tracker/);
  assert.match(write, /rt_stack image "\$\{REQUEST_TRACKER_IMAGE\}"/);
  assert.match(write, /rt_serve "\$\{REQUEST_TRACKER_PORT\}" "bash \$\{REQUEST_TRACKER_FILES\}\/request-tracker-serve\.sh"/);
  assert.match(write, /umask 077/);
  assert.match(FUN, /readonly REQUEST_TRACKER_COMMIT='dd5c5ab2b7037173325fb96e9d15aeb897821e2c';/);
  assert.ok(build.indexOf('request_tracker_image "${runtime}"') < build.indexOf('ddev_up start'));
  assert.ok(build.indexOf('request_tracker_setup') > build.indexOf('ddev_up start') && build.indexOf('request_tracker_setup') < build.indexOf('request_tracker_wait'));
});

test('the image: the plugin\'s own Dockerfile on a dated Debian, RT\'s own fixdeps for MariaDB and its standalone server, readable by any user', () => {
  const df = read('scripts/request-tracker.Dockerfile');
  assert.match(df, /^FROM debian:trixie-\d{8}$/m, 'Debian at a dated tag');
  assert.doesNotMatch(df, /bpssysadmin|netsandbox|request-tracker:/, 'no image of another');
  assert.match(df, /apt-cache depends --recurse .* request-tracker5/, 'the modules Debian ships for its own RT');
  assert.match(df, /--with-db-type=MariaDB --with-web-handler=standalone/);
  assert.match(df, /RT_FIX_DEPS_CMD='cpanm --notest --quiet' make fixdeps/);
  assert.match(df, /make testdeps/, 'every module there before the install');
  assert.match(df, /chmod -R a\+rX \/opt\/rt6/);
  assert.match(df, /\bmsmtp\b/, 'mail handed to the stack\'s catcher');
  assert.match(FUN, /printf 'rt-%s' "\$\{REQUEST_TRACKER_RELEASE\}" > \.tag ;/, 'RT\'s own .tag file names the release for its configure');
});

test('the image is built only when its tag is missing, says so up front, and Podman copies Docker\'s first', () => {
  const stub = (engine: string, has: string) => `function ${engine}() { case "$1" in image) [ "${has}" = yes ] ; return ;; build) echo "${engine} $*" >&2 ; return 0 ;; save) echo saved ; return 0 ;; load) cat > /dev/null ; return 0 ;; esac ; } ;`;
  const plugin = 'mkdir -p scripts/plugins/request-tracker code ; : > scripts/plugins/request-tracker/request-tracker.Dockerfile ; : > code/configure.ac ;';
  let r = bash(`${stub('docker', 'yes')} request_tracker_image ddev code`);
  assert.match(r.out, /is in docker already: no build/);
  r = bash(`${plugin} ${stub('docker', 'no')} WORKSPACE_SCRIPTS="$PWD/scripts" request_tracker_image docker code`);
  assert.strictEqual(r.status, 0, r.out);
  assert.ok(r.out.indexOf('about 10 minutes') >= 0 && r.out.indexOf('about 10 minutes') < r.out.indexOf('docker build'), 'the time is said before the build');
  assert.match(r.out, /docker build -q -t webship-request-tracker:6\.0\.4-dd5c5ab2b703 -f \S+request-tracker\.Dockerfile code/);
  r = bash(`${stub('docker', 'yes')} ${stub('podman', 'no')} request_tracker_image podman code`);
  assert.match(r.out, /docker save \| podman load/);
  assert.doesNotMatch(r.out, /podman build/);
});

test('the setup: root\'s password in a 0600 file removed after, never on the screen, in the log or on a command line', () => {
  const secret = "S3cr'et\\pw-of-the-site";
  const setup = `mkdir -p site/workspace-request-tracker ; printf 'REQUEST_TRACKER_ROOT_PASSWORD=%s\\n' "$SECRET" > site/workspace-request-tracker/env ;`;
  const exec = `function request_tracker_exec() { echo "exec line: $1" ; stat -c 'password file mode %a' workspace-request-tracker/root-password ; echo 'Creating database schema.' ; [ "\${FAIL:-}" = 1 ] && { echo "a line that holds $SECRET" ; return 1 ; } ; echo 'Done inserting data.' ; return 0 ; } ;`;
  let r = bash(`${setup} ${exec} request_tracker_setup "$PWD/site" ; echo "status $?" ; ls site/workspace-request-tracker`, { SECRET: secret });
  assert.match(r.out, /^status 0$/m, r.out);
  assert.doesNotMatch(r.out, /exec line|Creating database/, 'nothing of the setup on the screen when it works');
  assert.ok(!r.out.includes(secret));
  assert.doesNotMatch(r.out, /^root-password$/m, 'the password file is removed');
  assert.match(r.out, /^setup\.done$/m, 'the mark the server waits for');
  const log = fs.readFileSync(path.join(r.dir, 'site', 'workspace-request-tracker', 'setup.log'), 'utf8');
  assert.match(log, /password file mode 600/);
  assert.match(log, /exec line: perl sbin\/rt-setup-database --action init --skip-create --root-password-file \/var\/www\/html\/workspace-request-tracker\/root-password$/m);
  assert.ok(!log.includes(secret));
  r = bash(`${setup} ${exec} request_tracker_setup "$PWD/site" ; echo "status $?" ; ls site/workspace-request-tracker`, { SECRET: secret, FAIL: '1' });
  assert.match(r.out, /^status 1$/m);
  assert.match(r.out, /did not end well/);
  assert.ok(!r.out.includes(secret), 'never a line with the password');
  assert.doesNotMatch(r.out, /^root-password$/m);
  assert.doesNotMatch(r.out, /^setup\.done$/m, 'no mark after a failure');
});

test('the site\'s settings: the address its checks use, the project\'s database, var/ in the project, mail to the catcher', () => {
  let r = bash('PROJECT_NAME=mysite ; request_tracker_write_site_config "$PWD/p" https://mysite.ddev.site ddev ; cat p/workspace-request-tracker/RT_SiteConfig.pm ; stat -c %a p/workspace-request-tracker/RT_SiteConfig.pm');
  assert.strictEqual(r.status, 0, r.out);
  assert.match(r.out, /Set\(\$WebDomain, 'mysite\.ddev\.site'\);/);
  assert.match(r.out, /Set\(\$WebPort, 443\);/);
  assert.match(r.out, /Set\(\$WebBaseURL, 'https:\/\/mysite\.ddev\.site'\);/);
  assert.match(r.out, /Set\(\$CanonicalizeRedirectURLs, 1\);/);
  assert.match(r.out, /Set\(\$WebSecureCookies, 1\);/);
  assert.match(r.out, /Set\(\$CorrespondAddress, 'rt@example\.com'\);/, 'no backslash in RT\'s own address');
  assert.match(r.out, /Set\(\$SendmailArguments, '--host=web --port=1025/);
  assert.match(r.out, /Set\(\$MasonDataDir, '\/var\/www\/html\/workspace-request-tracker\/var\/mason_data'\);/);
  assert.match(r.out, /^600$/m);
  r = bash('PROJECT_NAME=mysite ; request_tracker_write_site_config "$PWD/p" http://127.0.0.1:50725 docker ; cat p/workspace-request-tracker/RT_SiteConfig.pm');
  assert.match(r.out, /Set\(\$WebPort, 50725\);/);
  assert.match(r.out, /Set\(\$WebBaseURL, 'http:\/\/127\.0\.0\.1:50725'\);/);
  assert.match(r.out, /--host=mail --port=1025/);
  r = bash('PROJECT_NAME=mysite ; request_tracker_write_site_config "$PWD/p" http://172.24.0.2:30080 kubernetes ; cat p/workspace-request-tracker/RT_SiteConfig.pm');
  assert.match(r.out, /Set\(\$WebSecureCookies, 0\);/, 'a plain http address of a cluster node keeps its session cookie');
});

test('RT\'s server: Starlet with three workers of 500 requests each as the project\'s user, after the setup; its DDEV service capped at 1 GB', () => {
  const serve = read('scripts/request-tracker-serve.sh');
  assert.match(serve, /setup\.done.*RT_SITE_CONFIG.*\/dev\/tcp\/db\/3306/s);
  assert.match(serve, /exec perl sbin\/rt-server --port 8080 --max-workers 3 --max-reqs-per-child 500$/m);
  const compose = read('scripts/docker-compose.request-tracker.yaml');
  assert.match(compose, /image: "\$\{REQUEST_TRACKER_IMAGE\}"/);
  assert.match(compose, /\n    user: "\$\{DDEV_UID\}:\$\{DDEV_GID\}"\n/);
  assert.match(compose, /\n    mem_limit: 1g\n/);
  assert.match(compose, /HTTP_EXPOSE: "80:8080"/);
  assert.match(compose, /HTTPS_EXPOSE=8457:80,8026:8025/);
  assert.doesNotMatch(compose, /PASSWORD|token/i);
});

test('the connection writes the token in the settings only, and a stalled fetch is given up', () => {
  const connect = FUN.slice(FUN.indexOf('function request_tracker_connect()'), FUN.indexOf('function request_tracker_upgrade()'));
  assert.match(connect, /RT_NEW_TOKEN="\$\{token\}" python3/);
  assert.match(connect, /0o600/);
  assert.doesNotMatch(connect, /echo[^\n]*\$\{token\}/);
  assert.match(FUN, /timeout 300 git -c http\.lowSpeedLimit=1000 -c http\.lowSpeedTime=60 fetch -q --depth 1 origin "\$\{REQUEST_TRACKER_COMMIT\}" && break ;/);
  const upgrade = FUN.slice(FUN.indexOf('function request_tracker_upgrade()'), FUN.indexOf('function request_tracker_cli_tool()'));
  assert.match(upgrade, /rt-setup-database --action upgrade --upgrade-from \$\{was\} --upgrade-to \$\{REQUEST_TRACKER_RELEASE\}/);
});

test('the settings template and its labels are YAML, and every key has a label', () => {
  const yaml = (f: string) => spawnSync('python3', ['-c', 'import json, sys, yaml; print(json.dumps(yaml.safe_load(open(sys.argv[1]))))', path.join(PKG, f)], { encoding: 'utf8' });
  const settings = yaml(manifest.settingsTemplate);
  const labels = yaml(manifest.labels);
  assert.strictEqual(settings.status, 0, settings.stderr);
  assert.strictEqual(labels.status, 0, labels.stderr);
  const labelled = JSON.parse(labels.stdout);
  for (const k of Object.keys(JSON.parse(settings.stdout))) assert.ok(labelled[k] && labelled[k].label, `${k} has a label`);
});

test('the assistant is told how to build, test and connect a site', () => {
  const told = assistantContext();
  for (const c of COMMANDS) assert.ok(told.includes(c));
  for (const a of AGENTS) assert.ok(told.includes(a));
  assert.match(told, /about 10 minutes the first time/);
  assert.match(told, /--connect <login>/);
});

test('the docs say container-based, name only what ships, and carry no personal value', () => {
  const docs = ['README.md', ...manifest.ai.agents, 'scripts/functions/fun-request-tracker.sh', 'config/plugin.request-tracker.settings.yml'];
  for (const f of docs) {
    const src = read(f);
    assert.doesNotMatch(src, /DDEV-only/i);
    assert.doesNotMatch(src, /\/home\/(?!YOUR_USER)[a-z]/);
    for (const m of src.match(/[A-Za-z0-9._%+-]+@[A-Za-z0-9-]+\.[a-z]{2,}/g) || []) assert.match(m, /@example\.(com|org)$/, `${f}: ${m}`);
    assert.doesNotMatch(src, /[Bb]ugzilla/, `${f} names no other tracker`);
  }
  for (const c of COMMANDS) assert.ok(read('README.md').includes(c));
  const keys = [...read('config/plugin.request-tracker.settings.yml').matchAll(/^([a-z_]+):/gm)].map((m) => m[1]);
  for (const k of keys) assert.ok(read('README.md').includes(`\`${k}\``), `the README describes the setting ${k}`);
});
