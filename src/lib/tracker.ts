/**
 * Request Tracker, as a provider of the tracker family (@webship.co/workspace-tracker): the tickets of an RT queue, over
 * its REST2 API (/REST/2.0) as a person, with that person's auth token in the Authorization header ("token …"), from a
 * header file only this user reads: never on a command line and never in a URL. The builder's tool makes the token
 * with RT's own code (--connect <login>); on your own RT, Settings → Auth Tokens.
 *
 * A scope is a queue, by its name ("Webship site"); an item is a ticket, by its number.
 *
 * Reads: the active tickets of the queue (new, open, stalled: RT's __Active__), mine (owned by the account), owned by
 * someone, and a search in the subject; one ticket with its replies and comments. A ticket's state is its status; its
 * custom fields' values are its labels.
 *
 * Each author's standing comes from what RT shows any account of the queue's work: someone who owns a ticket of the
 * queue works it (a member); a requestor of this ticket who works none is outside; anyone else unknown, so the base keeps
 * their tickets analyze-only unless a person confirms by name. The last editor is the newest author of a reply or a
 * comment who is not its creator.
 *
 * Writes, which the base offers only with writes on, each after a person's click: a reply (Correspond), a status of
 * RT's default lifecycle, an owner, and a new ticket. RT is not a forge: the pull request of the work is opened from the
 * project's forge menu. An RT auth token is "<n>-<n>-" and 32 hex digits; the base refuses that shape, and the
 * provider's own token, in whatever is about to be posted.
 */

import fs from 'fs';
import os from 'os';
import path from 'path';
import type { PluginApi } from '@webship.co/workspace-plugin-api';
import type { Person, TrackerItem, TrackerItemFull, TrackerProvider, TrackerScope, WriteResult } from '@webship.co/workspace-tracker';

