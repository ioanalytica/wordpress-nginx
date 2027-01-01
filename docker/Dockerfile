################################################################################
#     These setups are part of the project: https://code.shin.company/php
#     Please respect the intellectual effort that went into creating them.
#     If you use or copy these ideas, proper credit would be appreciated.
#      - Author:  Mai Nhut Tan <shin@shin.company>
#      - License: https://code.shin.company/php/blob/main/LICENSE
################################################################################

ARG PHP_VERSION="8.4"
ARG PHP_VARIANT=""
ARG DEBUG

FROM shinsenter/php:${PHP_VERSION}-fpm-nginx-alpine

# community repo + upgrades for CVE freshness.
RUN sed -i 's/#\(.*\/community\)/\1/' /etc/apk/repositories
# The build cache keeps the upgrade layer as long as the base image is
# unchanged, which would ship an older build's package set. The release
# workflow passes the tag here, so every release upgrades afresh.
ARG APK_REFRESH
# An upgrade of a package whose configuration file the base image has changed
# leaves the packaged file next to it as <name>.apk-new (nginx.conf.apk-new
# with an NGINX upgrade). Nothing reads those files, so they go: the image
# carries no second, unused configuration, and the guards further down see
# only what NGINX loads.
RUN apk update && apk upgrade --no-cache && rm -rf /var/cache/apk/* \
 && find /etc -xdev -name '*.apk-new' -delete

# The base image builds its own NGINX with the Brotli module compiled in
# (1.31.11 of the mainline series in shinsenter/php 7.0.0). Since 6.3.0 it is
# no package at all: the package database has no nginx entry, so the upgrade
# above cannot touch it, `apk info` does not show it and a scanner that reads
# the package database does not see it. `nginx -v` tells which NGINX runs.
# Up to 6.2.1 the base image put its NGINX over the files of Alpine's nginx
# package, and up to 6.2.0 a later Alpine package replaced it during the
# upgrade. This step covers that case, should it come back: Alpine's NGINX
# has Brotli as a module of its own (nginx-mod-http-brotli, loaded through
# /etc/nginx/modules/*.conf, which this image's nginx.conf includes). The
# base image's configuration switches Brotli on, so NGINX would not start
# without the module. With the base image's own NGINX in place nothing is
# installed: loading the module into a binary that has it compiled in fails
# as well. The module is asked for at the version of the NGINX that is there,
# the only one it loads into.
RUN built="$(nginx -V 2>&1)"; version="$(nginx -v 2>&1)"; \
    case "$built" in \
        *--add-module=*ngx_brotli*) ;; \
        *) apk add --no-cache "nginx-mod-http-brotli=~${version##*/}" \
            && rm -rf /var/cache/apk/* \
            && [ -f /usr/lib/nginx/modules/ngx_http_brotli_filter_module.so ] ;; \
    esac

ENV WP_VERSION=7.2

# Links the GHCR package to this repository.
LABEL org.opencontainers.image.source="https://github.com/ioanalytica/wordpress-nginx"

# Enable SBOM attestations
# See: https://docs.docker.com/build/attestations/sbom/
ARG BUILDKIT_SBOM_SCAN_CONTEXT=true
ARG BUILDKIT_SBOM_SCAN_STAGE=true

################################################################################
ARG BUILD_FROM_IMAGE="shinsenter/phpfpm-apache"
ARG BUILD_TAG_PREFIX=""

################################################################################
COPY ./rootfs/ /

################################################################################
# https://wordpress.org/documentation/category/installation/
ENV DOCUMENT_ROOT=""
ENV DISABLE_AUTORUN_GENERATING_INDEX=1
ENV APP_PATH=/var/www/html

# recommended PHP configuration limits
ENV PHP_MAX_EXECUTION_TIME="600"
ENV PHP_MAX_INPUT_TIME="400"
ENV PHP_MAX_INPUT_VARS="1000"
ENV PHP_MEMORY_LIMIT="256M"
ENV PHP_POST_MAX_SIZE="48M"
ENV PHP_UPLOAD_MAX_FILESIZE="32M"

# PHP accepts only session ids it has issued itself. The base image has set
# this by default and has dropped the default again, so the image states it.
ENV PHP_SESSION_USE_STRICT_MODE="1"

