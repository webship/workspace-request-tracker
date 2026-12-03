import test, { after } from 'node:test';
import assert from 'node:assert';
import fs from 'fs';
import os from 'os';
import path from 'path';

import { register } from '../src/index';
import { itemOf, requestTrackerTracker, sqlString, stateClassOf, TOKEN_RE, transitionsOf } from '../src/lib/tracker';

// Recorded over REST2 from a Request Tracker 6.0.4 site at the plugin's commit with the plugin's sample (its site
// script), as the account developer (a developer of Webship site), with one test ticket made in the browser.
const PKG = fs.existsSync(path.join(__dirname, '..', 'package.json')) ? path.join(__dirname, '..') : path.join(__dirname, '..', '..');
const FIX = path.join(PKG, 'tests', 'fixtures', 'tracker');
const fixture = (f: string) => JSON.parse(fs.readFileSync(path.join(FIX, f), 'utf8'));
const made: string[] = [];
after(() => { for (const d of made) fs.rmSync(d, { recursive: true, force: true }); });

// A made-up token of the right shape (never a real one).
const TOKEN = '1-43-' + '0123456789abcdef'.repeat(2);
const SETTINGS = { url: 'https://rt.test', login: 'developer', token: TOKEN, default_scope: 'Webship site' };
const SCOPE = { id: 'Webship site', name: 'Webship site', web: 'https://rt.test/Search/Results.html' };

/** What a curl call asked: method, path, the header file and the body (read while they exist), the token on the line? */
function readCurl(args: string[]) {
  const headerFile = args.find((a) => a.startsWith('@') && a.endsWith('/headers'));
  const bodyFile = args.find((a) => a.startsWith('@') && a.endsWith('/body.json'));
  const url = args[args.length - 1];
  return {
    method: args[args.indexOf('-X') + 1], url, path: decodeURIComponent(url.replace('https://rt.test/REST/2.0', '')),
    headers: headerFile ? fs.readFileSync(headerFile.slice(1), 'utf8') : '', headerMode: headerFile ? fs.statSync(headerFile.slice(1)).mode & 0o777 : 0,
    body: bodyFile ? JSON.parse(fs.readFileSync(bodyFile.slice(1), 'utf8')) : undefined, tokenOnLine: args.some((a) => a.includes(TOKEN)),
  };
}

function fakeApi(settings: Record<string, unknown> = SETTINGS, answers: (c: ReturnType<typeof readCurl>) => any = () => undefined) {
  const root = fs.mkdtempSync(path.join(os.tmpdir(), 'rt-tracker-'));
  made.push(root);
  const calls: any = { rowMenus: {}, ran: [] as any[], context: [] as any[] };
  const ok = (body: unknown, status = 200) => ({ ok: true, code: 0, stdout: `${JSON.stringify(body)}\n${status}`, stderr: '' });
  const api: any = {
    name: 'request-tracker', config: {}, settings: { file: 'plugin.request-tracker.settings.yml', read: () => settings, set() {}, setList() {} },
    lib: {
      esc: (s: unknown) => String(s), ROOT: root, workspaceDir: (ws: string) => path.join(root, ws), listProjects: () => [], isValidWorkspace: () => true,
      screenAction: () => {}, iconHtml: () => '', NAME_RE: /^[a-zA-Z0-9_-]+$/, screensCached: () => [], listScreens: async () => [],
      cliError: (t: string) => String(t).trim(),
      run: async (cmd: string, args: string[]) => {
        if (cmd !== 'curl') return { ok: true, code: 0, stdout: '', stderr: '' };
        const c = readCurl(args);
        calls.ran.push(c);
        const a = answers(c);
        if (a !== undefined) return a;
        const p = c.path;
        if (p.startsWith('/tickets?')) return ok(/Owner != 'Nobody'/.test(p) ? { items: [{ Owner: { Name: 'developer' } }, { Owner: { Name: 'owner' } }] } : fixture('search-active.json'));
        if (/^\/ticket\/1\/history/.test(p)) return ok(fixture('history-1.json'));
        if (/^\/transaction\/\d+\/attachments/.test(p)) {
          const id = p.match(/^\/transaction\/(\d+)/)![1];
          const h = fixture('history-1.json').items.find((x: any) => String(x.id) === id) || {};
          return ok({ items: [{ ContentType: 'text/plain', Content: ({ Create: 'After a wrong password the user name field is empty again.', Correspond: 'Reproduced: the redirect clears the field.', Comment: 'The form posts to a page that forgets the field.' } as any)[h.Type] || '' }] });
        }
        if (/^\/ticket\/1(\?|$)/.test(p) && c.method === 'GET') return ok(fixture('ticket-1.json'));
        if (/^\/ticket\/\d+\/correspond$/.test(p)) return ok(['Correspondence added'], 201);
        if (/^\/ticket\/\d+$/.test(p) && c.method === 'PUT') return ok([`Status changed`]);
        if (p === '/ticket' && c.method === 'POST') return ok({ id: '9', type: 'ticket' }, 201);
        if (p.startsWith('/user/')) return ok(fixture('user-developer.json'));
        if (p.startsWith('/queues/all')) return ok(fixture('queues.json'));
        return ok({ message: `no fixture for ${c.method} ${p}` }, 404);
      },
    },
    addRowMenu: (slot: string, spec: any, fn: any) => { calls.rowMenus[slot] = { spec, fn }; },
    addProjectChip() {}, addAction() {}, addFolderSetup() {}, addCss() {}, addFragment() {}, addProjectBadge() {},
    addAssistantContext: (fn: any) => calls.context.push(fn), addSettingsOptions() {},
  };
  return { api, calls };
}

