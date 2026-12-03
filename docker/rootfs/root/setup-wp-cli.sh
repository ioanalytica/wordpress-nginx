#!/usr/bin/env sh
echo "Installing WP-CLI ${WP_CLI_VERSION} …"
[ -z "$DEBUG" ] || set -ex && set -e

env-default "alias wp-cli='$WPCLI_PATH --allow-root'"
env-default INITIAL_PROJECT     'manual'
env-default WP_CLI_DIR          '/.wp-cli'
env-default WP_CLI_CACHE_DIR    '$WP_CLI_DIR/cache/'
env-default WP_CLI_PACKAGES_DIR '$WP_CLI_DIR/packages/'
env-default WP_CLI_CONFIG_PATH  '$WP_CLI_DIR/config.yml'
env-default WP_DEBUG            '$(is-debug && echo 1 || echo 0)'
env-default WP_DEBUG_LOG        '$(log-path stdout)'
env-default WORDPRESS_DEBUG     '$(is-debug && echo 1 || echo 0)'

# WP-CLI's directory, for the web user: the `wp` wrapper runs WP-CLI as that
# user, who cannot create a directory under /. Without it WP-CLI works with a
# warning and without a download cache. The directory is part of the
# container's own filesystem, not of a volume: the cache starts empty with
# every container, so nothing has to clean it. The paths are the defaults set
# above.
mkdir -p /.wp-cli/cache /.wp-cli/packages
chown -R www-data:www-data /.wp-cli

# The phar of the release the Dockerfile pins, never the moving latest build:
# a new WP-CLI comes as a pull request that moves WP_CLI_VERSION, and the
# image's tests run on it.
url="https://github.com/wp-cli/wp-cli/releases/download/v${WP_CLI_VERSION:?}/wp-cli-${WP_CLI_VERSION}.phar"
curl -fsSL -o "$WPCLI_PATH" "$url"
echo "${WP_CLI_SHA256:?}  $WPCLI_PATH" | sha256sum -c -
chmod 0755 "$WPCLI_PATH"
$WPCLI_PATH --allow-root --version

web-cmd wp "$WPCLI_PATH --allow-root"

# end