# NGINX keeps an idle client connection open for 120 seconds. A proxy in
# front reuses its connections to the pod: Traefik keeps an idle one for 90
# seconds, and NGINX's own default of 75 closes it first, so the proxy can
# send a request on a connection that has just gone. The base image has this
# default since shinsenter/php 6.2.0 and has taken defaults back before, so
# the image states it. The start hook writes the value into
# custom.d/00-keepalive_timeout.conf.
ENV NGINX_KEEPALIVE_TIMEOUT="120"

################################################################################
# installs wp-cli
# A release of WP-CLI, checked against its sum: the image downloads WordPress
# with it at build time, and the start and the chart's application hooks run
# it (docker/tests/wp-cli-test.sh holds these calls). WP_CLI_SHA256 is filled
# by the workflow pin-checksums.yml on Renovate's pull request.
# renovate: datasource=github-releases depName=wp-cli/wp-cli
ARG WP_CLI_VERSION=3.0.1
ARG WP_CLI_SHA256=9fa301a5a49818abc77f5a0c70656978487cefc53150c1abc3ac2562d733a161
ARG WPCLI_PATH=/usr/local/bin/wp-cli

# hadolint ignore=DL3059
RUN /root/setup-wp-cli.sh

# The hook runner goes on after a hook fails, so a download whose archive is
# missing or of another kind would only show when a container starts and
# finds no WordPress to unpack. The build stops here instead.
# hadolint ignore=DL3059
RUN hook create-project \
 && tar -tzf /home/www-data/wordpress.tgz wordpress/wp-settings.php >/dev/null
