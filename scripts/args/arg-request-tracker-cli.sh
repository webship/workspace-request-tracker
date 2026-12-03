#!/usr/bin/env bash

argparse "$@" <<ARGEOF || exit 1
parser.add_argument('PROJECT_NAME',
                    help='The name of the Request Tracker project in this folder.')
parser.add_argument('-u', '--upgrade',
                    action='store_true',
                    default=False,
                    help='Bring the site to the release this plugin pins: its image, its settings, and RT\'s own rt-setup-database --action upgrade when the release changed; its database and its accounts stay.')
parser.add_argument('-a', '--add-users',
                    action='store_true',
                    default=False,
                    help='Make the default accounts (owner, developer, requester, viewer) in their groups, with the queues and their rights, or give them back their names, passwords and groups.')
parser.add_argument('-c', '--cancel-users',
                    action='store_true',
                    default=False,
                    help='Disable the default accounts: they cannot log in any more, and their work stays.')
parser.add_argument('-s', '--sample-content',
                    action='store_true',
                    default=False,
                    help='Add the sample tickets the step pack and the tracker are tested on, when the queues have none.')
parser.add_argument('-t', '--tidy',
                    action='store_true',
                    default=False,
                    help='Remove what a test run left: its tickets ("Webship test …"), with RT\'s own shredder.')
parser.add_argument('--connect',
                    default="_none_",
                    help='Point the dashboard\'s Request Tracker at this site as this account: a new auth token of it goes into core/config/plugin.request-tracker.settings.yml (never shown), with the site\'s address. Example: --connect developer')
ARGEOF