test('a status reads as a state: resolved and rejected are done, new is open, open and stalled work going on', () => {
  assert.deepStrictEqual(['new', 'open', 'stalled', 'resolved', 'rejected'].map(stateClassOf), ['open', 'doing', 'doing', 'done', 'done']);
  assert.strictEqual(stateClassOf(undefined), undefined);
});

test('a ticket of the API is an item: its status, its owner, its queue as its type, its custom fields\' values as labels', () => {
  const item = itemOf({ id: 1, Subject: 'S', Status: 'open', Owner: { Name: 'developer', RealName: 'Developer Test' }, Queue: { Name: 'Webship site' }, CustomFields: [{ values: ['Interface'] }] }, 'https://rt.test');
  assert.strictEqual(item.url, 'https://rt.test/Ticket/Display.html?id=1');
  assert.deepStrictEqual(item.assignees, ['Developer Test']);
  assert.strictEqual(item.type, 'Webship site');
  assert.deepStrictEqual(item.labels, ['Interface']);
  assert.deepStrictEqual(itemOf({ id: 2, Owner: { Name: 'Nobody' } }, 'https://rt.test').assignees, []);
});

test('the transitions are the default lifecycle\'s other statuses, new only from new', () => {
  assert.deepStrictEqual(transitionsOf('open').map((t) => t.id), ['stalled', 'resolved', 'rejected']);
  assert.deepStrictEqual(transitionsOf('new').map((t) => t.id), ['open', 'stalled', 'resolved', 'rejected']);
});

test('an auth token has its own shape; a TicketSQL string is quoted', () => {
  assert.ok(TOKEN_RE.test(`x ${TOKEN} y`));
  assert.ok(!TOKEN_RE.test('1-43-0123'));
  assert.strictEqual(sqlString("it's"), "'it\\'s'");
});

test('every call carries the token in a 0600 header file, never on the command line or in the URL', async () => {
  const { api, calls } = fakeApi();
  await requestTrackerTracker(api).list(SCOPE, { view: 'open', limit: 20 } as any);
  const c = calls.ran[0];
  assert.match(c.headers, /^Authorization: token 1-43-/m);
  assert.strictEqual(c.headerMode, 0o600);
  assert.strictEqual(c.tokenOnLine, false);
  assert.ok(!c.url.includes('token'));
});

