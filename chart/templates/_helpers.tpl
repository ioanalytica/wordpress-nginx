{{- /*
Copyright IO ANALYTICA. All Rights Reserved.
SPDX-License-Identifier: Apache-2.0
*/}}

{{/* vim: set filetype=mustache: */}}

{{/*
Return the proper WordPress image name.
The tag is the chart version: a release builds the image and the chart
together and tags both with it.
*/}}
{{- define "wordpress.image" -}}
{{- $imageRoot := merge (dict "tag" .Chart.Version) .Values.image -}}
{{- include "common.images.image" (dict "imageRoot" $imageRoot "global" .Values.global) -}}
{{- end -}}

{{/*
Return the proper image name (for the metrics image)
*/}}
{{- define "wordpress.metrics.image" -}}
{{- include "common.images.image" (dict "imageRoot" .Values.metrics.image "global" .Values.global) -}}
{{- end -}}

{{/*
Return the proper Docker Image Registry Secret Names
*/}}
{{- define "wordpress.imagePullSecrets" -}}
{{- include "common.images.pullSecrets" (dict "images" (list .Values.image .Values.metrics.image) "global" .Values.global) -}}
{{- end -}}

{{/*
 Create the name of the service account to use
 */}}
{{- define "wordpress.serviceAccountName" -}}
{{- if .Values.serviceAccount.create -}}
    {{ default (include "common.names.fullname" .) .Values.serviceAccount.name }}
{{- else -}}
    {{ default "default" .Values.serviceAccount.name }}
{{- end -}}
{{- end -}}

{{/*
Return the WordPress configuration secret
*/}}
{{- define "wordpress.configSecretName" -}}
{{- if .Values.existingWordPressConfigurationSecret -}}
    {{- printf "%s" (tpl .Values.existingWordPressConfigurationSecret $) -}}
{{- else -}}
    {{- printf "%s-configuration" (include "common.names.fullname" .) | trunc 63 | trimSuffix "-" -}}
{{- end -}}
{{- end -}}

{{/*
Return true if a secret object should be created for WordPress configuration
*/}}
{{- define "wordpress.createConfigSecret" -}}
{{- if and .Values.wordpressConfiguration (not .Values.existingWordPressConfigurationSecret) }}
    {{- true -}}
{{- end -}}
{{- end -}}

{{/*
Return the WordPress NGINX configuration configmap
*/}}
{{- define "wordpress.nginx.configmapName" -}}
{{- if .Values.existingNginxConfigurationConfigMap -}}
    {{- printf "%s" (tpl .Values.existingNginxConfigurationConfigMap $) -}}
{{- else -}}
    {{- printf "%s-nginx-configuration" (include "common.names.fullname" .) | trunc 63 | trimSuffix "-" -}}
{{- end -}}
{{- end -}}

{{/*
Return true if a configmap should be created for NGINX configuration
*/}}
{{- define "wordpress.nginx.createConfigmap" -}}
{{- if and .Values.nginxConfiguration (not .Values.existingNginxConfigurationConfigMap) }}
    {{- true -}}
{{- end -}}
{{- end -}}

{{/*
Return the WordPress NGINX server block addition
*/}}
{{- define "wordpress.nginx.serverblockConfigmapName" -}}
{{- if .Values.existingCustomServerBlockAdditionConfigMap -}}
    {{- printf "%s" (tpl .Values.existingCustomServerBlockAdditionConfigMap $) -}}
{{- else -}}
    {{- printf "%s-nginx-serverblock-addition" (include "common.names.fullname" .) | trunc 63 | trimSuffix "-" -}}
{{- end -}}
{{- end -}}

{{/*
Return true if a configmap should be created for NGINX server block addition
*/}}
{{- define "wordpress.nginx.createServerblockConfigmap" -}}
{{- if and .Values.nginxCustomServerBlockAddition (not .Values.existingCustomServerBlockAdditionConfigMap) }}
    {{- true -}}
{{- end -}}
{{- end -}}

{{/*
Return the name of the configmap holding PHP execution allowlist overrides
*/}}
{{- define "wordpress.nginx.phpAllowlistConfigmapName" -}}
{{- printf "%s-nginx-php-allowlist" (include "common.names.fullname" .) | trunc 63 | trimSuffix "-" -}}
{{- end -}}

{{/*
Return true if a configmap should be created for PHP execution allowlist overrides
*/}}
{{- define "wordpress.nginx.createPhpAllowlistConfigmap" -}}
{{- if or (ne .Values.phpExecutionAllowlist.mode "enforce") .Values.phpExecutionAllowlist.extraAllowedPaths }}
    {{- true -}}
{{- end -}}
{{- end -}}

{{/*
Return the name of the REST API hardening configmap
*/}}
{{- define "wordpress.nginx.restHardeningConfigmapName" -}}
{{- printf "%s-nginx-rest-hardening" (include "common.names.fullname" .) | trunc 63 | trimSuffix "-" -}}
{{- end -}}

{{/*
Return true if a configmap should be created for REST API hardening overrides
*/}}
{{- define "wordpress.nginx.createRestHardeningConfigmap" -}}
{{- if or (ne .Values.restApiHardening.mode "off") .Values.restApiHardening.extraDeniedPaths }}
    {{- true -}}
{{- end -}}
{{- end -}}

