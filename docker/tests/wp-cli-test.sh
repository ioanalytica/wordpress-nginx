#!/bin/bash
# WP-CLI as the image and the chart use it, against a real database.
#
# The image downloads WordPress with WP-CLI when it is built, unpacks it,
# installs WordPress and asks whether it is installed when the container
# starts. The chart's application-hook scripts (chart/templates/
# postinit-configmap.yaml) install, activate and update plugins, from
# wordpress.org and from a package file, write an option from standard
# input and configure W3 Total Cache. Each of these calls runs here, with
# the arguments the image and the chart pass, so that a WP-CLI that answers
# or stores differently fails this test instead of a release or a site.
#
# Needs Docker and egress to wordpress.org (the plugins the chart installs
# from there). Run against a locally built image:
#
#   ./wp-cli-test.sh wordpress-nginx:test

set -euo pipefail

IMAGE="${1:?usage: wp-cli-test.sh <image-ref>}"
NAME="wpnginx-wpcli-$$"
DB="$NAME-db"
NET="$NAME-net"
FAILURES=0
HERE="$(cd "$(dirname "$0")" && pwd)"

# The MariaDB the chart deploys by default, at its tag in chart/values.yaml.
MARIADB_IMAGE="$(sed -n '/^mariadb:/,/^[^ ]/ s/^  image: "\(.*\)"$/\1/p' "$HERE/../../chart/values.yaml")"
MARIADB_IMAGE="${MARIADB_IMAGE:?no mariadb.image in chart/values.yaml}"
DB_PASSWORD="wp-cli-test-$$"
CONFIG="$(mktemp)"

cleanup() {
    docker rm -f "$NAME" "$DB" >/dev/null 2>&1 || true
    docker network rm "$NET" >/dev/null 2>&1 || true
    rm -f "$CONFIG"
}
trap cleanup EXIT

ok()   { echo "ok:   $1"; }
fail() { echo "FAIL: $1"; FAILURES=$((FAILURES + 1)); }

# check <description> <command>: the command, run in the container, succeeds.
check() {
    local out
    if out="$(docker exec "$NAME" sh -c "$2" 2>&1)"; then ok "$1"
    else fail "$1 — $(printf '%s' "$out" | tail -n 3 | tr '\n' ' ')"; fi
}
# check_not <description> <command>: the command fails.
check_not() {
    if docker exec "$NAME" sh -c "$2" >/dev/null 2>&1; then fail "$1 — it succeeded"
    else ok "$1"; fi
}
# check_eq <description> <expected> <command>: the command prints exactly that.
check_eq() {
    local out
    out="$(docker exec "$NAME" sh -c "$3" 2>/dev/null || true)"
    if [ "$out" = "$2" ]; then ok "$1"
    else fail "$1 — expected '$2', got '$out'"; fi
}
# check_ran <description> <command> <known-failure>: the command succeeds, or
# fails with that message, which shows that it ran.
check_ran() {
    local out
    if out="$(docker exec "$NAME" sh -c "$2" 2>&1)" || grep -qF -- "$3" <<<"$out"; then ok "$1"
    else fail "$1 — $(printf '%s' "$out" | tail -n 3 | tr '\n' ' ')"; fi
}
# wait_for_nginx <container>: the start, including the application hook, is over.
wait_for_nginx() {
    local i
    for i in $(seq 1 180); do
        if docker exec "$1" sh -c 'curl -s -o /dev/null http://localhost/favicon.ico' 2>/dev/null; then return 0; fi
        sleep 1
    done
    fail "nginx of $1 did not come up"
    return 1
}

echo "=== The build: WP-CLI and the WordPress archive"
if build="$(docker run --rm --entrypoint sh "$IMAGE" -c '
    set -e
    /usr/local/bin/wp-cli --allow-root --version
    tar -tzf /home/www-data/wordpress.tgz wordpress/wp-settings.php >/dev/null
' 2>&1)"; then
    ok "the image carries the WordPress archive the start unpacks ($(head -n 1 <<<"$build"))"
else
    fail "the image carries the WordPress archive the start unpacks — $(tr '\n' ' ' <<<"$build")"
