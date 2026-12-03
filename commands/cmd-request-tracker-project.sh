#!/usr/bin/env bash

# workspace-name: Request Tracker (ticket tracking)

# Installed by the Request Tracker plugin (plugins.sh --install request-tracker); __WORKSPACE__ is the workspace it was
# installed into.
#
# Build a Request Tracker (RT) site in containers from its code at the commit the plugin pins, in an image the plugin
# builds from it once per container engine (about 10 minutes the first time), on the project's own MariaDB: on DDEV at
# https://<name>.ddev.site (the default), or on Docker Compose, Podman or Kubernetes with --runtime docker, podman or
# kubernetes, at the address the runtime gives it. With --install the workspace account is a SuperUser of the site; with
# --add-users the default accounts in their groups and the queues Webship site and Webship private; with
# --sample-content its tickets at each status.

# Bootstrap.
# Find the workspace tooling from this script, so a fresh clone needs no setup.
WORKSPACE_SCRIPTS="${WORKSPACE_SCRIPTS:-$(cd "$(dirname "${BASH_SOURCE[0]}")/../core/scripts" && pwd)}";
source ${WORKSPACE_SCRIPTS}/bootstrap.sh || exit 1 ;

# Load workspace settings.
eval $(parse_yaml ${WORKSPACE_CONFIG}/workspace.__WORKSPACE__.settings.yml);

# Distribution.
distribution_name="request-tracker";
distribution_title="Request Tracker";

ARGPARSE_DESCRIPTION="Build a ${distribution_title} site in __WORKSPACE__"
# The args file comes with the plugin: core/scripts/plugins/request-tracker/ is where plugins.sh --install puts it.
source ${WORKSPACE_SCRIPTS}/plugins/request-tracker/args/arg-request-tracker.sh || exit 1 ;

shift $#;

request_tracker_build ;