{{/*
Return the MariaDB Hostname
*/}}
{{- define "wordpress.databaseHost" -}}
{{- if .Values.mariadb.enabled }}
    {{- printf "%s-mariadb" (include "common.names.fullname" .) -}}
{{- else -}}
    {{- printf "%s" .Values.externalDatabase.host -}}
{{- end -}}
{{- end -}}

{{/*
Return the MariaDB Port
*/}}
{{- define "wordpress.databasePort" -}}
{{- if .Values.mariadb.enabled }}
    {{- printf "3306" -}}
{{- else -}}
    {{- printf "%d" (.Values.externalDatabase.port | int ) -}}
{{- end -}}
{{- end -}}

{{/*
Return the MariaDB Host:Port
*/}}
{{- define "wordpress.databaseFullHost" -}}
{{- if .Values.mariadb.enabled }}
    {{- printf "%s-mariadb:3306" (include "common.names.fullname" .) -}}
{{- else -}}
    {{- printf "%s:%d" .Values.externalDatabase.host (.Values.externalDatabase.port | int ) -}}
{{- end -}}
{{- end -}}

{{/*
Return the MariaDB Database Name
*/}}
{{- define "wordpress.databaseName" -}}
{{- if .Values.mariadb.enabled }}
    {{- printf "%s" .Values.mariadb.auth.database -}}
{{- else -}}
    {{- printf "%s" .Values.externalDatabase.database -}}
{{- end -}}
{{- end -}}

{{/*
Return the MariaDB User
*/}}
{{- define "wordpress.databaseUser" -}}
{{- if .Values.mariadb.enabled }}
    {{- printf "%s" .Values.mariadb.auth.username -}}
{{- else -}}
    {{- printf "%s" .Values.externalDatabase.user -}}
{{- end -}}
{{- end -}}

{{/*
Return the MariaDB charset
*/}}
{{- define "wordpress.databaseCharset" -}}
{{- if .Values.mariadb.enabled }}
    {{- printf "%s" (.Values.mariadb.databaseCharset | default "utf8mb4") -}}
{{- else -}}
    {{- printf "%s" ( default "utf8mb4" .Values.externalDatabase.databaseCharset ) -}}
{{- end -}}
{{- end -}}

{{/*
Return the MariaDB collation
*/}}
{{- define "wordpress.databaseCollation" -}}
{{- if .Values.mariadb.enabled }}
    {{- printf "%s" (.Values.mariadb.databaseCollation | default "") -}}
{{- else -}}
    {{- printf "%s" ( default "" .Values.externalDatabase.databaseCollation ) -}}
{{- end -}}
{{- end -}}

{{/*
Return the MariaDB Secret Name
*/}}
{{- define "wordpress.databaseSecretName" -}}
{{- if .Values.mariadb.enabled }}
    {{- if .Values.mariadb.auth.existingSecret -}}
        {{- printf "%s" .Values.mariadb.auth.existingSecret -}}
    {{- else -}}
        {{- printf "%s" (include "common.names.fullname" .) -}}
    {{- end -}}
{{- else if .Values.externalDatabase.existingSecret -}}
    {{- include "common.tplvalues.render" (dict "value" .Values.externalDatabase.existingSecret "context" $) -}}
{{- else -}}
    {{- printf "%s-externaldb" (include "common.names.fullname" .) -}}
{{- end -}}
{{- end -}}

{{/*
Return the cache hostname
*/}}
{{- define "wordpress.cacheHost" -}}
{{- if .Values.memcached.enabled }}
    {{- $releaseNamespace := .Release.Namespace }}
    {{- $clusterDomain := .Values.clusterDomain }}
    {{- printf "%s-cache.%s.svc.%s" (include "common.names.fullname" .) $releaseNamespace $clusterDomain -}}
{{- else -}}
    {{- printf "%s" .Values.externalCache.host -}}
{{- end -}}
{{- end -}}

{{/*
Return the cache port
*/}}
{{- define "wordpress.cachePort" -}}
{{- if .Values.memcached.enabled }}
    {{- printf "6379" -}}
{{- else -}}
    {{- printf "%d" (.Values.externalCache.port | int ) -}}
{{- end -}}
{{- end -}}

{{/*
Return and validate the cache type
*/}}
{{- define "wordpress.cacheType" -}}
{{- $validCacheTypes := list "memcached" "redis" -}}
{{- if not (has .Values.externalCache.type $validCacheTypes) -}}
    {{- fail (printf "externalCache.type must be one of %v" $validCacheTypes) -}}
{{- end -}}
{{- /* The bundled server is reached over the Redis protocol, the one on
       which it asks for its password. */ -}}
{{- ternary "redis" .Values.externalCache.type .Values.memcached.enabled -}}
{{- end -}}

