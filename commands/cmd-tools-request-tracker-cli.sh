#!/usr/bin/env bash

# Installed by the Request Tracker plugin (plugins.sh --install request-tracker); __WORKSPACE__ is the workspace it was
# installed into.
#
# A Request Tracker site of this folder: what it is, its counts and its accounts; --upgrade it to the plugin's release;
# --add-users and --cancel-users the default accounts; --sample-content the sample tickets; --tidy what a test run left;
# --connect the dashboard's Request Tracker to this site.

# Bootstrap.
# Find the workspace tooling from this script, so a fresh clone needs no setup.
WORKSPACE_SCRIPTS="${WORKSPACE_SCRIPTS:-$(cd "$(dirname "${BASH_SOURCE[0]}")/../core/scripts" && pwd)}";
source ${WORKSPACE_SCRIPTS}/bootstrap.sh || exit 1 ;

# Load workspace settings.
eval $(parse_yaml ${WORKSPACE_CONFIG}/workspace.__WORKSPACE__.settings.yml);

ARGPARSE_DESCRIPTION="A Request Tracker site of __WORKSPACE__: what it is, its accounts, its upgrade"
# The args file comes with the plugin: core/scripts/plugins/request-tracker/ is where plugins.sh --install puts it.
source ${WORKSPACE_SCRIPTS}/plugins/request-tracker/args/arg-request-tracker-cli.sh || exit 1 ;

shift $#;

request_tracker_cli_tool ;
