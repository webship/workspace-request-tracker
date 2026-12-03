#!/usr/bin/env bash

# Request Tracker for the Webship Workspace: build a site of Request Tracker (RT, the open-source ticket tracking system)
# from its code at the commit this plugin pins, in an image this plugin builds from it (Debian, RT's Perl modules, RT
# installed in /opt/rt6), set it up with RT's own rt-setup-database, put in its administrator, its queues with their
# groups and rights, its default accounts, its sample tickets, and wire its step pack into the testing setup.
#
# Placed by `plugins.sh --install request-tracker` in core/scripts/plugins/request-tracker/functions/, where bootstrap
# sources it after the core's own functions. Everything runs in containers, never on the host:
#   - DDEV (the default): the image is a service of a generic project, as the project's user, on the project's own
#     MariaDB (the db service), at https://<name>.ddev.site; the project's web container keeps the mail catcher, which
#     RT's mail goes to.
#   - Docker Compose, Podman and Kubernetes (--runtime docker, podman or kubernetes): the image is the web container's
#     (rt_stack image), on the project's MariaDB, RT's own server started by the stack (rt_serve), at the address the
#     runtime gives it (http://127.0.0.1:<port>, or a Kubernetes node's).
# Lando and Docksal are not proven yet: asked for one, the builder says so and changes nothing.
#
# The image: Best Practical publishes none for running RT, so the builder builds one from the plugin's own Dockerfile
# (request-tracker.Dockerfile: Debian 13, the Perl modules Debian ships for its own RT package from apt, the rest
# through RT's own `make fixdeps`, then RT's configure for MariaDB and its standalone server, and `make install`), with
# RT's code at the pinned commit as its context, tagged webship-request-tracker:<release>-<commit>, once per container
# engine and only when that tag is missing: about 10 minutes the first time, seconds after. DDEV and kind take
# Docker's; Podman takes a copy of Docker's when Docker has it (docker save | podman load), else builds its own.
#
# RT keeps everything in one database (its attachments too), so the core's own Backup and Import serve it. The site's
# own settings (RT_SiteConfig.pm, with the database's password) and what RT writes beside its database (var/: its Mason
# cache, its sessions) are in the project folder. The site's accounts and content go through RT's own objects in its
# container (request-tracker-site.pl): what it reads (accounts, passwords) comes on its input, never on a command line.
# RT's core only: no extension is added.
#
# The names the core's tools look for (the plugin's name has a dash, so each has its dash form too, at the end):
#   set_request-tracker_users          the default accounts      (cmd-tools-add-users.sh <project> request-tracker)
#   add_request-tracker_users          make them, in their roles (the same tool, and --add-users of the builder)
#   cancel_request-tracker_users       keep them from logging in (cmd-tools-cancel-users.sh <project> request-tracker)
#   testing_configure_request-tracker  the step pack             (cmd-tools-testing.sh <project>)

# The step pack a site is tested with, and the release line it is required at.
readonly REQUEST_TRACKER_STEPS_PACKAGE='@webship-js/request-tracker-steps';
readonly REQUEST_TRACKER_STEPS_VERSION='^2.0.0';

# The code: Request Tracker 6.0.4, at the commit its tag rt-6.0.4 names (the commit id is the digest), and the image.
readonly REQUEST_TRACKER_RELEASE='6.0.4';
readonly REQUEST_TRACKER_COMMIT='dd5c5ab2b7037173325fb96e9d15aeb897821e2c';
readonly REQUEST_TRACKER_REPOSITORY='https://github.com/bestpractical/rt.git';
readonly REQUEST_TRACKER_IMAGE="webship-request-tracker:${REQUEST_TRACKER_RELEASE}-${REQUEST_TRACKER_COMMIT:0:12}";

# The sample queue the default accounts work in, the private queue only its owners and developers see, the four groups
# and the custom field of the sample queue.
readonly REQUEST_TRACKER_QUEUE='Webship site';
readonly REQUEST_TRACKER_PRIVATE='Webship private';

# The folder of a site with the plugin's scripts, the site's settings and RT's var/, and the folder of RT's code (the
# context its image is built from).
readonly REQUEST_TRACKER_FILES='workspace-request-tracker';
readonly REQUEST_TRACKER_CODE='rt-source';

# The port RT's own server listens on in its container, and the free memory a build asks for, in MB: RT's server
# (its container capped at 1 GB) beside MariaDB.
readonly REQUEST_TRACKER_PORT=8080;
readonly REQUEST_TRACKER_MEMORY_MB=1280;
readonly REQUEST_TRACKER_DATABASE='mariadb:11.4';

# The default accounts, the ones a scenario logs in as (by their user name). An owner administers the queues and works
# every ticket, a developer works them, a requester creates tickets and sees and answers its own, a viewer sees the
# sample queue's tickets and changes none. Accounts are configuration, made once on the site; a test suite never creates
# or deletes one. The workspace account the builder makes with --install is not in this list.
function set_request_tracker_users() {
  users=(owner developer requester viewer);
  local user ;
  for user in "${users[@]}" ; do
    printf -v "user_${user}_name" '%s' "${user}" ;
    printf -v "user_${user}_mail" '%s' "${user}@example.com" ;
    printf -v "user_${user}_password" '%s' 'dD.123123ddd' ;
    printf -v "user_${user}_fullname" '%s' "${user^} Test" ;
    printf -v "user_${user}_role" '%s' "${user}" ;
  done
}

# The runtime of the project in this folder, or of a new build (--runtime, else the workspace's setting, else DDEV).
function request_tracker_runtime() {
  if declare -f runtime_of > /dev/null ; then runtime_of "$@" ; else echo 'ddev' ; fi
}

# The address of the site in this folder (or of a new build named PROJECT_NAME, on DDEV).
function request_tracker_url() {
  if [ "$(request_tracker_runtime)" != 'ddev' ] && declare -f rt_url > /dev/null ; then rt_url ; return ; fi
  echo "https://${1:-${PROJECT_NAME}}.ddev.site" ;
}

# Is this folder a Request Tracker site of this plugin? On DDEV the builder leaves .ddev/config.request-tracker.yaml in
# it; on another runtime the project carries the plugin's claim.
function request_tracker_is_project() {
  local project_path="${1:-$PWD}" ;
  [ -f "${project_path}/.ddev/config.request-tracker.yaml" ] && return 0 ;
  if declare -f rt_is_platform > /dev/null ; then rt_is_platform "${project_path}" request-tracker ; return $? ; fi
  return 1 ;
}