{{/*
W3 Total Cache's common.instance_id, the first component of every cache key.
W3TC draws it once at activation and keeps it in wp-content, so a copied
wp-content carries it to the copy, and two sites on one cache server then
share keys. Derived from "<namespace>/<release>" unless set explicitly: the
first 28 bits of its SHA-256, plus one, since W3TC treats 0 as unset.
*/}}
{{- define "wordpress.w3tcInstanceId" -}}
{{- $id := .Values.wordpressCacheInstanceId -}}
{{- if or (kindIs "invalid" $id) (eq (toString $id) "") -}}
{{- $digits := dict "0" 0 "1" 1 "2" 2 "3" 3 "4" 4 "5" 5 "6" 6 "7" 7 "8" 8 "9" 9 "a" 10 "b" 11 "c" 12 "d" 13 "e" 14 "f" 15 -}}
{{- $n := 0 -}}
{{- range $c := splitList "" (sha256sum (printf "%s/%s" .Release.Namespace .Release.Name) | trunc 7) -}}
{{- $n = add (mul $n 16) (get $digits $c) -}}
{{- end -}}
{{- add1 $n -}}
{{- else -}}
{{- /* A number from a values file arrives as float64, which toString
       would print in exponent notation. */ -}}
{{- $text := toString $id -}}
{{- if or (kindIs "float64" $id) (kindIs "int" $id) (kindIs "int64" $id) -}}
{{- $text = ternary (printf "%.0f" (float64 $id)) "" (eq (float64 $id) (floor $id)) -}}
{{- else if not (kindIs "string" $id) -}}
{{- $text = "" -}}
{{- end -}}
{{- if not (regexMatch "^[1-9][0-9]{0,9}$" $text) -}}
{{- fail (printf "wordpressCacheInstanceId: %v is not a positive integer" $id) -}}
{{- end -}}
{{- if gt (atoi $text) 2147483647 -}}
{{- fail (printf "wordpressCacheInstanceId: %v exceeds 2147483647" $id) -}}
{{- end -}}
{{- $text -}}
{{- end -}}
{{- end -}}

{{/*
A list value as the chart renders it, for templates that read its entries:
a list, or text for the template engine that renders to one, comes back as
YAML under the key "items". Read it with
  (include "wordpress.renderedList" (dict "value" .Values.x "context" $) | fromYaml).items
The wrapping key is there because fromYaml reads a map, and fromYamlArray is
not in every Helm 3 release.
*/}}
{{- define "wordpress.renderedList" -}}
items:
{{- $rendered := include "common.tplvalues.render" (dict "value" .value "context" .context) | trim }}
{{- if $rendered }}
{{ $rendered | indent 2 }}
{{- end }}
{{- end -}}

{{/*
True when extraEnvVars has an entry of the given name. The entries are read
as the Deployment renders them, so text for the template engine and a
templated name count as well. Call it with
  (include "wordpress.extraEnvVarsSet" (dict "name" "X" "context" $))
*/}}
{{- define "wordpress.extraEnvVarsSet" -}}
{{- $name := .name -}}
{{- range (include "wordpress.renderedList" (dict "value" .context.Values.extraEnvVars "context" .context) | fromYaml).items -}}
{{- if kindIs "map" . -}}
{{- if eq (toString .name) $name -}}
{{- true -}}
{{- end -}}
{{- end -}}
{{- end -}}
{{- end -}}

{{/*
True when extraEnvVars has an entry named WORDPRESS_CONFIG_EXTRA.
*/}}
{{- define "wordpress.extraEnvVarsSetConfigExtra" -}}
{{- include "wordpress.extraEnvVarsSet" (dict "name" "WORDPRESS_CONFIG_EXTRA" "context" $) -}}
{{- end -}}

{{/*
Return the value for the WP_CACHE constant in wp-config.php.
An unset wordpressWpCache follows wordpressConfigureCache; an explicit
true/false wins. Note that "default" is unusable here - it would treat an
explicit false as unset.
*/}}
{{- define "wordpress.wpCache" -}}
{{- if kindIs "invalid" .Values.wordpressWpCache -}}
{{- ternary "true" "false" .Values.wordpressConfigureCache -}}
{{- else -}}
{{- ternary "true" "false" .Values.wordpressWpCache -}}
{{- end -}}
{{- end -}}

{{/*
The wp-config.php the init container writes to the volume on every start.
Kept in one place because the file-integrity watcher pins its SHA-256 at
render time (wordpress.fim.wpConfigDigest): the digest must cover exactly
the bytes the init container writes, so both read this template.
*/}}
{{- define "wordpress.wpConfigPhp" -}}
<?php
// a helper function to lookup "env_FILE", "env", then fallback
if (!function_exists('getenv_docker')) {
    // https://github.com/docker-library/wordpress/issues/588 (WP-CLI will load this file 2x)
    function getenv_docker($env, $default) {
        if ($fileEnv = getenv($env . '_FILE')) {
            return rtrim(file_get_contents($fileEnv), "\r\n");
        }
        else if (($val = getenv($env)) !== false) {
            return $val;
        }
        else {
            return $default;
        }
    }
}

define( 'DB_NAME', getenv_docker('WORDPRESS_DB_NAME', 'wordpress') );
define( 'DB_USER', getenv_docker('WORDPRESS_DB_USER', 'example username') );
define( 'DB_PASSWORD', getenv_docker('WORDPRESS_DB_PASSWORD', 'example password') );
define( 'DB_HOST', getenv_docker('WORDPRESS_DB_HOST', 'mysql') );
define( 'DB_CHARSET', getenv_docker('WORDPRESS_DB_CHARSET', 'utf8mb4') );
define( 'DB_COLLATE', getenv_docker('WORDPRESS_DB_COLLATE', '') );

