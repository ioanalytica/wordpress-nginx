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
# (1.31.10 of the mainline series in shinsenter/php 6.3.0). Since 6.3.0 it is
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

ENV WP_VERSION=7.1.5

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
ARG WP_CLI_VERSION=2.12.0
ARG WP_CLI_SHA256=ce34ddd838f7351d6759068d09793f26755463b4a4610a5a5c0a97b68220d85c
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
# style as its other options. It goes in right before the final exec line:
# that line has outlived rewrites of the option blocks above it (the
# SMTP_TLS one-liner became an if/elif block and a one-liner again), and
# every option is set by then, so --tls-starttls lands after the wrapper's
# own --tls.
# The grep guards the insertion: if the base image rewrites the wrapper and
# the sed anchor no longer matches, the build fails here instead of silently
# shipping an image where smtpProtocol=ssl configures nothing.
# SC2016: the single quotes are the point - sed must see the literal $
# of the wrapper's own variables, not a build-time expansion.
# hadolint ignore=SC2016
RUN sed -i 's|^exec msmtp $options "$@"$|[ -n "$SMTP_STARTTLS" ] \&\& options="$options --tls-starttls=$SMTP_STARTTLS"\n&|' /usr/local/utils/sendmail \
 && grep -qF -- '--tls-starttls=$SMTP_STARTTLS' /usr/local/utils/sendmail \
 && bash -n /usr/local/utils/sendmail

# With SMTP_FROM set, the message's From *header* is rewritten to match it
# (plus SMTP_FROM_NAME as display name) on the way into msmtp - see
# rewrite-mail-from for why this is a transport concern and not WordPress'.
# Same guard pattern as above: if the base image reshapes the wrapper's
# final exec line, the build fails instead of silently dropping the rewrite.
# SC2016: single quotes intended, as above.
# hadolint ignore=SC2016
RUN sed -i 's|^exec msmtp $options "$@"$|[ -n "$SMTP_FROM" ] \&\& exec /usr/local/utils/rewrite-mail-from msmtp $options "$@"\nexec msmtp $options "$@"|' /usr/local/utils/sendmail \
 && grep -qF -- 'rewrite-mail-from msmtp' /usr/local/utils/sendmail \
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
# that it disables ssl_dhparam, a directive this image no longer has.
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
 && rm /etc/nginx/custom.d/00-ext-http3.conf \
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
ONBUILD RUN hook onbuild

################################################################################