# Go to the project a tool was asked about, or say why not.
function request_tracker_enter_project() {
  local project_path="${WORKSPACE_ROOT}/${doc_name}/${PROJECT_NAME}";
  if [ ! -d "${project_path}" ] ; then
    echo "No project ${PROJECT_NAME} in ${WORKSPACE_ROOT}/${doc_name}." ;
    return 1 ;
  fi
  if ! request_tracker_is_project "${project_path}" ; then
    echo "${doc_name}/${PROJECT_NAME} is not a Request Tracker site of this plugin." ;
    return 1 ;
  fi
  request_tracker_refresh_files "${project_path}" || return 1 ;
  cd "${project_path}" || return 1 ;
}

# The plugin's scripts a site keeps a copy of (workspace-request-tracker/).
readonly REQUEST_TRACKER_SCRIPTS='request-tracker-site.pl request-tracker-serve.sh';

# The site's copies of the plugin's scripts, brought up to the installed plugin's, so a plugin updated with --install
# reaches the sites built before it. The site's own settings and values stay.
function request_tracker_refresh_files() {
  local project_path="$1" from="${WORKSPACE_SCRIPTS}/plugins/request-tracker" f ;
  [ -d "${project_path}/${REQUEST_TRACKER_FILES}" ] || return 0 ;
  for f in ${REQUEST_TRACKER_SCRIPTS} ; do
    if [ -f "${from}/${f}" ] && ! cmp -s "${from}/${f}" "${project_path}/${REQUEST_TRACKER_FILES}/${f}" ; then
      # A new file in the place of the old one: a running server (bash reads its script as it goes) keeps its own.
      cp "${from}/${f}" "${project_path}/${REQUEST_TRACKER_FILES}/${f}.new" && mv -f "${project_path}/${REQUEST_TRACKER_FILES}/${f}.new" "${project_path}/${REQUEST_TRACKER_FILES}/${f}" || return 1 ;
    fi
  done
}

# A value of the site's own values (workspace-request-tracker/env), never printed by the tools.
function request_tracker_setting() {
  sed -n "s/^$1=\\(.*\\)\$/\\1/p" "${2:-.}/${REQUEST_TRACKER_FILES}/env" 2>/dev/null | head -n 1 ;
}

# Write a value into the site's own values, in the place of its earlier one.
function request_tracker_put_setting() {
  local file="${3:-.}/${REQUEST_TRACKER_FILES}/env" ;
  grep -v "^$1=" "${file}" > "${file}.new" ; printf '%s=%s\n' "$1" "$2" >> "${file}.new" ;
  chmod 600 "${file}.new" && mv -f "${file}.new" "${file}" ;
}

# A value made for this site only: letters and digits.
function request_tracker_secret() {
  head -c 96 /dev/urandom | base64 -w0 | tr -dc 'A-Za-z0-9' | head -c "${1:-32}" ;
}

# The free memory of this machine, in MB (what the kernel says is available).
function request_tracker_free_memory() {
  awk '/^MemAvailable:/ { print int($2 / 1024) }' /proc/meminfo 2>/dev/null ;
}

# The container engine a runtime builds its images with: Podman's own for Podman, Docker's for the others.
function request_tracker_engine() {
  if [ "$1" = 'podman' ] ; then echo 'podman' ; else echo 'docker' ; fi
}

# RT's image in the runtime's engine, built from the plugin's Dockerfile with RT's code (the project's rt-source/) as
# its context, only when the tag is missing; Podman first takes a copy of Docker's when Docker has it.
function request_tracker_image() {
  local runtime="$1" code="$2" engine ; engine="$(request_tracker_engine "${runtime}")" ;
  if "${engine}" image inspect "${REQUEST_TRACKER_IMAGE}" > /dev/null 2>&1 ; then
    echo "Request Tracker's image ${REQUEST_TRACKER_IMAGE} is in ${engine} already: no build." ;
    return 0 ;
  fi
  if [ "${engine}" = 'podman' ] && command -v docker > /dev/null && docker image inspect "${REQUEST_TRACKER_IMAGE}" > /dev/null 2>&1 ; then
    echo "Copying Request Tracker's image ${REQUEST_TRACKER_IMAGE} from Docker to Podman (docker save | podman load)." ;
    if docker save "${REQUEST_TRACKER_IMAGE}" | podman load > /dev/null ; then return 0 ; fi
    echo "The copy did not work: Podman builds its own." ;
  fi
  local dockerfile="${WORKSPACE_SCRIPTS}/plugins/request-tracker/request-tracker.Dockerfile" ;
  if [ ! -f "${dockerfile}" ] || [ ! -f "${code}/configure.ac" ] ; then
    echo "The plugin's Dockerfile or Request Tracker's code is missing: its image cannot be built." ;
    return 1 ;
  fi
  echo "Building Request Tracker's image ${REQUEST_TRACKER_IMAGE} with ${engine}: this takes about 10 minutes the first time (Debian's Perl modules, a few from CPAN, RT's own install), and is done once per container engine; later builds of any Request Tracker site reuse it." ;
  local start ; start=$(date +%s) ;
  if ! "${engine}" build -q -t "${REQUEST_TRACKER_IMAGE}" -f "${dockerfile}" "${code}" > /dev/null ; then
    echo "Request Tracker's image could not be built with ${engine} (the lines above say why): nothing else was started." ;
    return 1 ;
  fi
  echo "Request Tracker's image is built, in $(( ($(date +%s) - start) / 60 )) minutes." ;
}

# RT's code at the pinned commit in the project's rt-source/: a shallow fetch of the commit, tried five times (each try
# given up when it stalls), then the commit checked out and checked; then RT's own .tag file, which its configure names
# its version from when there is no git history to describe.
function request_tracker_fetch() {
  local code="$1" i ;
  mkdir -p "${code}" || return 1 ;
  (
    cd "${code}" || exit 1 ;
    if [ ! -d .git ] ; then git init -q && git remote add origin "${REQUEST_TRACKER_REPOSITORY}" || exit 1 ; fi
    for i in 1 2 3 4 5 ; do
      timeout 300 git -c http.lowSpeedLimit=1000 -c http.lowSpeedTime=60 fetch -q --depth 1 origin "${REQUEST_TRACKER_COMMIT}" && break ;
      [ "${i}" = 5 ] && { echo "Request Tracker could not be fetched from ${REQUEST_TRACKER_REPOSITORY}." ; exit 1 ; } ;
      sleep 5 ;
    done
    git checkout -q FETCH_HEAD || exit 1 ;
    if [ "$(git rev-parse HEAD)" != "${REQUEST_TRACKER_COMMIT}" ] ; then
      echo "Request Tracker is not at the commit this plugin pins (${REQUEST_TRACKER_COMMIT}): nothing is built from it." ;
      exit 1 ;
    fi
    printf 'rt-%s' "${REQUEST_TRACKER_RELEASE}" > .tag ;
  ) ;
}