$table_prefix = getenv_docker('WORDPRESS_TABLE_PREFIX', 'wp_');

define('WP_TEMP_DIR', '/tmp/wp-tmp');
define( 'WP_DEBUG', false );
define( 'FS_METHOD', 'direct' );

// Page cache drop-in loading. Set from the chart rather than left
// to the cache plugin, because this file is regenerated on every
// container start and a plugin-written constant would not survive.
define( 'WP_CACHE', {{ include "wordpress.wpCache" . }} );

if (isset($_SERVER['HTTP_HOST'])) {
    define( 'WP_HOME', getenv_docker('WORDPRESS_SCHEME', 'http') . '://' . $_SERVER['HTTP_HOST'] . '/' );
    define( 'WP_SITEURL', getenv_docker('WORDPRESS_SCHEME', 'http') . '://' . $_SERVER['HTTP_HOST'] . '/' );
} elseif ($host = getenv_docker('WORDPRESS_HOSTNAME', '')) {
    // wp-cli/cron: no request context. The canonical hostname
    // reaches the site through the ingress, so the public
    // scheme stays valid from inside the pod.
    define( 'WP_HOME', getenv_docker('WORDPRESS_SCHEME', 'http') . '://' . $host . '/' );
    define( 'WP_SITEURL', getenv_docker('WORDPRESS_SCHEME', 'http') . '://' . $host . '/' );
} else {
    // No request, no hostname. TLS terminates at the ingress,
    // so a loopback URL must stay plain http on the container
    // port.
    define( 'WP_HOME', 'http://localhost:' . getenv_docker('NGINX_HTTP_PORT_NUMBER', '80') . '/' );
    define( 'WP_SITEURL', 'http://localhost:' . getenv_docker('NGINX_HTTP_PORT_NUMBER', '80') . '/' );
}
define( 'WP_AUTO_UPDATE_CORE', false );

if (isset($_SERVER['HTTP_X_FORWARDED_PROTO']) && strpos($_SERVER['HTTP_X_FORWARDED_PROTO'], 'https') !== false) {
    $_SERVER['HTTPS'] = 'on';
}

if ($configExtra = getenv_docker('WORDPRESS_CONFIG_EXTRA', '')) {
    eval($configExtra);
}
{{- if .Values.idx.enabled }}

// Reach the idx sidecar over loopback: it shares this pod's
// network namespace, so this is the shortest path and needs
// neither DNS nor egress. The plugin's server-side calls (update
// check, reindex) otherwise resolve through site_url() to the
// site's public URL, which the pod can only use if it may reach
// the site from the inside — restrictive network policies may
// prevent that. It then fails silently: the plugin stops
// offering updates while the search keeps working, because that
// runs in the visitor's browser and never takes this path.
// Defined after WORDPRESS_CONFIG_EXTRA so an operator can
// override it there for split-pod or external setups.
if ( ! defined( 'WORDPRESS_IDX_BASE' ) ) {
    define( 'WORDPRESS_IDX_BASE', 'http://127.0.0.1:{{ .Values.idx.port }}{{ .Values.idx.basePath }}' );
}
{{- end }}

if ( ! defined( 'ABSPATH' ) ) {
    define( 'ABSPATH', __DIR__ . '/' );
}

require_once ABSPATH . 'salts.php';
require_once ABSPATH . 'wp-settings.php';

/**
 * Disable pingback.ping xmlrpc method to prevent WordPress from participating in DDoS attacks
 */
if ( !defined( 'WP_CLI' ) ) {
  // remove x-pingback HTTP header
  add_filter("wp_headers", function($headers) {
          unset($headers["X-Pingback"]);
          return $headers;
  });
  // disable pingbacks
  add_filter( "xmlrpc_methods", function( $methods ) {
          unset( $methods["pingback.ping"] );
          return $methods;
  });
}
{{- end -}}

{{/*
Return the name of the denied paths configmap
*/}}
{{- define "wordpress.nginx.deniedPathsConfigmapName" -}}
{{- printf "%s-nginx-denied-paths" (include "common.names.fullname" .) | trunc 63 | trimSuffix "-" -}}
{{- end -}}

{{/*
True when the post-init ConfigMap is rendered: any of the features that
ship scripts for the application hook is in use.
*/}}
{{- define "wordpress.createPostinitConfigmap" -}}
{{- if or .Values.customPostInitScripts .Values.wordpressConfigureCache .Values.wordpressPreinstallPlugins .Values.idx.enabled -}}
{{- true -}}
{{- end -}}
{{- end -}}

{{/*
Return the name of the gone hosts configmap
*/}}
{{- define "wordpress.nginx.goneHostsConfigmapName" -}}
{{- printf "%s-nginx-gone-hosts" (include "common.names.fullname" .) | trunc 63 | trimSuffix "-" -}}
{{- end -}}

{{/*
True when retired hostnames are declared: redirect.goneHosts is only acted
on while the redirect feature is enabled, because the browser redirect
reuses redirect.targetUrl.
*/}}
{{- define "wordpress.redirect.hasGoneHosts" -}}
{{- if and .Values.redirect.enabled .Values.redirect.goneHosts -}}
{{- true -}}
{{- end -}}
{{- end -}}