fi
# WP-CLI's cache belongs to the web user, who runs `wp`, and the image ships
# it empty: the build's own download of WordPress is not kept a second time.
# Its group is 0, with the right to write: a container that runs without
# root is a user of that group, and runs `wp` as itself.
if cache="$(docker run --rm --entrypoint sh "$IMAGE" -c '
    set -e
    [ "$(stat -c %U:%G /.wp-cli/cache)" = "www-data:root" ] || { echo "owner $(stat -c %U:%G /.wp-cli/cache)"; exit 1; }
    [ -n "$(find /.wp-cli/cache -maxdepth 0 -perm -g=rwx)" ] || { echo "mode $(stat -c %A /.wp-cli/cache)"; exit 1; }
    [ -z "$(find /.wp-cli -type f)" ] || { echo "not empty: $(find /.wp-cli -type f | head -n 3)"; exit 1; }
' 2>&1)"; then
    ok "the image carries an empty WP-CLI cache of the web user"
else
    fail "the image carries an empty WP-CLI cache of the web user — $(tr '\n' ' ' <<<"$cache")"
fi

echo "=== Starting $MARIADB_IMAGE and $IMAGE"
docker network create "$NET" >/dev/null
docker run -d --name "$DB" --network "$NET" \
    -e MARIADB_RANDOM_ROOT_PASSWORD=1 -e MARIADB_DATABASE=wordpress \
    -e MARIADB_USER=wordpress -e MARIADB_PASSWORD="$DB_PASSWORD" \
    "$MARIADB_IMAGE" >/dev/null
for i in $(seq 1 90); do
    docker exec "$DB" healthcheck.sh --connect --innodb_initialized >/dev/null 2>&1 && break
    [ "$i" = 90 ] && { echo "FAIL: MariaDB did not come up"; exit 1; }
    sleep 1
done

cat > "$CONFIG" <<PHP
<?php
define( 'DB_NAME', 'wordpress' );
define( 'DB_USER', 'wordpress' );
define( 'DB_PASSWORD', '$DB_PASSWORD' );
define( 'DB_HOST', '$DB' );
\$table_prefix = 'wp_';
if ( ! defined( 'ABSPATH' ) ) {
    define( 'ABSPATH', __DIR__ . '/' );
}
require_once ABSPATH . 'wp-settings.php';
PHP
chmod 0644 "$CONFIG"
# What the chart sets for the installer, with its defaults (chart/values.yaml),
# but a blog name without characters that WordPress stores HTML-escaped.
docker create --name "$NAME" --network "$NET" \
    -e WORDPRESS_USERNAME=user -e WORDPRESS_PASSWORD="$DB_PASSWORD" \
    -e WORDPRESS_EMAIL=user@example.com -e "WORDPRESS_BLOG_NAME=WP-CLI test" \
    -e WORDPRESS_SCHEME=http \
    "$IMAGE" >/dev/null
docker cp "$CONFIG" "$NAME:/var/www/html/wp-config.php" >/dev/null
docker start "$NAME" >/dev/null
wait_for_nginx "$NAME"
log="$(docker logs "$NAME" 2>&1)"

echo "=== The start: unpack, install, ask"
wp_version="$(docker exec "$NAME" printenv WP_VERSION)"
if grep -qF "Wordpress $wp_version is available" <<<"$log"; then ok "the start unpacks WordPress $wp_version (wp core version)"
else fail "the start unpacks WordPress $wp_version — the log lacks 'Wordpress $wp_version is available'"; fi
if grep -qF "Running Wordpress installer" <<<"$log"; then ok "a new database gets the installer (wp core install)"
else fail "a new database gets the installer — the log lacks 'Running Wordpress installer'"; fi
check    "WordPress is installed afterwards (wp core is-installed)" 'wp core is-installed'
check_eq "the installer took the blog name"   "WP-CLI test"  'wp option get blogname'
check_eq "and the admin user"                 "user"         'wp user list --role=administrator --field=user_login'

since="$(date -u +%Y-%m-%dT%H:%M:%SZ)"
docker restart "$NAME" >/dev/null
wait_for_nginx "$NAME"
relog="$(docker logs --since "$since" "$NAME" 2>&1)"
if grep -qF "WordPress is already set up." <<<"$relog"; then ok "a restart finds WordPress installed"
else fail "a restart finds WordPress installed — the log lacks 'WordPress is already set up.'"; fi
if grep -qF "Running Wordpress installer" <<<"$relog"; then fail "a restart does not run the installer again — it did"
else ok "a restart does not run the installer again"; fi