# RT's settings for this site (workspace-request-tracker/RT_SiteConfig.pm, which only you can read): the project's
# MariaDB, the address its links and its checks of a request's origin use, var/ in the project folder, its mail to the
# stack's mail catcher (DDEV's web container, else the stack's mail service).
function request_tracker_write_site_config() {
  local project_path="$1" base_url="${2%/}" runtime="$3" scheme host port mail ;
  scheme="${base_url%%://*}" ; host="${base_url#*://}" ; host="${host%%/*}" ; port="${host##*:}" ; host="${host%%:*}" ;
  [ "${port}" = "${host}" ] && { port=80 ; [ "${scheme}" = https ] && port=443 ; } ;
  mail='web' ; [ "${runtime}" = 'ddev' ] || mail='mail' ;
  mkdir -p "${project_path}/${REQUEST_TRACKER_FILES}/var/mason_data" "${project_path}/${REQUEST_TRACKER_FILES}/var/session_data" || return 1 ;
  ( umask 077 && cat > "${project_path}/${REQUEST_TRACKER_FILES}/RT_SiteConfig.pm" <<PERLEOF
# Request Tracker's settings for this site, written by the Request Tracker builder of the Webship Workspace; build again
# (or the tool's --upgrade) rather than editing by hand. RT reads them through RT_SITE_CONFIG.
Set(\$rtname, '${PROJECT_NAME:-webship}');
Set(\$Organization, 'example.com');
Set(\$WebDomain, '${host}');
Set(\$WebPort, ${port});
Set(\$WebPath, '');
# Redirects to the address above, not to the server's own port in its container.
Set(\$CanonicalizeRedirectURLs, 1);
# The session's cookie is marked secure only on https: a browser keeps a secure cookie from plain http on 127.0.0.1
# alone, not from a cluster node's address.
Set(\$WebSecureCookies, $( [ "${scheme}" = https ] && echo 1 || echo 0 ));
Set(\$WebBaseURL, '${scheme}://${host}$( { [ "${port}" = 443 ] && [ "${scheme}" = https ] ; } || { [ "${port}" = 80 ] && [ "${scheme}" = http ] ; } || printf ':%s' "${port}")');
Set(\$DatabaseType, 'mysql');
Set(\$DatabaseHost, 'db');
Set(\$DatabasePort, 3306);
Set(\$DatabaseName, 'db');
Set(\$DatabaseUser, 'db');
Set(\$DatabasePassword, 'db');
Set(\$MasonDataDir, '/var/www/html/${REQUEST_TRACKER_FILES}/var/mason_data');
Set(\$MasonSessionDir, '/var/www/html/${REQUEST_TRACKER_FILES}/var/session_data');
Set(\$LogToSTDERR, 'error');
Set(\$LogToSyslog, undef);
Set(\$CorrespondAddress, 'rt@example.com');
Set(\$CommentAddress, 'rt-comment@example.com');
Set(\$MailCommand, 'sendmailpipe');
Set(\$SendmailPath, '/usr/bin/msmtp');
Set(\$SendmailArguments, '--host=${mail} --port=1025 --from=rt@example.com -t');
1;
PERLEOF
  ) ;
}

# Write the project's files: the plugin's scripts and the site's own values (workspace-request-tracker/env, which only
# you can read: its release, its commit, its image, the password of RT's own root); on DDEV RT's service
# (.ddev/docker-compose.request-tracker.yaml), its image in .ddev/.env and the claim (.ddev/config.request-tracker.yaml);
# on another runtime the claim, the image as the web container's and its start (rt_claim, rt_stack, rt_serve).
function request_tracker_write_config() {
  local project_path="$1" runtime="$2" ;
  local from="${WORKSPACE_SCRIPTS}/plugins/request-tracker" f ;
  for f in docker-compose.request-tracker.yaml request-tracker.Dockerfile ${REQUEST_TRACKER_SCRIPTS} ; do
    [ -f "${from}/${f}" ] || { echo "${f} is not in ${from}: install the plugin (plugins.sh --install request-tracker)." ; return 1 ; } ;
  done
  mkdir -p "${project_path}/${REQUEST_TRACKER_FILES}" || return 1 ;
  for f in ${REQUEST_TRACKER_SCRIPTS} ; do cp "${from}/${f}" "${project_path}/${REQUEST_TRACKER_FILES}/${f}" || return 1 ; done
  ( umask 077 && cat > "${project_path}/${REQUEST_TRACKER_FILES}/env" <<ENVEOF
# The values of this Request Tracker site, made by the Request Tracker builder of the workspace; never printed.
# REQUEST_TRACKER_ROOT_PASSWORD is the password of RT's own root, of this site only.
REQUEST_TRACKER_RELEASE=${REQUEST_TRACKER_RELEASE}
REQUEST_TRACKER_COMMIT=${REQUEST_TRACKER_COMMIT}
REQUEST_TRACKER_IMAGE=${REQUEST_TRACKER_IMAGE}
REQUEST_TRACKER_ROOT_PASSWORD=Aa1.$(request_tracker_secret 24)
ENVEOF
  ) || return 1 ;

  if [ "${runtime}" = 'ddev' ] ; then
    cp "${from}/docker-compose.request-tracker.yaml" "${project_path}/.ddev/docker-compose.request-tracker.yaml" || return 1 ;
    printf 'REQUEST_TRACKER_IMAGE=%s\n' "${REQUEST_TRACKER_IMAGE}" > "${project_path}/.ddev/.env" || return 1 ;
    cat > "${project_path}/.ddev/config.request-tracker.yaml" <<YAMLEOF
# Request Tracker in this project: its service (docker-compose.request-tracker.yaml), its image in .env, its settings
# and values in ../${REQUEST_TRACKER_FILES}. Written by the Request Tracker builder of the workspace; build again rather
# than editing.
web_environment:
  - REQUEST_TRACKER_IMAGE=${REQUEST_TRACKER_IMAGE}
YAMLEOF
    return 0 ;
  fi

  # Another runtime: RT's image is the web container's, and the stack starts its server as the host user.
  ( cd "${project_path}" \
    && rt_claim request-tracker \
    && rt_stack image "${REQUEST_TRACKER_IMAGE}" \
    && rt_serve "${REQUEST_TRACKER_PORT}" "bash ${REQUEST_TRACKER_FILES}/request-tracker-serve.sh" ) || return 1 ;
}