{{/*
The URL browsers are sent to from a retired host: redirect.targetUrl
normalized to its root with a trailing slash. Deliberately not
path-preserving - the paths of a retired host do not exist at the target.
*/}}
{{- define "wordpress.redirect.goneTarget" -}}
{{- printf "%s/" (trimSuffix "/" .Values.redirect.targetUrl) -}}
{{- end -}}

{{/*
Translate one nginx.deniedPaths entry into an NGINX map regex.
A path starting with "~" is a regex and is taken verbatim (an optional "*"
modifier and surrounding whitespace are normalized into the map's "~*" form).
Anything else is a directory: metacharacters are escaped and the match is
anchored to the directory, so /a/b matches /a/b and /a/b/... but not /a/bc.
*/}}
{{- define "wordpress.nginx.deniedPathRegex" -}}
{{- $p := trim .path -}}
{{- if hasPrefix "~" $p -}}
{{- $p = trimPrefix "~" $p | trimPrefix "*" | trim -}}
{{- printf "~*%s" $p -}}
{{- else -}}
{{- printf "~*^%s(/|$)" (regexQuoteMeta (trimSuffix "/" $p)) -}}
{{- end -}}
{{- end -}}

{{/*
Translate a deniedPaths action into the HTTP status NGINX answers with.
*/}}
{{- define "wordpress.nginx.deniedPathStatus" -}}
{{- if eq .action "honeypot" -}}418{{- else -}}403{{- end -}}
{{- end -}}

{{/*
Return true when a cache password is available to hand to the cache plugin.
The internal Dragonfly always has one (it is generated when not provided and
the server starts with --requirepass); an external cache only has one when
configured.
*/}}
{{- define "wordpress.cacheHasPassword" -}}
{{- if .Values.memcached.enabled -}}
{{- true -}}
{{- else if or .Values.externalCache.password .Values.externalCache.existingSecret -}}
{{- true -}}
{{- end -}}
{{- end -}}

{{/*
Return the name of the secret holding the cache password
*/}}
{{- define "wordpress.cacheSecretName" -}}
{{- if .Values.memcached.enabled -}}
    {{- if .Values.memcached.existingSecret -}}
        {{- printf "%s" (tpl .Values.memcached.existingSecret $) -}}
    {{- else -}}
        {{- printf "%s" (include "common.names.fullname" .) -}}
    {{- end -}}
{{- else -}}
    {{- if .Values.externalCache.existingSecret -}}
        {{- printf "%s" (tpl .Values.externalCache.existingSecret $) -}}
    {{- else -}}
        {{- printf "%s" (include "common.names.fullname" .) -}}
    {{- end -}}
{{- end -}}
{{- end -}}

{{/*
Return the secret key holding the cache password
*/}}
{{- define "wordpress.cacheSecretPasswordKey" -}}
{{- if and (not .Values.memcached.enabled) .Values.externalCache.existingSecret -}}
    {{- printf "%s" .Values.externalCache.existingSecretPasswordKey -}}
{{- else -}}
    {{- printf "cache-password" -}}
{{- end -}}
{{- end -}}

{{/*
Return the WordPress Secret Name
*/}}
{{- define "wordpress.secretName" -}}
{{- if .Values.existingSecret }}
    {{- printf "%s" .Values.existingSecret -}}
{{- else -}}
    {{- printf "%s" (include "common.names.fullname" .) -}}
{{- end -}}
{{- end -}}

{{/*
Return the SMTP Secret Name
*/}}
{{- define "wordpress.smtpSecretName" -}}
{{- if .Values.smtpExistingSecret }}
    {{- printf "%s" .Values.smtpExistingSecret -}}
{{- else -}}
    {{- printf "%s" (include "common.names.fullname" .) -}}
{{- end -}}
{{- end -}}

{{/*
Return the proper wordpress-idx image name.
The tag is the chart version: a release builds the sidecar's image from the
wordpress-idx submodule, together with the chart, and tags both with it.
*/}}
{{- define "wordpress.idx.image" -}}
{{- $imageRoot := merge (dict "tag" .Chart.Version) .Values.idx.image -}}
{{- include "common.images.image" (dict "imageRoot" $imageRoot "global" .Values.global) -}}
{{- end -}}

{{/*
Return the idx reindex API key secret name
*/}}
{{- define "wordpress.idx.reindexApiKeySecretName" -}}
{{- if .Values.idx.existingReindexApiKeySecret -}}
    {{- printf "%s" .Values.idx.existingReindexApiKeySecret -}}
{{- else -}}
    {{- printf "%s-idx" (include "common.names.fullname" .) -}}
{{- end -}}
{{- end -}}