test('the views are TicketSQL: the active tickets of the queue, mine, owned by someone, a search in the subject', async () => {
  const { api, calls } = fakeApi();
  const t = requestTrackerTracker(api);
  const items = await t.list(SCOPE, { view: 'open', limit: 20 } as any);
  assert.match(calls.ran[0].path, /query=Queue = 'Webship site' AND Status = '__Active__'&/);
  assert.ok(items.length >= 3 && items.every((i) => i.stateClass !== 'done'));
  await t.list(SCOPE, { view: 'mine', limit: 5 } as any);
  assert.match(calls.ran[1].path, /AND Owner = 'developer'/);
  await t.list(SCOPE, { view: 'assigned', who: 'owner', limit: 5 } as any);
  assert.match(calls.ran[2].path, /AND Owner = 'owner'/);
  await t.list(SCOPE, { view: 'query', text: "user's name", limit: 5 } as any);
  assert.match(calls.ran[3].path, /AND Subject LIKE 'user\\'s name'/);
});

test('one ticket: its first message, its replies and comments, each author\'s standing from who works the queue', async () => {
  const { api } = fakeApi();
  const full = await requestTrackerTracker(api).get(SCOPE, '1');
  assert.match(full.body, /user name field is empty/);
  assert.strictEqual(full.author.association, 'outside', 'the requester works no ticket of the queue');
  assert.deepStrictEqual(full.comments.map((c) => c.author.association), ['member', 'member']);
  assert.ok(full.comments.some((c) => /redirect clears the field/.test(c.body)));
  assert.strictEqual(full.lastEditor && full.lastEditor.association, 'member');
});

test('writes: a reply, a status of the lifecycle, an owner and a new ticket; a refusal in a 200 answer is a refusal', async () => {
  const { api, calls } = fakeApi();
  const t = requestTrackerTracker(api);
  assert.ok((await t.comment!(SCOPE, '1', 'Looked at it.')).ok);
  assert.strictEqual(calls.ran.at(-1).path, '/ticket/1/correspond');
  assert.deepStrictEqual(calls.ran.at(-1).body, { Content: 'Looked at it.', ContentType: 'text/plain' });
  assert.ok((await t.transition!(SCOPE, '1', 'resolved')).ok);
  assert.deepStrictEqual(calls.ran.at(-1).body, { Status: 'resolved' });
  assert.ok(!(await t.transition!(SCOPE, '1', 'closed; drop')).ok);
  assert.ok((await t.assign!(SCOPE, '1', 'me')).ok);
  assert.deepStrictEqual(calls.ran.at(-1).body, { Owner: 'developer' });
  const made2 = await t.create!(SCOPE, { title: 'A new one', body: 'What happens.' });
  assert.strictEqual((made2 as any).url, 'https://rt.test/Ticket/Display.html?id=9');
  const { api: api2 } = fakeApi(SETTINGS, (c) => (c.path.endsWith('/correspond') ? { ok: true, code: 0, stdout: `${JSON.stringify(['Permission Denied'])}\n200`, stderr: '' } : undefined));
  const r = await requestTrackerTracker(api2).comment!(SCOPE, '1', 'x');
  assert.ok(!r.ok);
  assert.match(r.error, /Permission Denied/);
});

test('a refused token says to connect again; ready says what is missing; the queues the account sees', async () => {
  const { api } = fakeApi(SETTINGS, () => ({ ok: true, code: 0, stdout: '{"message":"Unauthorized"}\n401', stderr: '' }));
  await assert.rejects(requestTrackerTracker(api).list(SCOPE, { view: 'open', limit: 5 } as any), /refused the auth token.*--connect/);
  assert.match(requestTrackerTracker(fakeApi({ url: 'https://rt.test', login: 'developer', token: 'CHANGE_ME' }).api).ready(), /token/);
  const t = requestTrackerTracker(fakeApi().api);
  assert.strictEqual(t.ready(), '');
  assert.deepStrictEqual((await t.scopes!()).map((s) => s.id).sort(), ['Webship private', 'Webship site']);
  assert.strictEqual(t.parseScope("it's"), null);
});

test('register adds the tracker\'s menu and tells the assistant about Request Tracker sites', () => {
  const { api, calls } = fakeApi();
  register(api);
  assert.ok(Object.keys(calls.rowMenus).length > 0);
  const said = calls.context.map((f: any) => f()).join(' ');
  assert.match(said, /RT 6\.0\.4/);
  assert.match(said, /never in a URL/);
});