# Run a command line in RT's container, as the project's user, with the site's settings; what is piped in reaches it.
function request_tracker_exec() {
  local line="RT_SITE_CONFIG=/var/www/html/${REQUEST_TRACKER_FILES}/RT_SiteConfig.pm HOME=/tmp ${1}" ;
  if [ "$(request_tracker_runtime)" = 'ddev' ] ; then
    ddev exec -s request-tracker "cd /opt/rt6 && ${line}" ;
  else
    ddev exec "cd /opt/rt6 && ${line}" ;
  fi
}

# The answer of RT's login page (200 once its server serves), asked inside the project's network.
function request_tracker_probe() {
  if [ "$(request_tracker_runtime)" = 'ddev' ] ; then
    ddev exec "curl -s -o /dev/null -m 15 -w '%{http_code}' http://request-tracker:${REQUEST_TRACKER_PORT}/NoAuth/Login.html" < /dev/null 2>/dev/null | tr -d '\r' | tail -1 ;
  else
    ddev exec "curl -s -o /dev/null -m 15 -w '%{http_code}' http://127.0.0.1:${REQUEST_TRACKER_PORT}/NoAuth/Login.html" < /dev/null 2>/dev/null | tr -d '\r' | tail -1 ;
  fi
}

# Wait until the site answers, in the project's folder: up to five minutes.
function request_tracker_wait() {
  local attempt code="" ;
  for attempt in $(seq 1 100) ; do
    code="$(request_tracker_probe)" ;
    [ "${code}" = '200' ] && return 0 ;
    sleep 3 ;
  done
  echo "Request Tracker did not answer (its login page: ${code:-none}); the end of its log:" ;
  if [ "$(request_tracker_runtime)" = 'ddev' ] ; then ddev logs -s request-tracker --tail 40 < /dev/null 2>/dev/null ; else ddev logs < /dev/null 2>/dev/null | tail -n 40 ; fi
  return 1 ;
}

# RT's own database setup (rt-setup-database --action init --skip-create, in its container) on the project's database:
# its tables, its ACLs' data, its initial data, and the password of its own root, from a file only you can read, which
# is removed after. What it says goes to workspace-request-tracker/setup.log (only you can read it), and none of it on
# the screen unless it fails, then its end without any line that holds the password. Then the mark the server waits for.
function request_tracker_setup() {
  local project_path="$1" pwfile log password status ;
  pwfile="${project_path}/${REQUEST_TRACKER_FILES}/root-password" ; log="${project_path}/${REQUEST_TRACKER_FILES}/setup.log" ;
  password="$(request_tracker_setting REQUEST_TRACKER_ROOT_PASSWORD "${project_path}")" ;
  ( umask 077 && printf '%s\n' "${password}" > "${pwfile}" && : > "${log}" ) || return 1 ;
  ( cd "${project_path}" && request_tracker_exec "perl sbin/rt-setup-database --action init --skip-create --root-password-file /var/www/html/${REQUEST_TRACKER_FILES}/root-password" < /dev/null >> "${log}" 2>&1 ) ;
  status=$? ;
  rm -f "${pwfile}" ;
  [ "${status}" -eq 0 ] && ! grep -q 'Done inserting data' "${log}" && status=1 ;
  if [ "${status}" -ne 0 ] ; then
    echo "Request Tracker's database setup (rt-setup-database) did not end well; the end of what it said:" ;
    grep -v -F -e "${password}" "${log}" | tail -n 25 ;
    return 1 ;
  fi
  # RT's server starts once the setup is done (request-tracker-serve.sh waits for this mark).
  date -u +%FT%TZ > "${project_path}/${REQUEST_TRACKER_FILES}/setup.done" ;
}

# Run verbs of request-tracker-site.pl (admin, queue, accounts, token, sample, cancel, counts, list, tidy) with RT's
# own objects in its container. A payload (accounts, passwords) travels on the input, never on a command line.
function request_tracker_site() {
  request_tracker_exec "perl /var/www/html/${REQUEST_TRACKER_FILES}/request-tracker-site.pl $*" ;
}

# The JSON of the workspace account, for request-tracker-site.pl: built in Python from the environment, so a password
# never reaches a command line.
function request_tracker_json_admin() {
  RT_LOGIN="$1" RT_PASSWORD="$2" RT_MAIL="$3" RT_REALNAME="$4" python3 -c '
import json, os
print(json.dumps({"login": os.environ["RT_LOGIN"], "password": os.environ["RT_PASSWORD"], "email": os.environ["RT_MAIL"], "realname": os.environ["RT_REALNAME"]}))' ;
}

# The groups of the sample queue, and its custom field.
readonly REQUEST_TRACKER_GROUPS_JSON='{"owners": "Webship owners", "developers": "Webship developers", "requesters": "Webship requesters", "viewers": "Webship viewers"}';

# The queues, their groups and rights, and the custom field.
function request_tracker_json_queue() {
  RT_QUEUE="${REQUEST_TRACKER_QUEUE}" RT_PRIVATE="${REQUEST_TRACKER_PRIVATE}" RT_GROUPS="${REQUEST_TRACKER_GROUPS_JSON}" python3 -c '
import json, os
print(json.dumps({"queue": os.environ["RT_QUEUE"], "private": os.environ["RT_PRIVATE"], "description": "The queue the scenarios work in.",
      "groups": json.loads(os.environ["RT_GROUPS"]), "custom_field": {"name": "Area", "values": ["Interface", "Back end"]}}))' ;
}

# The default accounts (set_request_tracker_users) as the JSON of the accounts verb: rows travel in RT_ROWS.
function request_tracker_json_accounts() {
  local user user_name user_mail user_password user_fullname user_role rows="" ;
  for user in "${users[@]}" ; do
    user_name="user_${user}_name"; user_mail="user_${user}_mail"; user_password="user_${user}_password";
    user_fullname="user_${user}_fullname"; user_role="user_${user}_role";
    rows="${rows}${!user_name}"$'\x1f'"${!user_mail}"$'\x1f'"${!user_password}"$'\x1f'"${!user_fullname}"$'\x1f'"${!user_role}"$'\x1e' ;
  done
  RT_ROWS="${rows}" RT_QUEUE="${REQUEST_TRACKER_QUEUE}" RT_GROUPS="${REQUEST_TRACKER_GROUPS_JSON}" python3 -c '
import json, os
accounts = []
for line in os.environ["RT_ROWS"].split("\x1e"):
    if line:
        login, mail, password, realname, role = line.split("\x1f")
        accounts.append({"login": login, "email": mail, "password": password, "realname": realname, "role": role})
print(json.dumps({"queue": os.environ["RT_QUEUE"], "groups": json.loads(os.environ["RT_GROUPS"]), "accounts": accounts}))' ;
}