{{/*
Validate ingress.ingressClassName when redirect is enabled. Must be one
of: nginx, nginx-traefik, traefik. Empty fails.

Class semantics for the REDIRECT:
  - nginx:
      Renders kind:Ingress with the `permanent-redirect` annotation.
      Served by rke2-ingress-nginx, drops the request path
      (nginx-ingress limitation, no path-preservation mechanism).
  - nginx-traefik, traefik:
      Both presume Traefik is present. The redirect is rendered as
      kind:Middleware (RedirectRegex with capture group) +
      kind:IngressRoute (uses ingressClassName: traefik, independent of
      the primary's class) + optional kind:Certificate. Path preserved.

      Pick nginx-traefik over traefik when the PRIMARY ingress needs the
      bridge provider to translate nginx-style annotations during
      migration; the redirect is identical between the two.

Usage: {{ include "wordpress.ingress.validateClass" . }}
*/}}
{{- define "wordpress.ingress.validateClass" -}}
{{- $allowed := list "nginx" "nginx-traefik" "traefik" -}}
{{- $cls := .Values.ingress.ingressClassName | default "" -}}
{{- if not (has $cls $allowed) -}}
{{- fail (printf "ingress.ingressClassName is required when redirect.enabled and must be one of %v; got %q" $allowed $cls) -}}
{{- end -}}
{{- end -}}

{{/*
Merged annotation map for the redirect Ingress (ingressClassName=nginx
path only): commonAnnotations + auto-injected permanent-redirect +
redirect.annotations. The IngressRoute path doesn't use annotations.
Usage: {{ include "wordpress.ingress.redirectAnnotations" . }}
*/}}
{{- define "wordpress.ingress.redirectAnnotations" -}}
{{- $base := default (dict) .Values.commonAnnotations -}}
{{- $auto := dict "nginx.ingress.kubernetes.io/permanent-redirect" .Values.redirect.targetUrl -}}
{{- $extra := default (dict) .Values.redirect.annotations -}}
{{- mergeOverwrite (deepCopy $base) $auto $extra | toYaml -}}
{{- end -}}

{{/*
Name of the redirect Middleware (traefik path). Used by both the
Middleware itself and the IngressRoute's middlewares reference.
Usage: {{ include "wordpress.redirect.middlewareName" . }}
*/}}
{{- define "wordpress.redirect.middlewareName" -}}
{{- printf "%s-redirect-preserve-path" (include "common.names.fullname" .) -}}
{{- end -}}

{{/*
Merged annotation map for the chart-emitted redirect resources on the
TRAEFIK path (Middleware, IngressRoute, Certificate): commonAnnotations
+ redirect.annotations. Mirrors the convention that every chart-emitted
resource carries top-level commonAnnotations, plus the redirect-specific
annotation overrides. No auto-injected nginx permanent-redirect on this
path (that's nginx-only, handled separately by redirectAnnotations).
Usage: {{ include "wordpress.redirect.traefikAnnotations" . }}
*/}}
{{- define "wordpress.redirect.traefikAnnotations" -}}
{{- $base := default (dict) .Values.commonAnnotations -}}
{{- $extra := default (dict) .Values.redirect.annotations -}}
{{- mergeOverwrite (deepCopy $base) $extra | toYaml -}}
{{- end -}}

{{/*
Returns the cluster-issuer name from redirect.annotations, or empty
string. Used to decide whether to emit a Certificate CR for the redirect
(traefik path). cert-manager's ingress-shim doesn't watch IngressRoute,
so for the traefik form we have to emit a standalone Certificate to get
a cert-manager-issued cert.
Usage: {{ include "wordpress.redirect.clusterIssuer" . }}
*/}}
{{- define "wordpress.redirect.clusterIssuer" -}}
{{- index (default (dict) .Values.redirect.annotations) "cert-manager.io/cluster-issuer" | default "" -}}
{{- end -}}

{{/*
Compile all warnings into a single message.
*/}}
{{- define "wordpress.validateValues" -}}
{{- $messages := list -}}
{{- $messages := append $messages (include "wordpress.validateValues.configuration" .) -}}
{{- $messages := append $messages (include "wordpress.validateValues.database" .) -}}
{{- $messages := append $messages (include "wordpress.validateValues.cache" .) -}}
{{- $messages := append $messages (include "wordpress.validateValues.phpExecutionAllowlist" .) -}}
{{- $messages := append $messages (include "wordpress.validateValues.fim" .) -}}
{{- $messages := append $messages (include "wordpress.validateValues.probes" .) -}}
{{- $messages := append $messages (include "wordpress.validateValues.securityContext" .) -}}
{{- $messages := without $messages "" -}}
{{- $message := join "\n" $messages -}}
{{- if $message -}}
{{-   printf "\nVALUES VALIDATION:\n%s" $message | fail -}}
{{- end -}}
{{- end -}}

{{/*
Validate values of WordPress - Custom wp-config.php
*/}}
{{- define "wordpress.validateValues.configuration" -}}
{{- if and (or .Values.wordpressConfiguration .Values.existingWordPressConfigurationSecret) (not .Values.wordpressSkipInstall) -}}
wordpress: wordpressConfiguration
    You are trying to use a wp-config.php file. This setup is only supported
    when skipping wizard installation (--set wordpressSkipInstall=true).
{{- end -}}
{{- end -}}