RUN phpaddmod imagick memcache && apk update && apk upgrade --no-cache && rm -Rf /tmp/*

################################################################################
# The base image defaults SMTP_HOST to "mailpit" (its dev mail-catcher, port
# 1025) in /usr/local/etc/.env. In production that default makes PHP mail()
# resolve a nonexistent host and fail silently on every wp_mail() call.
# Emptying the defaults makes the sendmail wrapper refuse loudly instead
# ("[mail error] SMTP_HOST is not defined") until a deployment sets SMTP_HOST;
# with the port empty, msmtp falls back to its native default (25).
# This must happen at build time: the .env uses ":=" expansion, which applies
# the default even when the variable is set but empty, so a runtime
# SMTP_HOST="" cannot disable it. The grep guards against the base image
# moving or renaming the lines, which would silently bring the default back.
RUN sed -i -e 's|:="mailpit"|:=""|' -e 's|:="1025"|:=""|' /usr/local/etc/.env \
 && ! grep -qE 'mailpit|SMTP_PORT.*1025' /usr/local/etc/.env

# The sendmail wrapper exposes msmtp's --tls switch as SMTP_TLS, which with
# msmtp's default tls_starttls=on means STARTTLS (port 587). Implicit-TLS
# submission (smtps, port 465) additionally needs --tls-starttls=off, which
# the wrapper has no variable for - so teach it SMTP_STARTTLS in the same
# style as its other options.
# Since shinsenter/php 7.0.0 the wrapper runs msmtp in two places: it reads
# the header block of a message that comes without SMTP_FROM and without -f
# to look for a From header, and pipes such a message into msmtp; every
# other message goes to an msmtp it execs. Both calls take the same
# $options, so the new option goes in once, right before the first of them:
# every option is set by then, and --tls-starttls lands after the wrapper's
# own --tls.
# /usr/sbin/sendmail is a link to the wrapper since 7.0.0, so a program
# that calls that path gets this change and the next one as well.
# The checks guard the insertion: if the base image rewrites the wrapper and
# the sed anchor no longer matches, if it runs msmtp a third time or if one
# of the calls comes before the new line or without $options, the build
# fails here instead of silently shipping an image where smtpProtocol=ssl
# configures nothing. They read copies of the wrapper, one without its
# comments and one from the new line on: a command that fails stops the
# build then, where in a pipe it would leave the next one nothing to count.
# SC2016: the single quotes are the point - sed must see the literal $
# of the wrapper's own variables, not a build-time expansion.
# hadolint ignore=SC2016
RUN sed -i 's~^\[ "$buffered" -eq 1 ] || exec msmtp $options "$@"$~[ -n "$SMTP_STARTTLS" ] \&\& options="$options --tls-starttls=$SMTP_STARTTLS"\n&~' /usr/local/utils/sendmail \
 && grep -qF -- '--tls-starttls=$SMTP_STARTTLS' /usr/local/utils/sendmail \
 && grep -v '^[[:space:]]*#' /usr/local/utils/sendmail > /tmp/sendmail-without-comments \
 && [ "$(grep -cE '(^|[[:space:]])msmtp[[:space:]]' /tmp/sendmail-without-comments)" = 2 ] \
 && sed -n '/--tls-starttls=\$SMTP_STARTTLS/,$p' /usr/local/utils/sendmail > /tmp/sendmail-from-new-line \
 && [ "$(grep -cF 'msmtp $options "$@"' /tmp/sendmail-from-new-line)" = 2 ] \
 && rm /tmp/sendmail-without-comments /tmp/sendmail-from-new-line \
 && bash -n /usr/local/utils/sendmail

# With SMTP_FROM set, the message's From *header* is rewritten to match it
# (plus SMTP_FROM_NAME as display name) on the way into msmtp - see
# rewrite-mail-from for why this is a transport concern and not WordPress'.
# Both msmtp calls of the wrapper go through $send, which is msmtp alone or
# msmtp behind the rewrite. As the wrapper stands, a message with SMTP_FROM
# set takes the exec call; the piped one gets the same treatment, so that
# the rewrite does not depend on which of the two a later wrapper picks.
# Same guard pattern as above: if the base image reshapes one of the two
# call lines, the build fails instead of silently dropping the rewrite. The
# last check finds a call that still runs msmtp directly.
# SC2016: single quotes intended, as above.
# hadolint ignore=SC2016
RUN sed -i \
        -e 's~^\[ "$buffered" -eq 1 ] || exec msmtp $options "$@"$~send="msmtp"\n[ -n "$SMTP_FROM" ] \&\& send="/usr/local/utils/rewrite-mail-from msmtp"\n[ "$buffered" -eq 1 ] || exec $send $options "$@"~' \
        -e 's~^\({ printf .%s. "$headers"; cat; } | \)msmtp $options "$@"$~\1$send $options "$@"~' \
        /usr/local/utils/sendmail \
 && grep -qF 'send="/usr/local/utils/rewrite-mail-from msmtp"' /usr/local/utils/sendmail \
 && [ "$(grep -cF '$send $options "$@"' /usr/local/utils/sendmail)" = 2 ] \
 && grep -v '^[[:space:]]*#' /usr/local/utils/sendmail > /tmp/sendmail-without-comments \
 && ! grep -E '(^|[[:space:]])msmtp[[:space:]]' /tmp/sendmail-without-comments \
 && rm /tmp/sendmail-without-comments \
 && bash -n /usr/local/utils/sendmail /usr/local/utils/rewrite-mail-from

# The image serves the site over HTTP on port 80 and nothing else: TLS ends
# at the Ingress. The base image's default site also listens on 443, for TLS
# (sites-enabled/00-default.conf) and for HTTP/3 (custom.d/00-ext-http3.conf,
# which announces it in an Alt-Svc header as well), with a key pair it
# creates under /etc/ssl/site when it is built. Nothing uses those listeners,
# so they go, and with them the key material: a container has no private
# key to serve or to read. That holds for the image's filesystem. The layer
# of the base image keeps its copy of the files, as layers do; a scanner
# that reads an image layer by layer still finds them there. The TLS
# settings of the http block went the same way; they are left out of this
# image's nginx.conf.
# The base image's start hook finds no dhparam.pem then and says in the log
# that it disables ssl_dhparam, a directive this image no longer has. With
# SERVER_HTTP_PORT set (shinsenter/php 7.0.0) the hook moves the listeners
# of 00-default.conf and of 00-ext-http3.conf, so that file stays, with a
# comment as its only line: the hook finds it, and no line in the log says
# that a file is missing.
# The greps guard the removal: if the base image moves a listener to another
# file, renames one of the files or adds a certificate elsewhere in the NGINX
# configuration, the build fails here instead of shipping an image that
# listens on 443 again or does not start for want of the key pair. The
# second one matches a listen directive on anything but port 80, in any file
# and commented out or not; the start hook comments the IPv6 ones in and out.
RUN sed -i -E \
        -e '/^[[:space:]]*listen[[:space:]]+(\[::\]:)?443[[:space:]]/d' \
        -e '/^[[:space:]]*ssl_certificate(_key)?[[:space:]]/d' \
        -e '/^[[:space:]]*# SSL$/d' \
        /etc/nginx/sites-enabled/00-default.conf \
 && [ -f /etc/nginx/custom.d/00-ext-http3.conf ] \
 && echo '# This image has no listener for HTTP/3, see docker/Dockerfile.' > /etc/nginx/custom.d/00-ext-http3.conf \
 && rm -r /etc/ssl/site \
 && grep -qE '^[[:space:]]*listen[[:space:]]+80[[:space:]]' /etc/nginx/sites-enabled/00-default.conf \
 && ! grep -rnE '^[[:space:]]*#?[[:space:]]*listen[[:space:]]+(\[::\]:)?([^8[[:space:]]|8[^0]|80[^[:space:];])' /etc/nginx \
 && ! grep -rnE 'ssl_|[[:space:]]quic([[:space:];]|$)|http3|Alt-Svc|/etc/ssl/site' /etc/nginx \
 && ! grep -rlE -e '-----BEGIN [A-Z ]*PRIVATE KEY-----' /etc/ssl /etc/nginx

# NGINX closes its connection to PHP-FPM after every request. The base image
# sets fastcgi_keep_conn on in its PHP location (custom.d/01-common.conf,
# since shinsenter/php 6.1.0) and pairs it with a keepalive cache in the
# upstream block of its own nginx.conf, which this image replaces. Neither
# fits a pool of five on-demand workers behind a Unix socket: a PHP-FPM
# worker that serves a kept connection waits on it for the next request
# without any timeout, and NGINX holds the connection for a minute after the
# response (or, with the cache, every NGINX worker process holds its own
# idle connections), so a handful of requests leaves the pool fully bound
# and every further request waiting. Opening a Unix socket costs
# microseconds, so the setting had nothing to gain here.
# The greps guard the change: the build fails if the directive is not where
# the sed expects it, if a later base image switches it on elsewhere, or if
# it caches upstream connections in a file this image does not replace. The
# two negative checks read every file with its comments stripped and match
# the directive wherever it stands on a line, also after another directive
# or an opening brace. The stripped copy goes to a file first, so that a
# failing sed fails the build instead of leaving grep nothing to object to.
RUN sed -i -E 's/^([[:space:]]*fastcgi_keep_conn[[:space:]]+)on;/\1off;/' /etc/nginx/custom.d/01-common.conf \
 && grep -qE '^[[:space:]]*fastcgi_keep_conn[[:space:]]+off;' /etc/nginx/custom.d/01-common.conf \
 && find /etc/nginx -type f -exec sed -E 's/#.*//' {} + > /tmp/nginx-without-comments \
 && ! grep -E '(^|[[:space:];{])fastcgi_keep_conn[[:space:]]+on([[:space:];]|$)' /tmp/nginx-without-comments \
 && ! grep -E '(^|[[:space:];{])keepalive[[:space:]]+[0-9]' /tmp/nginx-without-comments \
 && rm /tmp/nginx-without-comments

################################################################################
# The base image starts NGINX with the user of its worker processes on the
# command line, whoever the container runs as. Only root can change the
# user, so a container that runs as another user had NGINX say at every
# start that the directive is ignored. The start script now passes the
# directive only as root, where it reads as before.
# The greps guard the change: the build fails if the start script no longer
# has the two places the sed expects, or still passes the directive
# unconditionally.
# hadolint ignore=DL3059,SC2016
RUN sed -i \
        -e 's~^exec wait-for ~user_directive=""\n[ "$(id -u)" = 0 ] \&\& user_directive="user $APP_USER $APP_GROUP;"\n&~' \
        -e 's~nginx -g "daemon off;user $APP_USER $APP_GROUP;pid $NGINX_PID;"$~nginx -g "daemon off;${user_directive}pid $NGINX_PID;"~' \
        /etc/s6-overlay/user-bundles.d/nginx/run \
 && grep -qxF '[ "$(id -u)" = 0 ] && user_directive="user $APP_USER $APP_GROUP;"' /etc/s6-overlay/user-bundles.d/nginx/run \
 && grep -qF 'nginx -g "daemon off;${user_directive}pid $NGINX_PID;"' /etc/s6-overlay/user-bundles.d/nginx/run \
 && [ "$(grep -c 'user \$APP_USER' /etc/s6-overlay/user-bundles.d/nginx/run)" = 1 ] \
 && [ "$(grep -c 'nginx -g' /etc/s6-overlay/user-bundles.d/nginx/run)" = 1 ] \
 && bash -n /etc/s6-overlay/user-bundles.d/nginx/run

################################################################################
# PHP-FPM has the same habit: the base image writes the pool's user and group
# at every start, and PHP-FPM, which can set them only as root, says for both
# pools that it ignores them. The script that writes the pool already leaves
# the owner and group of the socket out without root; user and group join
# them. As root the pool reads as before.
# The greps guard the change: the build fails if the script no longer has
# the one line the sed expects, or has it anywhere but under the condition
# that the user is not root.
# hadolint ignore=DL3059,SC2016
RUN sed -i -E 's~^( *unset\(\$settings\[.listen\.owner.\], \$settings\[.listen\.group.\])\);$~\1, $settings["user"], $settings["group"]);~' /usr/local/utils/php-envvars \
 && grep -qF 'unset($settings['"'"'listen.owner'"'"'], $settings['"'"'listen.group'"'"'], $settings["user"], $settings["group"]);' /usr/local/utils/php-envvars \
 && [ "$(grep -c 'unset(\$settings\[' /usr/local/utils/php-envvars)" = 1 ] \
 && grep -A1 -F "if (trim((string) shell_exec('id -u')) !== '0') {" /usr/local/utils/php-envvars > /tmp/without-root \
 && grep -qF '$settings["user"], $settings["group"]);' /tmp/without-root \
 && rm /tmp/without-root

################################################################################
# Any user of group 0 can run the image, root stays the default (shinsenter/php
# 7.0.0, "Run as non-root"). Such a container writes the NGINX and PHP
# settings of its start and unpacks WordPress as its own user, so these paths
# have to be writable for group 0. The base image ends its build with this
# step; the COPY above and the steps after it brought directories and files
# without the group's write bit again (/etc/nginx, the document root, the
# settings of the PHP modules added here, WP-CLI's directory), so it is
# repeated for what this build wrote. /var/www and the document root without
# their content, like the base image.
# For the group only, never for www-data or everyone: with root as the
# container's user, PHP and the NGINX workers run as www-data and must not be
# able to change the server's configuration. The last check holds that:
# neither www-data nor nginx is a member of group 0. The one before it fails
# the build if a path is left that group 0 cannot write.
# hadolint ignore=DL3059
RUN for path in /etc/nginx /usr/local/etc /.wp-cli; do \
        find "$path" ! -type l \( ! -group 0 -o ! -perm -g=rw -o -type d ! -perm -g=x \) \
            -exec chgrp 0 {} + -exec chmod g+rwX {} + || exit 1; \
    done \
 && chgrp 0 /var/www /var/www/html \
 && chmod g+rwx /var/www /var/www/html \
 && find /etc/nginx /usr/local/etc /.wp-cli ! -type l \( ! -group 0 -o ! -perm -g=rw -o -type d ! -perm -g=x \) > /tmp/not-group-writable \
 && find /var/www /var/www/html -maxdepth 0 \( ! -group 0 -o ! -perm -g=rwx \) >> /tmp/not-group-writable \
 && ! grep . /tmp/not-group-writable \
 && rm /tmp/not-group-writable \
 && id -G www-data > /tmp/web-groups \
 && id -G nginx >> /tmp/web-groups \
 && ! grep -wq 0 /tmp/web-groups \
 && rm /tmp/web-groups

################################################################################
ONBUILD RUN hook onbuild

################################################################################
