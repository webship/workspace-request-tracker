---
name: request-tracker-scenarios
description: Write webship-js scenarios for a Request Tracker site (RT, the open-source ticket tracking system) of the Webship Workspace from phrases that exist — the Request Tracker step pack's steps by area (logging in and out and a refused login, creating a ticket, one ticket with its replies, comments, status, owner, custom fields, requestors and links, a queue's tickets, mine and the search, the site's refusals, test content), the traps found on real sites, and whole features. Use when asked to write, extend or fix scenarios for a Request Tracker site, or when a scenario of the site fails on a phrase.
---

# request-tracker-scenarios

Scenarios for a site built with the Request Tracker plugin (`bash cmd-request-tracker-project.sh <site> --install
--add-users --sample-content`) in a container-based workspace (DDEV by default), tested with webship-js and
`@webship-js/request-tracker-steps` once `bash cmd-tools-testing.sh <site>` set the project up. Every phrase below
exists in the pack or in webship-js; a scenario names no platform.

## Accounts

- `Given I am a logged in user with the "developer" user`: `owner` (administers the queues, works every ticket),
  `developer` (works the tickets of both queues), `requester` (creates tickets, sees and answers its own), `viewer`
  (sees the tickets of Webship site, changes none). `Given I am not logged in` for a visitor.
- The site logs in with the user name (`developer`), and shows the real name ("Developer Test").
- The accounts are made by the build (`cmd-tools-request-tracker-cli.sh <site> --add-users`); a suite never creates or
  deletes one, and never writes a password: it logs in by the handle.

## Phrases by area

| Area | Steps |
| --- | --- |
| Session | `I am a logged in user with the "developer" user`, `I log in with the "developer" user`, `I log in as "developer" with the password "…"`, `the login should be refused with "Your username or password is incorrect"`, `I am not logged in`, `I log out`, `I should be logged in as "Developer Test"` (or the user name), `I should not be logged in` |
| Refusals | `I should be refused with "Permission Denied"`, `I should be refused the ticket "…"` (@js-off), `I should not be able to reply to the ticket` |
| Test content | `there is a ticket "Webship test …"` (`in the queue "Webship site"`; it goes after the scenario), `there is no ticket "Webship test …"` |
| Creating | `I create a ticket "Webship test …"` (`in the queue "…"`, `with the message "…"`; it goes after the scenario) |
| One ticket | `I open the ticket "…"`, `I take the ticket`, `I reply "…" to the ticket`, `I comment "…" on the ticket`, `I set the status of the ticket to "resolved"`, `I give the ticket to "owner"`, `I set the custom field "Area" of the ticket to "Back end"`, `the status of the ticket should be "…"`, `the owner of the ticket should be "…"`, `the requestors of the ticket should include "…"`, `the custom field "Area" of the ticket should be "…"`, `the ticket should show the reply "…" by "developer"` (`the comment`), `the ticket should depend on "…"` (`refer to`) |
| Lists | `I open the tickets of the queue "Webship site"`, `I open the tickets I own`, `I search for "…"`, `the ticket list should show "…"` (`should not show`), `the ticket list should be empty` |

## The sample content

`--sample-content` adds, in Webship site: "The login page does not keep the user name" (open, owned by the developer,
the owner in Cc, a reply and a comment, Area Interface), "Exported reports have no date" (new, by the requester),
"Attachments larger than 2 MB fail" (resolved, with an attachment), "The upload error page has no way back" (stalled,
by the owner, depending on the one before), "A theme of another colour" (rejected, referring to the first); and in
Webship private "The release checklist of the site" (open, owned by the owner). A suite reads them and never changes
them.

## Traps found on real sites

- A reply stays in the history: change only a ticket the scenario made (`there is a ticket "Webship test …"`), which
  goes after it (RT keeps it as deleted); `bash cmd-tools-request-tracker-cli.sh <site> --tidy` removes it for good.
- The history loads after the ticket's page, newest first: the steps wait for it.
- A reply and a comment differ: requestors see replies (correspondence), comments are the queue's workers' only.
- An action link (Take) works only from the ticket's page (RT's guard against forgery); the step opens it so.
- A ticket an account may not see answers 403 ("RT Error", "No permission to view ticket"): give the scenario @js-off.
- A requester sees its own tickets only; a viewer reads but has no Reply, and its Create answers "Permission Denied".
- The lists and the search show active tickets (new, open, stalled): a resolved ticket leaves them.

## Whole features

`examples/` holds three features that pass on a site built with `--install --add-users --sample-content`: the session
(`session.feature`), a ticket worked by a developer (`ticket.feature`) and what each account may do
(`permissions.feature`).

## The book

For any automated functional testing in this work (a Gherkin feature, a step definition, choosing a
step, a test run and its failures), read the book *Automated Functional Testing Recipes* first.

- **Where.** Use the first that exists: `.claude/automated-functional-testing-recipes/` in the project,
  `~/.claude/automated-functional-testing-recipes/` (installed by webship/webship-js-ai-agent,
  webship/webship-js-skills or webship/ai-agents), or
  https://github.com/webship/webship-js-ai-agent/tree/2.0.x/automated-functional-testing-recipes
- **How.** Its `README.md` first, then the chapter that matches the task (one file per chapter,
  named by its subject), not the single complete file.
- **Which wins.** The installed webship-js package and the step pack are the source of truth for
  step phrasing. When they differ from the book, follow them and say so.
- **For a site.** Start with `ch10-authentication-authorization.md` (logins, refusals and what each role may do),
  `ch07-waiting-dynamic-content.md` (waiting on the app's own signals) and `ch26-testing-cms-applications.md`
  (content made and removed, roles, a workflow across roles).