{{/*
Validate values of WordPress - the probes of the WordPress container.
The image serves HTTP only, so the container has no port named "https"
and nothing listens on 443, unless extraContainerPorts declares such a
port or a sidecar serves the number. A probe that asks that port, by name
or by number, or asks the HTTP port for TLS, never succeeds, and the pods
of the upgrade would not get ready. Up to 7.1.410 the default readiness and startup probes followed
wordpressScheme, so a values file that copied them can still say so.
The probes are read as the Deployment renders them. One that names a host
asks another address than the pod and keeps its port number and scheme; a
port name is looked up in the container all the same.
*/}}
{{- define "wordpress.validateValues.probes" -}}
{{- if not .Values.diagnosticMode.enabled -}}
{{- $httpPort := toString .Values.containerPorts.http -}}
{{- /* Names and numbers of the ports the release declares itself. */ -}}
{{- $declared := list $httpPort -}}
{{- range (include "wordpress.renderedList" (dict "value" .Values.extraContainerPorts "context" $) | fromYaml).items -}}
{{- if kindIs "map" . -}}
{{- $declared = concat $declared (list (toString .name) (toString .containerPort)) -}}
{{- end -}}
{{- end -}}
{{- /* A sidecar shares the pod's address: its ports count by their number. */ -}}
{{- range (include "wordpress.renderedList" (dict "value" .Values.sidecars "context" $) | fromYaml).items -}}
{{- if and (kindIs "map" .) (kindIs "slice" .ports) -}}
{{- range .ports -}}
{{- if kindIs "map" . -}}
{{- $declared = append $declared (toString .containerPort) -}}
{{- end -}}
{{- end -}}
{{- end -}}
{{- end -}}
{{- $probes := dict -}}
{{- if .Values.customLivenessProbe -}}
{{- $_ := set $probes "customLivenessProbe" (include "common.tplvalues.render" (dict "value" .Values.customLivenessProbe "context" $) | fromYaml) -}}
{{- else if .Values.livenessProbe.enabled -}}
{{- $_ := set $probes "livenessProbe" (include "common.tplvalues.render" (dict "value" (omit .Values.livenessProbe "enabled") "context" $) | fromYaml) -}}
{{- end -}}
{{- if .Values.customReadinessProbe -}}
{{- $_ := set $probes "customReadinessProbe" (include "common.tplvalues.render" (dict "value" .Values.customReadinessProbe "context" $) | fromYaml) -}}
{{- else if .Values.readinessProbe.enabled -}}
{{- $_ := set $probes "readinessProbe" (include "common.tplvalues.render" (dict "value" (omit .Values.readinessProbe "enabled") "context" $) | fromYaml) -}}
{{- end -}}
{{- if .Values.customStartupProbe -}}
{{- $_ := set $probes "customStartupProbe" (include "common.tplvalues.render" (dict "value" .Values.customStartupProbe "context" $) | fromYaml) -}}
{{- else if .Values.startupProbe.enabled -}}
{{- $_ := set $probes "startupProbe" (include "common.tplvalues.render" (dict "value" (omit .Values.startupProbe "enabled") "context" $) | fromYaml) -}}
{{- end -}}
{{- range $value, $probe := $probes -}}
{{- range $handler := list "httpGet" "tcpSocket" "grpc" -}}
{{- $target := index $probe $handler -}}
{{- if kindIs "map" $target -}}
{{- $port := toString $target.port -}}
{{- /*
A port name is looked up among the container's ports, whatever host the
probe asks. A port number and the scheme say something about the pod only
when the probe asks the pod, so a probe with a host of its own keeps them.
*/ -}}
{{- $gone := and (eq $port "https") (not (has $port $declared)) -}}
{{- if not $target.host -}}
{{- $gone = or $gone (and (eq $port "443") (not (has $port $declared))) -}}
{{- end -}}
{{- if $gone }}
wordpress: {{ $value }}
    The probe asks the port {{ $port | quote }}, where the container no longer
    listens: the image serves HTTP only, TLS ends at the Ingress. Ask the
    port "http" with the scheme HTTP, as the chart's default probes do.
{{- else if and (not $target.host) (eq (upper (toString $target.scheme)) "HTTPS") (or (eq $port "http") (eq $port $httpPort)) }}
wordpress: {{ $value }}
    The probe asks the HTTP port with the scheme HTTPS: the image serves
    HTTP only, TLS ends at the Ingress. Use the scheme HTTP, as the chart's
    default probes do.
{{- end -}}
{{- end -}}
{{- end -}}
{{- end -}}
{{- end -}}
{{- end -}}

{{/*
"true" when the release asks for a WordPress container that does not run as
root: containerSecurityContext is enabled and names another user than 0.
Empty otherwise, also for a user the platform picks (OpenShift, with
global.compatibility.openshift.adaptSecurityContext): the chart does not
know that user, and the init container finds out by asking.
*/}}
{{- define "wordpress.runsWithoutRoot" -}}
{{- if and .Values.containerSecurityContext.enabled (ne (toString .Values.containerSecurityContext.runAsUser) "0") (ne (toString .Values.containerSecurityContext.runAsUser) "<nil>") -}}
true
{{- end -}}
{{- end -}}