# The sample tickets: created by the default accounts in the sample queue, at each status of RT's lifecycle (new, open,
# stalled, resolved, rejected), one in the private queue, with an owner, a Cc, a reply and a comment, an attachment,
# links and the custom field.
function request_tracker_json_sample() {
  RT_QUEUE="${REQUEST_TRACKER_QUEUE}" RT_PRIVATE="${REQUEST_TRACKER_PRIVATE}" python3 -c '
import json, os
tickets = [
    {"subject": "The login page does not keep the user name", "requestor": "requester", "owner": "developer", "status": "open",
     "content": "After a wrong password the user name field is empty again.", "cc": ["owner"], "area": "Interface",
     "replies": [{"author": "developer", "text": "Reproduced: the redirect clears the field."},
                 {"author": "developer", "text": "The form posts to a page that forgets the field.", "comment": True}]},
    {"subject": "Exported reports have no date", "requestor": "requester", "status": "new", "area": "Back end",
     "content": "The CSV export of the ticket list has no column for the date it was created."},
    {"subject": "Attachments larger than 2 MB fail", "requestor": "requester", "owner": "developer", "status": "resolved",
     "content": "An upload of a 3 MB file ends with an error page.", "area": "Back end",
     "attachment": {"name": "upload-error.txt", "content": "The upload stopped at 2 MB.\n", "type": "text/plain"},
     "replies": [{"author": "developer", "text": "Fixed with a larger upload limit."},
                 {"author": "requester", "text": "Confirmed: a 3 MB file goes through now."}]},
    {"subject": "The upload error page has no way back", "requestor": "owner", "owner": "developer", "status": "stalled",
     "content": "The error page after a failed upload has no link back to the ticket.", "depends_on": [3], "area": "Interface"},
    {"subject": "A theme of another colour", "requestor": "requester", "status": "rejected", "worker": "developer",
     "content": "Could the site have a green theme?", "refers_to": [1]},
    {"subject": "The release checklist of the site", "requestor": "owner", "owner": "owner", "status": "open", "private": True,
     "content": "Only the owners and developers see this ticket."},
]
print(json.dumps({"queue": os.environ["RT_QUEUE"], "private": os.environ["RT_PRIVATE"], "custom_field": "Area", "tickets": tickets}))' ;
}

# The release the site runs, as the builder wrote it (workspace-request-tracker/env).
function request_tracker_version() {
  local p="${WORKSPACE_ROOT}/${doc_name}/${PROJECT_NAME}" ;
  echo "$(request_tracker_setting REQUEST_TRACKER_RELEASE "${p}") ($(request_tracker_setting REQUEST_TRACKER_COMMIT "${p}" | cut -c1-12))" ;
}

