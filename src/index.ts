/**
 * Request Tracker for Webship Workspace: a platform plugin and a provider of the tracker family.
 *
 * What the package carries is placed by the installer from the manifest: the builder and the tool in the sites
 * folders, their functions and argparse under core/scripts/plugins/request-tracker/ (with the Dockerfile of RT's image,
 * the Perl script the builder runs with RT's own objects in its container, its server's start, its DDEV service, and
 * the first feature of a site), and its AI items (ai/ in this package) in the folder of their kind.
 *
 * What register() adds: the tickets of an RT as work items (@webship.co/workspace-tracker): the RT menu on the project
 * rows of sites and code folders that work against an RT queue, the list, one ticket, analyze, do the work with the
 * workspace's AI CLI on a branch, and, with writes on, a reply, a status, an owner and a new ticket, each a person's
 * click after a preview. And what the assistant is told.
 *
 * Everything the dashboard is asked for goes through `api`; this package requires nothing from the dashboard's own
 * files, so it can be installed from npm and removed without a trace.
 */

import type { PluginApi } from '@webship.co/workspace-plugin-api';
import { registerTracker } from '@webship.co/workspace-tracker';

import { requestTrackerTracker } from './lib/tracker';

export { requestTrackerTracker };

/** The plugin's name: a site is a generic project in containers that the plugin claims, and the core's tools call its functions under it. */
export const PLATFORM = 'request-tracker';

/** The commands the installer places in every sites folder. */
export const COMMANDS = ['cmd-request-tracker-project.sh', 'cmd-tools-request-tracker-cli.sh'];

/** The agents the installer places in the AI Agents folder. */
export const AGENTS = ['request-tracker-site-builder', 'request-tracker-tester', 'request-tracker-issue-worker'];

/** The skill the installer places in the AI Skills folder (a folder each, with its SKILL.md). */
export const SKILLS = ['request-tracker-scenarios'];

/** The slash command the installer places in the AI Commands folder. */
export const AI_COMMANDS = ['request-tracker-test'];

/** The prompts the installer places in the AI Prompts folder: each a whole launch command for a new session. */
export const PROMPTS = ['request-tracker-build-and-test', 'request-tracker-issue-to-branch'];

/** What the assistant is told about Request Tracker sites in this workspace (the tickets are told by the tracker). */
export function assistantContext(): string {
  return [
    'Request Tracker (RT; a plugin, @webship.co/workspace-request-tracker), the open-source ticket tracking system: a site is built with',
    '`bash cmd-request-tracker-project.sh <name> --install --add-users --sample-content` from a sites folder (dev, test, sandboxes, demos):',
    'RT 6.0.4 at the commit the plugin pins (fetched from github.com/bestpractical/rt and checked), in an image the plugin builds from it (Debian 13, RT\'s Perl modules from Debian and a few from CPAN, RT\'s own standalone server), once per container engine: about 10 minutes the first time, seconds after; on the project\'s MariaDB 11.4,',
    'on DDEV at https://<name>.ddev.site (a service of a generic project), or with `--runtime docker`, `podman` or `kubernetes` at the address the runtime gives it. Its container runs as the project\'s user, capped at 1 GB; its settings (RT_SiteConfig.pm) and its var/ are in the project folder, and its one database holds its attachments, so the row\'s Backup and Import serve it.',
    'RT\'s own rt-setup-database makes its tables, with the password of its own root from a file only you can read, removed after; that password is of the site only, in workspace-request-tracker/env.',
    '`--install` makes the workspace account a SuperUser; `--add-users` adds the queues Webship site and Webship private, four groups with their rights, and the default accounts, logging in with their user names: owner (administers the queues, works every ticket), developer (works them), requester (creates tickets, sees and answers its own), viewer (sees the sample queue, changes nothing);',
    '`--sample-content` adds six tickets at each status of RT\'s lifecycle (new, open, stalled, resolved, rejected), one in the private queue, with an owner, a Cc, replies and comments, an attachment, links and the custom field Area.',
    '`bash cmd-tools-request-tracker-cli.sh <name>` says what the site is, its counts and its accounts; `--upgrade` brings it to the plugin\'s release (RT\'s own rt-setup-database --action upgrade when the release changed);',
    '`--sample-content` adds the sample tickets later, `--tidy` removes the tickets a test run left ("Webship test …") with RT\'s own shredder, `--add-users` gives the default accounts back their values and `--cancel-users` disables them,',
    'and `--connect <login>` points the dashboard\'s Request Tracker at the site as that account (a new auth token in the plugin\'s settings, never shown, in the place of its earlier one; the dashboard sends it in the Authorization header of REST2 requests, never in a URL).',
    '`bash cmd-tools-testing.sh <name>` sets up webship-js with the Request Tracker step pack; `--run` runs the suite.',
    `For Request Tracker sites hand over to the agent \`${AGENTS[0]}\`, for testing one to \`${AGENTS[1]}\`, for working a ticket to \`${AGENTS[2]}\`.`,
    `The plugin also places the skill ${SKILLS.map((a) => `\`${a}\``).join(', ')} (the step pack's phrases, by area) in ai-skills/,`,
    `the command ${AI_COMMANDS.map((a) => `\`/${a} <site>\``).join(', ')} in ai-commands/ and the prompts ${PROMPTS.map((a) => `\`${a}\``).join(' and ')} in ai-prompts/.`,
    'Never run RT\'s tools on the host for a project; removing the project removes its database and its files too.',
  ].join(' ');
}

export function register(api: PluginApi): void {
  registerTracker(api, requestTrackerTracker(api));
  if (typeof api.addAssistantContext === 'function') api.addAssistantContext(assistantContext);
}