{{/*
Validate values of WordPress - a container security context without root

The image runs as root by default and, since shinsenter/php 7.0.0, as any
other user that has group 0: the start writes its settings as that user, to
paths the image leaves writable for group 0. Two settings next to such a
user give a container that stops while it starts, so they fail here, where
the message can say why:

- another group than 0: the entrypoint cannot write its settings and ends;
- all capabilities dropped while privilege escalation is allowed:
  s6-overlay's setuid helper then takes /run over as root and fails for
  want of CAP_CHOWN. With allowPrivilegeEscalation false the helper is not
  root and leaves /run as the image has it, writable for group 0.
*/}}
{{- define "wordpress.validateValues.securityContext" -}}
{{- if include "wordpress.runsWithoutRoot" . -}}
{{- $context := .Values.containerSecurityContext -}}
{{- if ne (toString $context.runAsGroup) "0" }}
wordpress: containerSecurityContext.runAsGroup
    The container runs as the user {{ $context.runAsUser }}, not as root. The
    image then needs group 0 to write its settings while it starts: set
    containerSecurityContext.runAsGroup to 0.
{{- end -}}
{{- $drop := list -}}
{{- if and (kindIs "map" $context.capabilities) (kindIs "slice" $context.capabilities.drop) -}}
{{- range $context.capabilities.drop -}}
{{- $drop = append $drop (upper (toString .)) -}}
{{- end -}}
{{- end -}}
{{- if and (or (has "ALL" $drop) (has "CHOWN" $drop)) (ne (toString $context.allowPrivilegeEscalation) "false") }}
wordpress: containerSecurityContext.allowPrivilegeEscalation
    The container runs as the user {{ $context.runAsUser }} without the
    capability CHOWN. It starts that way only with
    containerSecurityContext.allowPrivilegeEscalation set to false.
{{- end -}}
{{- end -}}
{{- end -}}

{{/*
The values of the HTTPS port that a release still sets, one per line. The
chart has no defaults for them any more, so a key that is there was set by
the release. They have no effect; the notes after an install name them.
*/}}
{{- define "wordpress.removedHttpsValues" -}}
{{- if and (kindIs "map" .Values.containerPorts) (hasKey .Values.containerPorts "https") }}
containerPorts.https
{{- end -}}
{{- if kindIs "map" .Values.service -}}
{{- if and (kindIs "map" .Values.service.ports) (hasKey .Values.service.ports "https") }}
service.ports.https
{{- end -}}
{{- if hasKey .Values.service "httpsTargetPort" }}
service.httpsTargetPort
{{- end -}}
{{- if and (kindIs "map" .Values.service.nodePorts) (hasKey .Values.service.nodePorts "https") }}
service.nodePorts.https
{{- end -}}
{{- end -}}
{{- end -}}

{{/* Validate values of WordPress - PHP execution allowlist */}}
{{- define "wordpress.validateValues.phpExecutionAllowlist" -}}
{{- if not (has .Values.phpExecutionAllowlist.mode (list "enforce" "report" "off")) -}}
wordpress: phpExecutionAllowlist.mode
    Invalid value {{ .Values.phpExecutionAllowlist.mode | quote }}.
    Allowed values are: enforce, report, off.
{{- end -}}
{{- end -}}

{{/* Validate values of WordPress - Database */}}
{{- define "wordpress.validateValues.database" -}}
{{- if and (not .Values.mariadb.enabled) (or (empty .Values.externalDatabase.host) (empty .Values.externalDatabase.port) (empty .Values.externalDatabase.database)) -}}
wordpress: database
   You disabled the MariaDB installation but you did not provide the required parameters
   to use an external database. To use an external database, please ensure you provide
   (at least) the following values:

       externalDatabase.host=DB_SERVER_HOST
       externalDatabase.database=DB_NAME
       externalDatabase.port=DB_SERVER_PORT
{{- end -}}
{{- end -}}

{{/* Validate values of WordPress - Cache */}}
{{- define "wordpress.validateValues.cache" -}}
{{- if and .Values.wordpressConfigureCache (not .Values.memcached.enabled) (or (empty .Values.externalCache.host) (empty .Values.externalCache.port)) -}}
wordpress: cache
   You enabled cache via W3 Total Cache but you did not enable the internal cache server
   nor did you provide the required parameters to use an external cache server.
   Please enable the internal cache (--set memcached.enabled=true) or
   provide the external cache server values:

       externalCache.host=CACHE_SERVER_HOST
       externalCache.port=CACHE_SERVER_PORT
{{- end -}}
{{- end -}}

{{/*
Security context of the search sidecar

The values give the sidecar's own context. Where the WordPress container runs
without root, the init container cannot hand the index directory to the
sidecar's user: it leaves the directory writable for group 0, and the sidecar
keeps its user and gets that group here, also when its own context is off.
*/}}
{{- define "wordpress.idx.securityContext" -}}
{{- $withoutRoot := include "wordpress.runsWithoutRoot" . -}}
{{- if .Values.idx.containerSecurityContext.enabled -}}
{{- $secContext := deepCopy .Values.idx.containerSecurityContext -}}
{{- if $withoutRoot -}}
{{- $_ := set $secContext "runAsGroup" 0 -}}
{{- end -}}
securityContext: {{- include "common.compatibility.renderSecurityContext" (dict "secContext" $secContext "context" $) | nindent 2 }}
{{- else if $withoutRoot -}}
securityContext:
  runAsGroup: 0
{{- end -}}
{{- end -}}