echo "=== The chart: a plugin from wordpress.org (00-preinstall-plugins.sh)"
check_not "a missing plugin is not installed (wp plugin is-installed)" 'wp plugin is-installed two-factor'
check     "it installs (wp plugin install <slug>)"                     'wp plugin install two-factor'
check     "the download is in WP-CLI's cache, no warning about it"     'out="$(wp plugin install two-factor --force 2>&1)"; echo "$out"; ! echo "$out" | grep -qF "Failed to create directory" && ls /.wp-cli/cache/plugin/two-factor-*.zip'
check     "it is installed then"                                       'wp plugin is-installed two-factor'
check_not "and not active yet (wp plugin is-active)"                   'wp plugin is-active two-factor'
check     "it activates (wp plugin activate)"                          'wp plugin activate two-factor'
check     "it is active then"                                          'wp plugin is-active two-factor'
check     "auto-updates go on (wp plugin auto-updates enable)"         'wp plugin auto-updates enable two-factor'
check_eq  "and are on"                                                 "on" 'wp plugin list --name=two-factor --field=auto_update'

echo "=== The chart: a plugin from a package file (05-idx-plugin.sh)"
# The search plugin comes as a zip from the sidecar. Two builds of a small
# plugin stand in for it, in a directory the web user can read, as the chart
# makes it.
docker exec "$NAME" sh -c '
    set -e
    mkdir -p /tmp/wpcli-pkg && chmod 0755 /tmp/wpcli-pkg
    for v in 1.0.0 1.1.0; do
        php -r '"'"'
            $v = $argv[1];
            $z = new ZipArchive();
            $z->open("/tmp/wpcli-pkg/wpcli-test-$v.zip", ZipArchive::CREATE | ZipArchive::OVERWRITE);
            $z->addFromString("wpcli-test/wpcli-test.php", "<?php\n/*\n * Plugin Name: WP-CLI test\n * Version: $v\n */\n");
            $z->close();
        '"'"' "$v"
    done
    chmod 0644 /tmp/wpcli-pkg/*.zip
'
check    "a package installs and activates (wp plugin install <zip> --activate)" 'wp plugin install /tmp/wpcli-pkg/wpcli-test-1.0.0.zip --activate'
check_eq "its version is read (wp plugin get --field=version)" "1.0.0" 'wp plugin get wpcli-test --field=version'
check    "a newer package replaces it (wp plugin install <zip> --force)" 'wp plugin install /tmp/wpcli-pkg/wpcli-test-1.1.0.zip --force'
check_eq "the version is the new one"                          "1.1.0" 'wp plugin get wpcli-test --field=version'
check    "and the plugin stays active"                          'wp plugin is-active wpcli-test'

echo "=== The chart: an option from standard input (06-idx-reindex-key.sh)"
check    "the key goes in on standard input (wp option update)" "printf '%s' 'k3y-from-stdin' | wp option update wpcli_test_key"
check_eq "and is stored as given (wp option get)" "k3y-from-stdin" 'wp option get wpcli_test_key'

echo "=== The chart: W3 Total Cache (10-configure-w3-total-cache.sh)"
check    "W3 Total Cache installs and activates"                   'wp plugin install w3-total-cache --activate'
check    "an integer option is set (wp total-cache option set --type=integer)" 'wp total-cache option set common.instance_id 42 --type=integer'
# fix_environment also writes .htaccess, which the web user may not write
# here; the chart's script goes on either way. What counts is that WP-CLI
# hands the command to W3 Total Cache and that it answers.
check_ran "the environment is fixed (wp total-cache fix_environment)" 'wp total-cache fix_environment' 'Environment adjustment failed'
check    "a string option is set (--type=string)"                  'wp total-cache option set objectcache.engine redis --type=string'
check    "a boolean option is set (--type=boolean)"                'wp total-cache option set objectcache.enabled false --type=boolean'
check_eq "the string option is stored"     "redis" 'wp total-cache option get objectcache.engine'
check_eq "the integer option is stored"    "42"    'wp total-cache option get common.instance_id'
check    "the caches flush (wp total-cache flush all)"             'wp total-cache flush all'

echo "=== The start: the database follows WordPress (wp core update-db)"
# A database one version behind stands in for the one an earlier WordPress
# series left. W3 Total Cache is active here, so the start also empties its
# caches after the upgrade.
db_version="$(docker exec "$NAME" sh -c 'wp option get db_version' 2>/dev/null || true)"
case "$db_version" in
    ''|*[!0-9]*) fail "the database version is read (wp option get db_version) — got '$db_version'" ;;
    *)
        check "the database is set one version back" "wp option update db_version $((db_version - 1))"
        since="$(date -u +%Y-%m-%dT%H:%M:%SZ)"
        docker restart "$NAME" >/dev/null
        wait_for_nginx "$NAME"
        relog="$(docker logs --since "$since" "$NAME" 2>&1)"
        if grep -qF "upgraded successfully from db version $((db_version - 1)) to $db_version" <<<"$relog"; then ok "the start upgrades the database"
        else fail "the start upgrades the database — the log lacks 'upgraded successfully from db version $((db_version - 1)) to $db_version'"; fi
        check_eq "the database is current afterwards" "$db_version" 'wp option get db_version'
        if grep -qE "Could not empty|database upgrade failed" <<<"$relog"; then fail "the caches are emptied after the upgrade — $(grep -E 'Could not empty|database upgrade failed' <<<"$relog" | head -n 1)"
        else ok "the caches are emptied after the upgrade"; fi

        since="$(date -u +%Y-%m-%dT%H:%M:%SZ)"
        docker restart "$NAME" >/dev/null
        wait_for_nginx "$NAME"
        relog="$(docker logs --since "$since" "$NAME" 2>&1)"
        if grep -qE "upgraded successfully|database upgrade failed" <<<"$relog"; then fail "a current database is left alone — the start upgraded again or failed"
        else ok "a current database is left alone"; fi

        # An upgrade that does not come to an end: another session holds a
        # read lock on the options table, so WordPress can be asked whether
        # it is installed, and the upgrade waits for its first write. The
        # hook is run by hand, with a limit of 5 seconds.
        check "the database is set one version back again" "wp option update db_version $((db_version - 1))"
        docker exec -d "$DB" mariadb -uwordpress -p"$DB_PASSWORD" wordpress \
            -e 'LOCK TABLES wp_options READ; SELECT SLEEP(25);'
        sleep 2
        stalled="$(docker exec "$NAME" sh -c 'WORDPRESS_DB_UPDATE_TIMEOUT=5 DISABLE_GREETING=1 /etc/hooks/application/init-wordpress 2>&1' || true)"
        if grep -qF "The upgrade was stopped after 5 s" <<<"$stalled"; then ok "an upgrade that does not end is stopped at its limit"
        else fail "an upgrade that does not end is stopped at its limit — $(tail -n 3 <<<"$stalled" | tr '\n' ' ')"; fi
        if grep -qF "Going on with the start" <<<"$stalled"; then ok "and the start goes on"
        else fail "and the start goes on — the hook does not say so"; fi
        # The lock is gone with its session.
        for i in $(seq 1 40); do
            docker exec "$DB" mariadb -uwordpress -p"$DB_PASSWORD" wordpress -N \
                -e "SELECT COUNT(*) FROM information_schema.processlist WHERE info LIKE '%SLEEP(25)%' AND id <> CONNECTION_ID()" 2>/dev/null | grep -qx 0 && break
            sleep 1
        done
        check_eq "the database is still behind" "$((db_version - 1))" 'wp option get db_version'
        check    "the next run of the hook upgrades it" 'DISABLE_GREETING=1 /etc/hooks/application/init-wordpress 2>&1 | grep -F "upgraded successfully"'
        check_eq "and the database is current"   "$db_version" 'wp option get db_version'
        ;;
esac

echo "=== The build's cleanup: WP-CLI's cache"
check    "the cache clears (wp-cli cli cache clear)" '/usr/local/bin/wp-cli --allow-root cli cache clear'
check    "and for the web user (wp cli cache clear)" 'wp cli cache clear && [ -z "$(find /.wp-cli/cache -type f)" ]'

echo
if [ "$FAILURES" -gt 0 ]; then
    echo "=== $FAILURES assertion(s) FAILED"
    exit 1
fi
echo "=== All assertions passed"