/** A queue's name, as a scope. */
const NAME_RE = /^[^\u0000-\u001f\u007f']{1,200}$/;
/** What an RT auth token looks like: its id, its owner's id, and 32 hex digits. */
export const TOKEN_RE = /(?<![A-Za-z0-9-])[0-9]{1,10}-[0-9]{1,10}-[0-9a-f]{32}(?![0-9a-f])/;
/** RT's default lifecycle: the statuses a ticket may be moved to (deleted left out). */
export const STATUSES = ['new', 'open', 'stalled', 'resolved', 'rejected'];
/** How long a queue's workers are kept before they are asked again. */
const KEEP_MS = 5 * 60 * 1000;

const configured = (v: unknown) => { const s = String(v == null ? '' : v).trim(); return s && s !== 'CHANGE_ME' ? s : ''; };

/** How a status reads: resolved or rejected is done; new is open; open and stalled are work going on. */
export function stateClassOf(status: string | undefined): TrackerItem['stateClass'] {
  if (!status) return undefined;
  if (/^(resolved|rejected|deleted)$/i.test(status)) return 'done';
  return /^new$/i.test(status) ? 'open' : 'doing';
}

/** A person of the API ({Name, RealName}), as the name to show. */
export const nameOf = (p: any) => (p && typeof p === 'object' ? String(p.RealName || p.Name || p.id || '') : String(p || ''));
const loginOf = (p: any) => (p && typeof p === 'object' ? String(p.Name || p.id || '') : String(p || ''));

/** A ticket of the API, as the base reads an item. */
export function itemOf(t: any, base: string): TrackerItem {
  const owner = loginOf(t.Owner);
  const labels: string[] = [];
  for (const cf of t.CustomFields || []) for (const v of cf.values || []) labels.push(String(v));
  return {
    id: String(t.id),
    title: String(t.Subject || ''),
    url: `${base}/Ticket/Display.html?id=${t.id}`,
    state: String(t.Status || ''),
    stateClass: stateClassOf(t.Status),
    type: t.Queue && typeof t.Queue === 'object' && t.Queue.Name ? String(t.Queue.Name) : undefined,
    assignees: owner && owner !== 'Nobody' ? [nameOf(t.Owner)] : [],
    labels,
    updated: t.LastUpdated || undefined,
  };
}

/** The statuses a ticket may go to from its status: the default lifecycle's others. */
export function transitionsOf(from: string): { id: string; name: string }[] {
  return STATUSES.filter((s) => s !== from && !(s === 'new' && from !== 'new')).map((s) => ({ id: s, name: s }));
}

/** A TicketSQL string literal. */
export const sqlString = (s: string) => `'${String(s).replace(/\\/g, '\\\\').replace(/'/g, "\\'")}'`;

export function requestTrackerTracker(api: PluginApi): TrackerProvider {
  const lib = api.lib;
  const settings = () => api.settings.read() || {};
  const base = () => configured(settings().url).replace(/\/+$/, '');
  const login = () => configured(settings().login);
  const token = () => configured(settings().token);

  /** One call of REST2: the token in a header file, the body in a file, both only this user reads, removed after. */
  async function call(method: string, p: string, body?: unknown): Promise<{ status: number; data: any }> {
    const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'ws-request-tracker-'));
    try {
      const h = path.join(dir, 'headers');
      fs.writeFileSync(h, `Authorization: token ${token()}\nAccept: application/json\n`, { mode: 0o600 });
      const args = ['-sS', '-m', '30', '-X', method, '-w', '\n%{http_code}', '-H', `@${h}`];
      if (body !== undefined) {
        const b = path.join(dir, 'body.json');
        fs.writeFileSync(b, JSON.stringify(body), { mode: 0o600 });
        args.push('-H', 'Content-Type: application/json', '--data-binary', `@${b}`);
      }
      args.push(`${base()}/REST/2.0${p}`);
      const r = await lib.run('curl', args, process.env.HOME || '/', { timeoutMs: 40 * 1000, env: process.env });
      const out = String(r.stdout || '');
      const at = out.lastIndexOf('\n');
      const status = Number(out.slice(at + 1)) || 0;
      if (!status) throw new Error(lib.cliError(String(r.stderr || 'curl did not answer')));
      let data: any = null;
      try { data = JSON.parse(at >= 0 ? out.slice(0, at) : out); } catch (_) { data = null; }
      if (status === 401) throw new Error('Request Tracker refused the auth token (401): connect again with the site\'s tool (--connect <login>)');
      return { status, data };
    } finally { fs.rmSync(dir, { recursive: true, force: true }); }
  }
  const said = (r: { status: number; data: any }) => (r.data && (r.data.message || (Array.isArray(r.data) ? r.data.join('; ') : '')) ? `: ${String(r.data.message || r.data.join('; ')).slice(0, 200)}` : '');
  async function get(p: string): Promise<any> {
    const r = await call('GET', p);
    if (r.status < 200 || r.status >= 300) throw new Error(`Request Tracker answered ${r.status}${said(r)}`);
    return r.data;
  }
  async function write(method: string, p: string, body: unknown, url: string): Promise<WriteResult & { data?: any }> {
    try {
      const r = await call(method, p, body);
      // REST2 answers a refused change with 200 and its messages: an answer that says "Permission Denied" is a refusal.
      const text = JSON.stringify(r.data || '');
      if (r.status >= 200 && r.status < 300 && !/Permission Denied|not permitted|Could not/i.test(text)) return { ok: true, error: '', url, data: r.data };
      return { ok: false, error: `Request Tracker answered ${r.status}${said(r) || `: ${text.slice(0, 200)}`}` };
    } catch (e) { return { ok: false, error: String((e as Error).message || e) }; }
  }

  // The accounts that own a ticket of a queue: who works it, as any account of the queue sees.
  const workers = new Map<string, { at: number; who: Set<string> | null }>();
  async function workersOf(scope: TrackerScope): Promise<Set<string> | null> {
    const hit = workers.get(scope.id);
    if (hit && Date.now() - hit.at < KEEP_MS) return hit.who;
    let who: Set<string> | null = new Set();
    try {
      const q = encodeURIComponent(`Queue = ${sqlString(scope.id)} AND Owner != 'Nobody'`);
      const d = await get(`/tickets?query=${q}&fields=Owner&fields[Owner]=Name&per_page=100`);
      for (const t of (d && d.items) || []) who.add(loginOf(t.Owner).toLowerCase());
    } catch (_) { who = null; }
    workers.set(scope.id, { at: Date.now(), who });
    return who;
  }
  async function personOf(scope: TrackerScope, p: any, requestors: string[]): Promise<Person> {
    const name = nameOf(p) || 'unknown';
    const who = loginOf(p).toLowerCase();
    if (!who) return { name, association: 'unknown' };
    const w = await workersOf(scope);
    if (w && w.has(who)) return { name, association: 'member' };
    if (requestors.includes(who)) return { name, association: 'outside' };
    return { name, association: 'unknown' };
  }

  const ticketUrl = (id: string) => `${base()}/Ticket/Display.html?id=${id}`;
  const LIST = 'fields=Subject,Status,Owner,Queue,LastUpdated,CustomFields&fields[Owner]=Name,RealName&fields[Queue]=Name';

  return {
    id: api.name,
    title: 'Request Tracker',
    label: 'RT',
    noun: { one: 'ticket', many: 'tickets' },
    capabilities: {
      views: ['open', 'mine', 'assigned', 'query'],
      comment: true, worklog: false, transition: true, labels: false, assign: true, create: true,
      request: 'none',
    },
    idPattern: /^[1-9][0-9]{0,9}$/,
    tokenVariables: ['RT_TOKEN', 'REQUEST_TRACKER_TOKEN'],
    tokenShapes: [['a Request Tracker auth token', TOKEN_RE]],
    secret: () => token(),
    ready: () => (!base() ? `no Request Tracker address in ${api.settings.file} (url)` : !login() ? `no user name in ${api.settings.file} (login)` : !token() ? `no auth token in ${api.settings.file} (token)` : ''),
    // A workspace project has no RT queue of its own: it remembers one, or the default is used.
    scopeOf: () => null,
    parseScope: (text) => {
      const t = String(text || '').trim();
      return NAME_RE.test(t) && base() ? { id: t, name: t, web: `${base()}/Search/Results.html?Query=${encodeURIComponent(`Queue = ${sqlString(t)} AND Status = '__Active__'`)}` } : null;
    },
    urlOf: (_s, id) => ticketUrl(id),
    account: async () => { try { return String((await get(`/user/${encodeURIComponent(login())}?fields=Name`)).Name || ''); } catch (_) { return ''; } },
    scopes: async () => {
      const d = await get('/queues/all?fields=Name&per_page=100');
      return ((d && d.items) || []).map((x: any) => String(x.Name || '')).filter((n: string) => NAME_RE.test(n))
        .map((n: string) => ({ id: n, name: n, web: `${base()}/Search/Results.html?Query=${encodeURIComponent(`Queue = ${sqlString(n)} AND Status = '__Active__'`)}` }));
    },
    list: async (scope, q) => {
      let sql = `Queue = ${sqlString(scope.id)} AND Status = '__Active__'`;
      if (q.view === 'mine') sql += ` AND Owner = ${sqlString(login())}`;
      if (q.view === 'assigned') { if (!q.who) return []; sql += ` AND Owner = ${sqlString(q.who === 'me' ? login() : q.who)}`; }
      if (q.view === 'query') sql += ` AND Subject LIKE ${sqlString(String(q.text || ''))}`;
      const per = Math.max(1, Math.min(q.limit, 100));
      const d = await get(`/tickets?query=${encodeURIComponent(sql)}&${LIST}&orderby=LastUpdated&order=DESC&per_page=${per}`);
      return ((d && d.items) || []).map((t: any) => itemOf(t, base()));
    },
    get: async (scope, id) => {
      const t = await get(`/ticket/${id}?fields[Owner]=Name,RealName&fields[Queue]=Name&fields[Requestor]=Name,RealName&fields[Creator]=Name,RealName`);
      const requestors = ((t.Requestor || []) as any[]).map((r) => loginOf(r).toLowerCase());
      const h = await get(`/ticket/${id}/history?fields=Type,Creator,Created&fields[Creator]=Name,RealName&per_page=100`);
      const tx: any[] = ((h && h.items) || []).filter((x: any) => ['Create', 'Correspond', 'Comment'].includes(String(x.Type)));
      const texts: { type: string; who: any; at: string; body: string }[] = [];
      for (const x of tx) {
        const a = await get(`/transaction/${x.id}/attachments?fields=Content,ContentType&per_page=20`).catch(() => null);
        const part = ((a && a.items) || []).find((p: any) => /^text\/plain/i.test(String(p.ContentType || '')) && p.Content);
        texts.push({ type: String(x.Type), who: x.Creator, at: String(x.Created || ''), body: part ? String(part.Content).trim() : '' });
      }
      const created = texts.find((x) => x.type === 'Create');
      const author = await personOf(scope, (created && created.who) || t.Creator, requestors);
      const creator = loginOf((created && created.who) || t.Creator).toLowerCase();
      const comments = [];
      for (const x of texts.filter((y) => y.type !== 'Create' && y.body)) comments.push({ author: await personOf(scope, x.who, requestors), body: x.body, at: x.at });
      const lastOther = [...texts].reverse().find((x) => x.type !== 'Create' && loginOf(x.who).toLowerCase() !== creator);
      const full: TrackerItemFull = {
        ...itemOf(t, base()), body: created ? created.body : '', author,
        ...(lastOther ? { lastEditor: await personOf(scope, lastOther.who, requestors) } : {}), comments,
      };
      return full;
    },
    comment: async (_scope, id, markdown) => write('POST', `/ticket/${id}/correspond`, { Content: markdown, ContentType: 'text/plain' }, ticketUrl(id)),
    transitions: async (_scope, id) => transitionsOf(String((await get(`/ticket/${id}`)).Status || '')),
    transition: async (_scope, id, to) => {
      if (!STATUSES.includes(to)) return { ok: false, error: `not a status: ${to}` };
      return write('PUT', `/ticket/${id}`, { Status: to }, ticketUrl(id));
    },
    assign: async (_scope, id, whom) => {
      const w = String(whom || '').trim();
      if (!/^[A-Za-z0-9._@-]{1,100}$/.test(w)) return { ok: false, error: `not a user name: ${whom}` };
      return write('PUT', `/ticket/${id}`, { Owner: w === 'me' ? login() : w }, ticketUrl(id));
    },
    create: async (scope, item) => {
      const r = await write('POST', '/ticket', { Queue: scope.id, Subject: item.title, Content: item.body, ContentType: 'text/plain' }, '');
      const nid = String(r.data && r.data.id);
      return r.ok ? { ok: true, error: '', id: nid, url: ticketUrl(nid) } : r;
    },
  };
}
