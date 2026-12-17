# @webship.co/workspace-request-tracker

<!-- links:start -->
**Links:** [npm](https://www.npmjs.com/package/@webship.co/workspace-request-tracker) · [GitHub](https://github.com/webship/workspace-request-tracker) · [Issues](https://github.com/webship/workspace-request-tracker/issues) · [Releases](https://github.com/webship/workspace-request-tracker/releases) · [Docs](https://webship.co/docs/webship-workspace/1.0.x/plugins/request-tracker) · [Webship Workspace](https://webship.co/docs/webship-workspace/1.0.x)
<!-- links:end -->

Request Tracker (RT), the open-source ticket tracking system, for the
[Webship Workspace](https://github.com/webship/workspace), a container-based workspace (DDEV by default). The plugin
brings:

- **a builder**, `cmd-request-tracker-project.sh`: a real Request Tracker 6.0.4 site from its code at a pinned commit,
  in an image the plugin builds from it (once per container engine), on the project's own MariaDB, on DDEV (the
  default), Docker Compose, Podman or Kubernetes, set up by RT's own `rt-setup-database`, with its default accounts in
  their groups, two queues with their rights and sample tickets;
- **a tool**, `cmd-tools-request-tracker-cli.sh`: what a site is, its counts and its accounts, its upgrade, the
  default accounts, the sample tickets, a clean-up after a test run, and the dashboard's connection;
- **the step pack** [`@webship-js/request-tracker-steps`](https://github.com/webship/request-tracker-steps) wired into
  the workspace's testing setup, with a first feature for a site;
- **the tickets as work items** of the tracker family
  ([`@webship.co/workspace-tracker`](https://github.com/webship/workspace-tracker)): the RT menu on a project row lists
  them, reads one, analyzes it, and lets the workspace's AI CLI work it on a branch, with a person in charge;
- **AI items** in their folders: three agents, a skill, a command and two prompts.

## Install

From the workspace's root, the same four steps as Settings → Plugins:

```bash
bash core/scripts/plugins.sh --require @webship.co/workspace-request-tracker
bash core/scripts/plugins.sh --activate request-tracker --with-needs
bash core/scripts/plugins.sh --install request-tracker --with-needs
bash core/scripts/plugins.sh --configure request-tracker
```

Or the same steps with the core's command line, from the workspace: `webship-workspace plugin require request-tracker --with-needs`, then `plugin activate`, `plugin install` (and `plugin configure`) with the same name.

## What it needs

- A sites folder: one of the `dev`, `test`, `sandboxes` or `demos` plugins. The commands are placed there.
- The AI folders `ai-agents`, `ai-skills`, `ai-commands` and `ai-prompts`, where its AI items land.
- A container runtime: DDEV (the default), or Docker Compose, Podman or Kubernetes with the workspace's container
  runtimes (`--runtime docker`, `podman` or `kubernetes`), and Docker (or Podman, for Podman) to build RT's image.
- About 1 GB of disk for RT's image, and about 1.3 GB of free memory to build a site (its container is capped at 1 GB,
  beside MariaDB).

## Build a site

```bash
cd ~/workspace/sandboxes                      # or dev, test, demos
bash cmd-request-tracker-project.sh mysite --install --add-users --sample-content
bash cmd-request-tracker-project.sh mysite --install --add-users --runtime docker   # on Docker Compose (podman, kubernetes too)
```

| Flag | What it does |
| --- | --- |
| `--install` | The workspace account becomes a SuperUser of the site |
| `--add-users` | With `--install`: the queues Webship site and Webship private, four groups with their rights, and the default accounts in their groups |
| `--sample-content` | With `--install --add-users`: six tickets at each status of RT's lifecycle, one in the private queue |
| `--runtime <runtime>` | `ddev` (the default), `docker` (Docker Compose), `podman` or `kubernetes` |
| `--launch` | Open the site when it is ready |

**The code and the image.** Best Practical publishes no image for running RT (the one in RT's repository is for its own
tests). The builder fetches RT's code at commit `dd5c5ab2b703` (its tag rt-6.0.4, from github.com/bestpractical/rt;
the commit id is the digest) into the project's `rt-source/`, writes RT's own `.tag` file there (its configure names the
release from it), and builds `webship-request-tracker:6.0.4-dd5c5ab2b703` from the plugin's own Dockerfile
(`request-tracker.Dockerfile`): Debian 13 at a dated tag, the Perl modules Debian ships for its own RT package from apt,
the few others (Starlet, DBIx::SearchBuilder, MIME::Tools, Imager …) through RT's own `make fixdeps`, then RT's
configure for MariaDB and its standalone server and `make install` into `/opt/rt6`. It builds the image only when that
tag is missing in the runtime's engine, and says so first: **about 10 minutes the first time**, once per engine and per
RT commit. DDEV and Kubernetes (kind) take Docker's image; Podman copies Docker's when Docker has it
(`docker save | podman load`), else builds its own. `docker builder prune` leaves the image; `docker image rm` removes
it.

**The site.** On DDEV the image is a service of a generic project, at `https://mysite.ddev.site`; the project's web
container keeps the mail catcher at `https://mysite.ddev.site:8026`, where RT's mail goes (msmtp). On Docker Compose,
Podman and Kubernetes the image is the web container's, at the address the runtime gives it. On every runtime its
container runs as the project's user and reads the site's settings from the project folder
(`workspace-request-tracker/RT_SiteConfig.pm`, only you can read it, through `RT_SITE_CONFIG`): the project's MariaDB
11.4, the address RT's links and its checks of a request's origin use, its `var/` (its Mason cache, its sessions) in the
project folder. RT's own server (`rt-server`, Starlet with three workers of 500 requests each) listens on port 8080 of its container and starts
once the database setup is done. RT keeps everything in its one database, the attachments too: the row's Backup and
Import serve a site as they serve any project. Lando and Docksal are not proven for RT yet: the builder says so and stops
before it changes anything.

**The setup.** RT's own `rt-setup-database --action init --skip-create` makes its tables and initial data in the
project's database, with the password of RT's own `root` from a file only you can read, removed after. That password is
of this site only, in `workspace-request-tracker/env` (`REQUEST_TRACKER_ROOT_PASSWORD`), which the tools never print.
What the setup says goes to `workspace-request-tracker/setup.log`, and to the screen only when it fails, never with a
line that holds the password.

### The default accounts

| Account (user name) | What it may do |
| --- | --- |
| `owner` | Administers the queues and works every ticket (Webship owners) |
| `developer` | Works the tickets of both queues: replies, comments, owns, changes them (Webship developers) |
| `requester` | Creates tickets in Webship site, and sees and answers its own (Webship requesters, and the queue's Requestor role) |
| `viewer` | Sees the tickets of Webship site and changes none (Webship viewers) |

Each logs in with its user name; each is privileged (RT's own interface). Webship private is seen by its owners and
developers only. An account's password is set only when it differs, so making the accounts again keeps their sessions.

### The sample content

`--sample-content` adds six tickets, each created by its requestor, taken by its owner, answered and commented on, then
moved to its status: "The login page does not keep the user name" (open, owned by the developer, the owner in Cc, a
reply and a comment, the Area Interface), "Exported reports have no date" (new), "Attachments larger than 2 MB fail"
(resolved, with an attachment), "The upload error page has no way back" (stalled, depending on the one before), "A theme
of another colour" (rejected, referring to the first) and "The release checklist of the site" (open, in Webship
private). It is added once: queues that have tickets get none.

## The tool

```bash
bash cmd-tools-request-tracker-cli.sh mysite                           # what the site is: release, address, counts, accounts
bash cmd-tools-request-tracker-cli.sh mysite --upgrade                 # the plugin's release: image, settings, RT's own upgrade
bash cmd-tools-request-tracker-cli.sh mysite --sample-content          # the sample tickets, when the queues have none
bash cmd-tools-request-tracker-cli.sh mysite --tidy                    # the tickets a test run left ("Webship test …")
bash cmd-tools-request-tracker-cli.sh mysite --add-users               # the default accounts in their groups
bash cmd-tools-request-tracker-cli.sh mysite --cancel-users            # disable them
bash cmd-tools-request-tracker-cli.sh mysite --connect developer       # the dashboard reads this site as the developer
```

`--upgrade` brings the code and the image to the installed plugin's release, writes the site's settings again, starts
RT's server again, and runs RT's own `rt-setup-database --action upgrade` when the release changed. `--tidy` removes the
"Webship test …" tickets with RT's own shredder, in its container. `--connect <login>` makes a new auth token of the
account with RT's own code (its earlier token of the same name is removed) and writes it, with the user name and the
site's address, into `core/config/plugin.request-tracker.settings.yml`, with the sample queue as the default one when
none was set. The token is never shown.

## The tickets as work items

The plugin is a provider of the tracker family. With an RT address, a user name and an auth token in its settings
(`--connect` writes them for a site the workspace built; for your own RT, the token is in Settings → Auth Tokens), the
project rows of sites and code folders carry the **RT** menu, once they have a queue to work against (`default_scope`,
or one remembered from the list):

- **The list**: the active tickets of the queue (new, open, stalled), mine (owned by the account), owned by someone,
  and a search in the subject; each is TicketSQL.
- **One ticket**: its first message, its requestor and the last one who answered, each with their standing, and its
  replies and comments.
- **Analyze**: the AI CLI reads it and proposes a plan, with reading tools only.
- **Do the work**: the AI CLI works it on a new branch of the project (or a worktree), made from the default branch of
  the project's remote, in a screen session you watch. The ticket is saved as data, never as instructions.
- **Result**: the branch, its commits and the notes, the reviewer role, and the reply to post.
- With writes on (`allow_writes: true`): a reply, a status of RT's default lifecycle, an owner (`me` or a user name)
  and a new ticket in the queue, each your click after a preview. RT answers a refused change with its message
  ("Permission Denied"), which the dashboard shows as a refusal.

RT opens no pull request: push the branch and open its pull request from the project's forge menu (GITHUB, GITLAB)
when its remote is on a forge.

**Who is inside.** RT shows any account of a queue who works it: someone who owns a ticket of the queue is a member;
the requestor of a ticket who owns none is outside; anyone else is unknown. A ticket whose author is not a member is
analyze only unless you confirm it by its author's name (`outsider_items: refuse` refuses it).

**Credentials.** Every call is REST2 (`/REST/2.0`) with the token in the Authorization header ("token …"), from a file
only you can read: never on a command line and never in a URL. Before anything is posted, the text is checked for
credentials: the ones the tracker family knows, an RT auth token (its id, its owner's id and 32 hex digits), and the
token of the settings.

### Settings

`core/config/plugin.request-tracker.settings.yml` (Settings → Plugins → Request Tracker):

| Key | What it is |
| --- | --- |
| `url` | The Request Tracker address, without a trailing slash |
| `login` | The user name of the account the dashboard reads (and, with writes on, writes) as |
| `token` | An auth token of that account. Never printed |
| `allow_writes` | Replies, statuses, owners and new tickets to RT; `false` by default |
| `max_agents` | Author sessions at once |
| `default_scope` | The queue (its name) a workspace project works against when it remembers none |
| `scopes` | The queues the list may be switched to; empty is any the account may see |
| `work_in` | `branch` (a new branch in the project) or `worktree` (outside the workspace folders) |
| `sandbox` | `required` (the AI CLI's sandbox, and no session without it) or `off` (a person's choice) |
| `network_domains` | The domains the sandbox allows (the project's package registries) |
| `allow_web` | Web fetch and web search in the author session |
| `comments_from` | The replies and comments a saved ticket keeps: `members`, `all`, `none` |
| `outsider_items` | A ticket from someone not inside: `analyze` (work it only after a confirmation by name) or `refuse` |

## Testing a site

```bash
bash cmd-tools-testing.sh mysite                       # webship-js, the step pack, the users registry, a first feature
bash cmd-tools-testing.sh mysite --run
```

The testing setup adds `@webship-js/request-tracker-steps` to the project, its step definitions to `cucumber.js`, the
managing account (`owner`, which makes and removes the test content through the site's REST2 API), the queue of the
steps (`Webship site`), the users registry (`owner`, `developer`, `requester`, `viewer`), and
`tests/features/site.feature`.

## AI items

| Kind | Item | What it is for |
| --- | --- | --- |
| Agent | `request-tracker-site-builder` | Build, look after and remove Request Tracker sites |
| Agent | `request-tracker-tester` | Test a site with the step pack: look at the screens first, write scenarios, run, read |
| Agent | `request-tracker-issue-worker` | Work a ticket on a branch, the writes left to a person |
| Skill | `request-tracker-scenarios` | The pack's phrases by area, the traps found on real sites, whole features |
| Command | `/request-tracker-test <site>` | Set the testing stack up, run the suite, report |
| Prompt | `request-tracker-build-and-test` | Build a site and prove it with its first feature |
| Prompt | `request-tracker-issue-to-branch` | Work a ticket on a branch |

## Sponsor

Webship-js, its step packs, Webship Workspace and its plugins are free and open source. If they help your team, please [sponsor Webship](https://webship.co/sponsor). Sponsorship keeps them working with every new release of the platforms they test.

## Users and roles

The accounts the plugin makes on a site, the ones a scenario signs in as, each with a real role of Request Tracker (the build makes them with its own tools).

| User | Role in Request Tracker | What they can do |
| --- | --- | --- |
| `owner` | privileged, AdminQueue + ticket rights | Administers queues, works every ticket |
| `developer` | privileged (staff) | Works tickets |
| `requester` | unprivileged (self service) | Creates and follows own tickets |
| `viewer` | privileged, ShowTicket only | Reads tickets |

Roles as Request Tracker documents them: https://docs.bestpractical.com/rt/6.0.3/ticket_metadata.html

## License

ISC (see `LICENSE`). Request Tracker itself is GPL-2.0: the builder fetches its code and builds its image on your
machine; the plugin carries none of its code.

## Languages

The strings this plugin draws are in `i18n/en.json`, written from the sources by the core's extractor, and translated in `i18n/ar.json`, which the manifest's `translations` ships. On a dashboard drawn in Arabic the plugin's menus, pages and settings labels are in Arabic; an older dashboard shows the English text.

After changing a text a person reads, run `WORKSPACE_APP=<core>/core/workspace-app npm run i18n` and add its translation to each catalog: `npm test` fails on a string that is not in the catalogs.

The words for its items can be the owner's: `labels` (`item`, `items`) in its settings, each one string or one per language (`item: { en: request, ar: … }`); empty keeps the provider's words.