# Build a Request Tracker site from nothing: the project, RT's code and image, its database setup; with --install the
# workspace account as a SuperUser; with --add-users the default accounts and the sample queues with their groups and
# rights; with --sample-content its tickets.
function request_tracker_build() {
  trim_project_name ;
  local project_path="${WORKSPACE_ROOT}/${doc_name}/${PROJECT_NAME}" ;
  local runtime ; runtime="$(cd "${WORKSPACE_ROOT}/${doc_name}" && request_tracker_runtime)" ;

  case "${runtime}" in
    ddev|docker|podman|kubernetes) ;;
    *) echo "Request Tracker builds on DDEV, Docker Compose, Podman and Kubernetes for now (--runtime ddev, docker, podman or kubernetes), not on ${runtime}: that runtime is not proven for it yet. Nothing was changed." ; exit 1 ;;
  esac
  if [ "${runtime}" != 'ddev' ] && { ! declare -f rt_stack > /dev/null || ! declare -f rt_serve > /dev/null || ! declare -f rt_claim > /dev/null ; } ; then
    echo "--runtime ${runtime} needs a Webship Workspace whose runtimes take an application's own image and server (rt_stack, rt_serve: webship/workspace#841): update the workspace, or build on DDEV. Nothing was changed." ;
    exit 1 ;
  fi
  if ! command -v "$(request_tracker_engine "${runtime}")" > /dev/null ; then
    echo "Request Tracker's image is built with $(request_tracker_engine "${runtime}"), which is not on this machine. Nothing was changed." ;
    exit 1 ;
  fi
  if [ "${ADD_USERS}" == 'yes' ] && [ "${INSTALL}" != 'yes' ] ; then
    echo "--add-users needs --install: the default accounts go into the site --install sets up." ;
    exit 1 ;
  fi
  if [ "${SAMPLE_CONTENT}" == 'yes' ] && [ "${ADD_USERS}" != 'yes' ] ; then
    echo "--sample-content needs --add-users: the sample tickets are created by the default accounts." ;
    exit 1 ;
  fi
  if [ ${#PROJECT_NAME} -gt 40 ] || ! [[ "${PROJECT_NAME}" =~ ^[a-z0-9][a-z0-9-]*$ ]] ; then
    echo "The project name ${PROJECT_NAME} must be small letters, digits and dashes (its address and its containers take it). Nothing was changed." ;
    exit 1 ;
  fi
  local free ; free="$(request_tracker_free_memory)" ;
  if [ -n "${free}" ] && [ "${free}" -lt "${REQUEST_TRACKER_MEMORY_MB}" ] ; then
    echo "Request Tracker needs about ${REQUEST_TRACKER_MEMORY_MB} MB of free memory (its server, capped at 1 GB, and MariaDB); this machine has ${free} MB available now. Stop a site you do not need, then build again. Nothing was changed." ;
    exit 1 ;
  fi

  cd ${WORKSPACE_ROOT}/${doc_name} || exit 1 ;

  # A project of the same name goes first, with its containers and its volumes (RT's database).
  drop_database ;
  rm -rf "${PROJECT_NAME:?}" ;
  mkdir -p "${PROJECT_NAME}" ;
  cd "${project_path}" || exit 1 ;

  echo "Fetching Request Tracker ${REQUEST_TRACKER_RELEASE} (${REQUEST_TRACKER_COMMIT:0:12}) from ${REQUEST_TRACKER_REPOSITORY}." ;
  request_tracker_fetch "${project_path}/${REQUEST_TRACKER_CODE}" || exit 1 ;
  request_tracker_image "${runtime}" "${project_path}/${REQUEST_TRACKER_CODE}" || exit 1 ;

  if [ "${runtime}" = 'ddev' ] ; then
    ddev config --project-type=generic --project-name=${PROJECT_NAME} --database=${REQUEST_TRACKER_DATABASE} \
      --nodejs-version=$(ddev_nodejs_version) < /dev/null || exit 1 ;
  else
    ddev config --project-type=generic --webserver-type=generic --project-name=${PROJECT_NAME} --database=${REQUEST_TRACKER_DATABASE} --auto < /dev/null || exit 1 ;
  fi
  request_tracker_write_config "${project_path}" "${runtime}" || exit 1 ;
  local base_url ; base_url="$(request_tracker_url)" ;
  request_tracker_put_setting REQUEST_TRACKER_URL "${base_url}" "${project_path}" || exit 1 ;
  request_tracker_write_site_config "${project_path}" "${base_url}" "${runtime}" || exit 1 ;

  echo "Starting the project: Request Tracker ${REQUEST_TRACKER_RELEASE} on $(echo "${REQUEST_TRACKER_DATABASE}" | sed 's/^mariadb:/MariaDB /')." ;
  ddev_up start -y < /dev/null || exit 1 ;
  echo "Setting Request Tracker's database up with its own rt-setup-database (its tables, its initial data, its root)." ;
  request_tracker_setup "${project_path}" || exit 1 ;
  request_tracker_wait || exit 1 ;

  if [ "${INSTALL}" == 'yes' ] ; then
    echo "Making the workspace account a SuperUser of the site." ;
    request_tracker_json_admin "${account_name}" "${account_pass}" "${account_mail:-${account_name}@example.com}" "${account_name^} Workspace" \
      | request_tracker_site admin || { echo "The workspace account could not be made." ; exit 1 ; } ;
    if [ "${ADD_USERS}" == 'yes' ] ; then
      set_request_tracker_users ;
      add_request_tracker_users || exit 1 ;
      cd "${project_path}" || exit 1 ;
      if [ "${SAMPLE_CONTENT}" == 'yes' ] ; then
        echo "Adding the sample content: the tickets of ${REQUEST_TRACKER_QUEUE} at each status, one in ${REQUEST_TRACKER_PRIVATE}, with an owner, a Cc, replies and comments, an attachment, links and the custom field Area." ;
        request_tracker_json_sample | request_tracker_site sample || exit 1 ;
      fi
      users=() ;
    fi
    echo "${doc_name} ${PROJECT_NAME} has been installed: Request Tracker $(request_tracker_version).";
    echo "The site: ${base_url}" ;
    echo "The workspace account logs in as ${account_name}, a SuperUser of the site; RT's own root has a password of this site only, in ${doc_name}/${PROJECT_NAME}/${REQUEST_TRACKER_FILES}/env (REQUEST_TRACKER_ROOT_PASSWORD)." ;
  else
    echo "${doc_name} ${PROJECT_NAME} is ready: Request Tracker $(request_tracker_version) at ${base_url}.";
    echo "RT's own root has a password of this site only, in ${doc_name}/${PROJECT_NAME}/${REQUEST_TRACKER_FILES}/env (REQUEST_TRACKER_ROOT_PASSWORD). Build it again with --install (and --add-users) for the workspace account and the default accounts.";
  fi

  if [ "${LAUNCH}" == 'yes' ] ; then
    ddev launch ;
  fi

  cd ${WORKSPACE_ROOT}/${doc_name};
}

# Make the default accounts, or give them back their names, passwords and groups, with the sample queues and their
# rights. The list is loaded by the caller (set_request_tracker_users): the core's add_users, the builder, the tool.
function add_request_tracker_users() {
  request_tracker_enter_project || return 1 ;
  local user user_name user_password user_role ;
  for user in "${users[@]}" ; do
    user_name="user_${user}_name"; user_password="user_${user}_password"; user_role="user_${user}_role";
    echo " ---------------------------------------------------------------- ";
    echo "      User name: ${!user_name}";
    echo "  User password: ${!user_password}";
    echo "      User role: ${!user_role}";
    echo " ================================================================= ";
  done
  request_tracker_json_queue | request_tracker_site queue > /dev/null \
    && request_tracker_json_accounts | request_tracker_site accounts > /dev/null ;
  local status=$? ;
  cd ${WORKSPACE_ROOT}/${doc_name};
  return ${status} ;
}

# Keep the default accounts from logging in (their work stays), never a SuperUser.
function cancel_request_tracker_users() {
  request_tracker_enter_project || return 1 ;
  local user user_name names=() ;
  for user in "${users[@]}" ; do
    user_name="user_${user}_name";
    echo " ---------------------------------------------------------------- ";
    echo "      User name: ${!user_name}";
    echo " ================================================================= ";
    names+=("${!user_name}") ;
  done
  python3 -c 'import json, sys; print(json.dumps({"accounts": sys.argv[1:]}))' "${names[@]}" | request_tracker_site cancel ;
  local status=$? ;
  cd ${WORKSPACE_ROOT}/${doc_name};
  return ${status} ;
}

# Point the dashboard's Request Tracker (core/config/plugin.request-tracker.settings.yml) at this site, as an account of
# it: a new auth token of that account (made by RT's own code in its container, in the place of its earlier one of the
# same name) goes into the settings file, which only you can read, never on a screen or in a log; with it the account's
# user name and the site's address, and the sample queue as the default one when none was set.
function request_tracker_connect() {
  local login="$1" settings="${WORKSPACE_CONFIG}/plugin.request-tracker.settings.yml" out token url ;
  if ! [[ "${login}" =~ ^[A-Za-z0-9._@-]+$ ]] ; then echo "--connect takes the user name of an account of the site." ; return 1 ; fi
  if [ ! -f "${settings}" ] ; then echo "No ${settings}: install the plugin first (plugins.sh --install request-tracker)." ; return 1 ; fi
  out="$(python3 -c 'import json, sys; print(json.dumps({"login": sys.argv[1], "name": "Webship Workspace"}))' "${login}" | request_tracker_site token 2>/dev/null)" ;
  token="$(printf '%s\n' "${out}" | tr -d '\r' | grep -E '^[0-9]+-[0-9]+-[0-9a-f]{32}$' | tail -n 1)" ;
  out='' ;
  if [ -z "${token}" ] ; then echo "No auth token could be made for ${login} (is it an active account of the site?)." ; return 1 ; fi
  url="$(request_tracker_setting REQUEST_TRACKER_URL)" ;
  RT_NEW_TOKEN="${token}" python3 - "${settings}" "${url}" "${login}" "${REQUEST_TRACKER_QUEUE}" <<'PYEOF' || return 1
import os, re, sys
path, url, login, queue = sys.argv[1:5]
token = os.environ['RT_NEW_TOKEN']
text = open(path).read()
def put(text, key, value):
    line = '%s: %s' % (key, value)
    if re.search(r'^%s:.*$' % key, text, re.M):
        return re.sub(r'^%s:.*$' % key, lambda m: line, text, count=1, flags=re.M)
    return text.rstrip('\n') + '\n' + line + '\n'
text = put(text, 'url', url)
text = put(text, 'login', login)
text = put(text, 'token', token)
if not re.search(r'^default_scope:[ \t]*[^ \t\n"]', text, re.M) and not re.search(r'^default_scope:[ \t]*"[^"]', text, re.M):
    text = put(text, 'default_scope', '"%s"' % queue)
fd = os.open(path + '.new', os.O_WRONLY | os.O_CREAT | os.O_TRUNC, 0o600)
with os.fdopen(fd, 'w') as f:
    f.write(text)
os.replace(path + '.new', path)
PYEOF
  token='' ;
  echo "The dashboard reads the tickets of ${url} as ${login} now: a new auth token of that account is in ${settings} (not shown here, its earlier one removed), and ${REQUEST_TRACKER_QUEUE} is the default queue when none was set." ;
}

# The site's settings written again (its address, its mail), the image of the plugin's commit there, and RT's server
# started again: what a site built by an earlier release of the plugin needs. A site of another release of RT is upgraded
# by RT's own rt-setup-database --action upgrade; its database and its accounts stay.
function request_tracker_upgrade() {
  local project_path="${PWD}" runtime was ; runtime="$(request_tracker_runtime)" ;
  was="$(request_tracker_setting REQUEST_TRACKER_RELEASE "${project_path}")" ;
  echo "Bringing Request Tracker to ${REQUEST_TRACKER_RELEASE} (${REQUEST_TRACKER_COMMIT:0:12})." ;
  request_tracker_fetch "${project_path}/${REQUEST_TRACKER_CODE}" || return 1 ;
  request_tracker_image "${runtime}" "${project_path}/${REQUEST_TRACKER_CODE}" || return 1 ;
  request_tracker_put_setting REQUEST_TRACKER_COMMIT "${REQUEST_TRACKER_COMMIT}" "${project_path}" && request_tracker_put_setting REQUEST_TRACKER_RELEASE "${REQUEST_TRACKER_RELEASE}" "${project_path}" \
    && request_tracker_put_setting REQUEST_TRACKER_IMAGE "${REQUEST_TRACKER_IMAGE}" "${project_path}" || return 1 ;
  [ "${runtime}" = 'ddev' ] && { printf 'REQUEST_TRACKER_IMAGE=%s\n' "${REQUEST_TRACKER_IMAGE}" > "${project_path}/.ddev/.env" || return 1 ; } ;
  request_tracker_write_site_config "${project_path}" "$(request_tracker_setting REQUEST_TRACKER_URL "${project_path}")" "${runtime}" || return 1 ;
  ddev restart < /dev/null > /dev/null 2>&1 ;
  if [ -n "${was}" ] && [ "${was}" != "${REQUEST_TRACKER_RELEASE}" ] ; then
    echo "Upgrading the database from ${was} with RT's own rt-setup-database." ;
    request_tracker_exec "perl sbin/rt-setup-database --action upgrade --upgrade-from ${was} --upgrade-to ${REQUEST_TRACKER_RELEASE} --skip-create" < /dev/null > "${project_path}/${REQUEST_TRACKER_FILES}/upgrade.log" 2>&1 \
      || { echo "The upgrade of the database did not end well: ${REQUEST_TRACKER_FILES}/upgrade.log says why." ; return 1 ; } ;
  else
    echo "The database is ${REQUEST_TRACKER_RELEASE}'s already: nothing to upgrade in it." ;
  fi
  request_tracker_wait || return 1 ;
  echo "Request Tracker ${REQUEST_TRACKER_RELEASE} answers again." ;
}

# What cmd-tools-request-tracker-cli.sh does: the first of --upgrade, --add-users, --cancel-users, --sample-content,
# --tidy, --connect that was asked for; with none of them, what the site is, its counts and its accounts.
function request_tracker_cli_tool() {
  trim_project_name ;
  request_tracker_enter_project || exit 1 ;

  if [ "$(request_tracker_runtime)" = 'ddev' ] ; then
    ddev describe -j 2>/dev/null | grep -q '"status":"running"' || ddev start -y < /dev/null || exit 1 ;
  else
    ddev start < /dev/null > /dev/null 2>&1 || ddev start -y < /dev/null || exit 1 ;
  fi

  if [ "${UPGRADE}" == 'yes' ] ; then
    request_tracker_upgrade ; local status=$? ;
    cd ${WORKSPACE_ROOT}/${doc_name} ; exit ${status} ;
  fi
  request_tracker_wait > /dev/null || { echo "Request Tracker of ${PROJECT_NAME} does not answer; start it again (ddev restart in ${doc_name}/${PROJECT_NAME})." ; exit 1 ; } ;

  set_request_tracker_users ;
  if [ "${ADD_USERS}" == 'yes' ] ; then
    add_request_tracker_users ;
  elif [ "${CANCEL_USERS}" == 'yes' ] ; then
    cancel_request_tracker_users ;
  elif [ "${SAMPLE_CONTENT}" == 'yes' ] ; then
    request_tracker_json_sample | request_tracker_site sample ;
  elif [ "${TIDY}" == 'yes' ] ; then
    # What a test run left: its tickets ("Webship test …"), removed with RT's own shredder.
    request_tracker_site tidy < /dev/null ;
  elif [ "${CONNECT}" != '_none_' ] ; then
    request_tracker_connect "${CONNECT}" ;
  else
    echo "${doc_name}/${PROJECT_NAME}: Request Tracker $(request_tracker_version)" ;
    echo "  the site:  $(request_tracker_setting REQUEST_TRACKER_URL)" ;
    echo "  its counts: $(request_tracker_site counts < /dev/null | tr -d '\r' | grep '^{' | tail -n 1)" ;
    echo "" ;
    request_tracker_site list < /dev/null ;
  fi
  cd ${WORKSPACE_ROOT}/${doc_name};
}

# The step pack in the testing stack of a Request Tracker site. The core's testing_configure calls this in the project
# folder once webship-js is scaffolded and before the dependencies are installed; for a project that is not one of this
# plugin's it changes nothing.
#
# It adds the pack to package.json, lists its step definitions in cucumber.js after webship-js's own, gives cucumber.js
# the tags that keep the pack's assertions that must fail out of a normal run, the account that prepares and removes
# test content (manager), the queue the steps work in when they name none, and the users registry of the default
# accounts, and writes a first feature when the project has none of its own. Every part is skipped when it is already
# there, so a second run adds what the first missed and never resets a suite.
function testing_configure_request_tracker() {
  local project_path="$1";
  request_tracker_is_project "${project_path}" || return 0 ;
  if [ ! -f "${project_path}/cucumber.js" ] || [ ! -f "${project_path}/package.json" ] ; then
    echo "  Request Tracker: cucumber.js is not here yet — run the testing setup again once webship-js is scaffolded." ;
    return 1 ;
  fi

  echo "Adding the Request Tracker step pack (${REQUEST_TRACKER_STEPS_PACKAGE} ${REQUEST_TRACKER_STEPS_VERSION}).";
  set_request_tracker_users ;
  local registry="" user user_name user_password user_fullname ;
  for user in "${users[@]}" ; do
    user_name="user_${user}_name"; user_password="user_${user}_password"; user_fullname="user_${user}_fullname";
    registry="${registry}${user}|${!user_name}|${!user_password}|${!user_fullname}"$'\n' ;
  done
  local address ; address="$(request_tracker_setting REQUEST_TRACKER_URL "${project_path}")" ;

  python3 - "${project_path}" "${REQUEST_TRACKER_STEPS_PACKAGE}" "${REQUEST_TRACKER_STEPS_VERSION}" 'REQUEST_TRACKER' "${registry}" "${address}" "${REQUEST_TRACKER_QUEUE}" <<'PYEOF' || return 1
import json, re, sys

project, pack, version, prefix, registry, address, sample = sys.argv[1:8]

pkg_file = project + '/package.json'
pkg = json.load(open(pkg_file))
if pack not in pkg.get('dependencies', {}) and pack not in pkg.get('devDependencies', {}):
    pkg.setdefault('devDependencies', {})[pack] = version
    open(pkg_file, 'w').write(json.dumps(pkg, indent=4) + '\n')
    print('  package.json: %s %s' % (pack, version))

cucumber_file = project + '/cucumber.js'
src = open(cucumber_file).read()
before = src

if ('node_modules/%s/' % pack) not in src:
    line = "'node_modules/%s/tests/step-definitions/**/*.js'," % pack
    core = re.search(r"^([ \t]*)'node_modules/webship-js/tests/step-definitions/[^']*',.*$", src, re.M)
    opening = re.search(r"^([ \t]*)require:[ \t]*\[[ \t]*$", src, re.M)
    if core:
        src = src[:core.end()] + '\n' + core.group(1) + line + src[core.end():]
    elif opening:
        src = src[:opening.end()] + '\n' + opening.group(1) + '  ' + line + src[opening.end():]
    else:
        sys.exit("  cucumber.js has no require list this can add to. Add this line to it:\n    " + line)
    print('  cucumber.js: the step definitions of %s' % pack)

if not re.search(r"^[ \t]*tags:", src, re.M):
    default = re.search(r"^([ \t]*)default:[ \t]*\{[ \t]*$", src, re.M)
    if default:
        pad = default.group(1) + '  '
        block = [
            pad + "// The pack's assertions that must fail are no part of a normal run.",
            pad + "tags: process.env.CUCUMBER_TAGS || 'not @wip and not @must-fail',",
        ]
        src = src[:default.end()] + '\n' + '\n'.join(block) + src[default.end():]
        print('  cucumber.js: the tags that keep the assertions that must fail out of a normal run')

world = re.search(r"^([ \t]*)worldParameters:[ \t]*\{[ \t]*$", src, re.M)
if not world:
    sys.exit("  cucumber.js has no worldParameters block to add the users registry to.")
pad = world.group(1) + '  '
additions = []
if not re.search(r"^[ \t]*manager:", src, re.M):
    additions += [
        pad + "// The account that prepares and removes test content through the site's REST2 API: an owner of the queues.",
        pad + "manager: process.env.MANAGER || 'owner',",
    ]
if not re.search(r"^[ \t]*queue:", src, re.M):
    additions += [
        pad + "// The queue the steps work in when they name none.",
        pad + "queue: process.env.QUEUE || '%s'," % sample,
    ]
if not re.search(r"^[ \t]*users:[ \t]*\{", src, re.M):
    rows = [r.split('|') for r in registry.splitlines() if r.strip()]
    additions += [
        pad + "// The users registry: a handle a scenario reads, mapped to an account of the site (the default accounts:",
        pad + "// cmd-tools-request-tracker-cli.sh --add-users). Override one with %s_<HANDLE>_USER and %s_<HANDLE>_PASSWORD." % (prefix, prefix),
        pad + "users: {",
    ]
    for handle, login, password, fullname in rows:
        env = '%s_%s' % (prefix, handle.upper())
        additions.append(pad + "  %s: { username: process.env.%s_USER || '%s', password: process.env.%s_PASSWORD || '%s', name: '%s' }," % (handle, env, login, env, password, fullname))
    additions.append(pad + "},")
    print('  cucumber.js: the users registry (%s)' % ', '.join(r[0] for r in rows))
if additions:
    src = src[:world.end()] + '\n' + '\n'.join(additions) + src[world.end():]
    print('  cucumber.js: the managing account and the queue of the steps')

placeholder = "process.env.LAUNCH_URL || 'http://localhost:8080'"
if placeholder in src and address:
    src = src.replace(placeholder, "process.env.LAUNCH_URL || '%s'" % address)
    print('  cucumber.js: the address of the site (%s)' % address)

if src != before:
    open(cucumber_file, 'w').write(src)
PYEOF

  local feature="${WORKSPACE_SCRIPTS}/plugins/request-tracker/site.feature" ;
  if [ -f "${feature}" ] && [ ! -f "${project_path}/tests/features/site.feature" ] ; then
    mkdir -p "${project_path}/tests/features" && cp "${feature}" "${project_path}/tests/features/site.feature" \
      && echo "  tests/features/site.feature: a first feature for the tickets" ;
  fi

  if ! ( cd "${project_path}" && request_tracker_wait > /dev/null 2>&1 ) ; then
    echo "  Request Tracker does not answer: is the site running (ddev start in ${project_path})? The default accounts and the sample content were not checked." ;
  elif ! ( cd "${project_path}" && add_request_tracker_users > /dev/null 2>&1 ) ; then
    echo "  The default accounts could not be written (bash cmd-tools-request-tracker-cli.sh <site> --add-users says why)." ;
  elif ! ( cd "${project_path}" && request_tracker_json_sample | request_tracker_site sample > /dev/null 2>&1 ) ; then
    echo "  The sample content could not be written (bash cmd-tools-request-tracker-cli.sh <site> --sample-content says why)." ;
  else
    echo "  the default accounts and the sample content are on the site (${users[*]})" ;
  fi
}

# The names the core's tools look for, with the plugin's own name (it has a dash, which a function's name may have).
function set_request-tracker_users() { set_request_tracker_users "$@" ; }
function add_request-tracker_users() { add_request_tracker_users "$@" ; }
function cancel_request-tracker_users() { cancel_request_tracker_users "$@" ; }
function testing_configure_request-tracker() { testing_configure_request_tracker "$@" ; }
function request-tracker_is_project() { request_tracker_is_project "$@" ; }
