# WordPress-NGINX Helm Chart

<!-- #region intro -->

A production-ready Helm chart for deploying WordPress with NGINX on Kubernetes. Developed by [IO ANALYTICA](https://ioanalytica.com).

<!-- #endregion intro -->

## Features

<!-- #region features -->

- **NGINX** as web server (instead of Apache) with PHP-FPM
- **Internal or external MariaDB** database
- **Internal Dragonfly** cache server (speaks the Redis and the Memcached protocol) or external cache
- **W3 Total Cache** auto-configuration for object and database caching
- **Full-text search sidecar** ([wordpress-idx](https://github.com/ioanalytica/wordpress-idx)) with FlexSearch-based API
- **Prometheus metrics** via NGINX exporter sidecar
- **Horizontal Pod Autoscaling** with CPU/memory targets
- **Network Policies** for pod-level firewall rules
- **Dual Ingress** support (primary + secondary for wp-admin restrictions)
- **Resource presets** (nano through 2xlarge) for quick sizing

<!-- #endregion features -->

## Prerequisites

<!-- #region prerequisites -->

- Kubernetes 1.19+
- Helm 3.8+ (OCI registry support)
- PV provisioner support in the underlying infrastructure (if persistence is enabled)

<!-- #endregion prerequisites -->

## Quick Start

<!-- #region install -->

The chart is published to an OCI registry. Helm installs from it directly; there is no `helm repo add` step:

```bash
helm install my-wordpress oci://ghcr.io/ioanalytica/charts/wordpress-nginx
```

Or install from local source. The `common` subchart is not checked in, so fetch it first:

```bash
helm dependency build ./chart
helm install my-wordpress ./chart
```

<!-- #endregion install -->

### Chart versions

<!-- #region chart-versions -->

The chart version names the WordPress release the chart ships and the chart's build on that release, and it is also the image tag. For WordPress `x.y.z` and build `N`, the version is `x.y.P` with `P = z * 100 + N`; `appVersion` is the plain WordPress version.

| WordPress | Build | Chart version |
|---|---|---|
| 7.1.4 | 8 | `7.1.408` |
| 7.1.5 | 0 | `7.1.500` |
| 7.1.5 | 1 | `7.1.501` |
| 7.2.0 | 0 | `7.2.0` |
| 7.2.0 | 1 | `7.2.1` |
| 7.2.1 | 0 | `7.2.100` |

- The last two digits are the build number, everything before them is the WordPress patch release. A new build ships chart or image changes on the same WordPress release, a rebuilt image with current packages included.
- SemVer allows no leading zeros, so on a `.0` WordPress release the patch component is the build number alone: `7.2.1` is build 1 on WordPress 7.2.0, and WordPress 7.2.1 starts at `7.2.100`. When in doubt, `appVersion` tells them apart.
- Every version is a stable SemVer version. `helm install` without `--version` installs the newest one, and ranges work as usual: `7.1.x` follows the builds and patch releases of WordPress 7.1. For production, pin an exact version:

  ```bash
  helm install my-wordpress oci://ghcr.io/ioanalytica/charts/wordpress-nginx --version 7.1.408
  ```

Versions up to `7.1.4-7` had the form `x.y.z-N`, which SemVer reads as a pre-release; see [To 7.1.408](#to-71408). They remain available, and every version of the current scheme sorts above them.

The available versions are listed in the [CHANGELOG](CHANGELOG.md).

<!-- #endregion chart-versions -->

## Configuration

### WordPress Settings

<!-- #region wordpress-settings -->

| Parameter | Description | Default |
|-----------|-------------|---------|
| `wordpressUsername` | WordPress admin username | `user` |
| `wordpressPassword` | WordPress admin password | random |
| `wordpressEmail` | WordPress admin email | `user@example.com` |
| `wordpressBlogName` | Blog name | `User's Blog!` |
| `wordpressScheme` | URL scheme (`http`/`https`) | `http` |
| `wordpressExtraConfigContent` | PHP statements the generated `wp-config.php` evaluates, for constants of your own | `""` |
| `wordpressConfigureCache` | Auto-configure W3 Total Cache | `false` |
| `wordpressCacheInstanceId` | W3 Total Cache instance id (cache key prefix) | derived from namespace and release |
| `wordpressPreinstallPlugins` | Plugins installed and activated on every start, see [Preinstalled plugins](#preinstalled-plugins) | `two-factor` |

WordPress is installed by the image, not by a value: on every start it checks
the database, creates the site with the settings above where there is none,
and leaves an existing one as it is.

<!-- #endregion wordpress-settings -->

### Database (MariaDB)

<!-- #region database -->

The chart can deploy an internal MariaDB instance or connect to an external database.

#### Internal Database (default)

```yaml
mariadb:
  enabled: true
  image: "mariadb:12.3.3-noble"
  auth:
    rootPassword: "secretroot"
    database: wordpress
    username: wp_user
    password: "secretpass"
  primary:
    persistence:
      enabled: true
      size: 8Gi
    resources: {}
```

#### External Database

```yaml
mariadb:
  enabled: false

externalDatabase:
  host: db.example.com
  port: 3306
  user: wp_user
  password: "secretpass"
  database: wordpress
```

#### The first start waits for the database

WordPress installs itself when its container first starts, and that needs the
database. If the database does not answer yet, the container asks again
before it goes on, and its log says so:

```text
Waiting for the database (30 s of at most 300 s) …
```

It is WordPress's own configuration that is asked, so the wait holds for the
bundled MariaDB, for `externalDatabase.*`, for a `wp-config.php` of your own
and for a database proxy in a sidecar alike. The limit is
`WORDPRESS_DB_WAIT_TIMEOUT` seconds (300; `0` does not wait), set through
`extraEnvVars`; a single try takes up to five seconds beyond it. With the default liveness probe the kubelet starts the
container again before the limit, so a database that stays away shows in the
pod's restarts. Past the limit the start goes on as it did before; a new
installation is then made at the container's next start.

#### The start upgrades the WordPress database

A new WordPress series changes the database, and WordPress offers that step
only to an administrator in wp-admin. The container does it when it starts
(`wp core update-db`): the first pod on a new WordPress series upgrades the
database, and its log names the versions. A database that is current is left
alone, so every later start and every further replica does nothing. After an
upgrade the object cache is emptied, and the caches of W3 Total Cache where
it is active.

A failed upgrade does not stop the start: the log names it, wp-admin offers
the upgrade, and the next start tries again. An upgrade that does not come to
an end is stopped after `WORDPRESS_DB_UPDATE_TIMEOUT` seconds (120; `0` sets
no limit), set through `extraEnvVars`, and counts as failed; emptying the
caches afterwards takes 45 seconds at most. The upgrade runs before the web
server starts. With a database that answers when the container starts, both
limits end before the default liveness probe gives up on the container, 220
seconds after its start at the earliest. The wait for a database that does
not answer yet comes first and uses the same time: after a long wait the
kubelet can restart the container during the upgrade or while the caches are
emptied. An upgrade it interrupts is run again at the next start. If it
interrupts the emptying of the caches, the next start finds the database
current and empties nothing: empty the caches by hand then (`wp cache flush`,
and `wp total-cache flush all` with W3 Total Cache). Where a large database
needs longer, raise the limit and give the probes that time as well, with
`livenessProbe.initialDelaySeconds` or a `startupProbe`.

<!-- #endregion database -->

### Cache (Dragonfly)

<!-- #region cache -->

The chart can deploy an internal [Dragonfly](https://www.dragonflydb.io/) instance, which speaks the Redis and the Memcached protocol, or connect to an external cache server.

> **`wordpressConfigureCache` configures, it does not install.** Since
> 7.1.0-9 the cache configuration script only runs when W3 Total Cache is
> the **active** caching plugin; on sites running a different caching
> plugin it logs and exits, touching nothing — activating a second page
> cache would fight over the `advanced-cache.php`/`object-cache.php`
> drop-ins. To install and activate W3TC declaratively, list it in
> `wordpressPreinstallPlugins`.

> **HTTP compression stays with NGINX.** The image compresses with gzip and
> Brotli. W3 Total Cache, with its own compression on, writes `gzip on;`
> into its NGINX rules, and NGINX does not start with the directive given
> twice. The cache configuration script therefore switches the plugin's
> compression off on every start. A site that runs W3 Total Cache without
> `wordpressConfigureCache` switches it off under Performance > Browser
> Cache.

> **Every release gets its own cache key space.** W3 Total Cache prefixes
> its keys with an instance id it stores in wp-content, so a site copied
> from another one would share keys with its original on the same cache
> server. Since 7.1.4-5 the configuration script sets the id on every
> start, derived from namespace and release name;
> `wordpressCacheInstanceId` sets it explicitly.

#### Internal Cache

```yaml
memcached:
  enabled: true
  image: "docker.dragonflydb.io/dragonflydb/dragonfly:v2.0.0"
  password: "cachepass"
  persistence:
    enabled: true
    size: 1Gi

wordpressConfigureCache: true
externalCache:
  type: redis  # or memcached - determines which protocol to use
```

`externalCache.type` chooses the protocol WordPress uses, and with it what the
internal server listens on:

| `externalCache.type` | WordPress connects to | The server listens on | Password |
|---|---|---|---|
| `redis` | port 6379, with the password | 6379 | `memcached.password`, generated where it is empty |
| `memcached` (default) | port 11211 | 6379 and 11211 | on 6379 only: Dragonfly has none on the Memcached protocol |

With `networkPolicy.enabled`, the default, a NetworkPolicy admits the
release's WordPress pods to the server and no other pod, on either port. It
needs a network plugin that enforces NetworkPolicies; where yours does not,
or where the policy is off, take `redis`. A client of your own reaches the
server by a NetworkPolicy of its own that selects the cache pods
(`app.kubernetes.io/name: <chart name>-cache`): policies add up.

#### External Cache

```yaml
memcached:
  enabled: false

externalCache:
  type: redis        # or memcached
  host: redis.example.com
  port: 6379

wordpressConfigureCache: true
```

#### Cache authentication

The bundled Dragonfly always starts with `--requirepass`, and its password is
handed to the cache plugin automatically — nothing to configure.

An external cache needs the password spelled out. Redis with `requirepass`
fails every cache operation without it:

```yaml
externalCache:
  type: redis
  host: redis.example.com
  port: 6379
  password: ""                       # or:
  existingSecret: ""                 # name of a secret you manage
  existingSecretPasswordKey: cache-password
```

The password reaches the plugin through an environment variable sourced from a
Secret. It is deliberately never templated into the post-init ConfigMap: a
ConfigMap is readable by anyone with read access to ConfigMaps in the
namespace, and a password there is a disclosure that does not look like one in
a diff. The chart's template test enforces this with a sentinel value.

#### Page cache and `WP_CACHE`

WordPress only loads the page cache drop-in `wp-content/advanced-cache.php`
when the `WP_CACHE` constant is true. Without it, every page cache plugin —
W3 Total Cache, WP Rocket, LiteSpeed Cache — installs its drop-in and then
silently never uses it.

Those plugins normally write the constant into `wp-config.php` themselves.
That does not hold here: the init container writes `wp-config.php` anew for
every pod, so a plugin-written constant is gone with the next pod (a rollout,
or a pod that is rescheduled or deleted), and the page cache quietly stops
working until someone touches the plugin's settings again. The chart
therefore owns the constant:

```yaml
wordpressWpCache: true     # null (default) follows wordpressConfigureCache
```

Leave it unset when using the bundled `wordpressConfigureCache` integration —
it follows along. Set it explicitly when running a different page cache plugin
without that integration, or to force page caching off regardless.

Note the same regeneration applies to any other constant a plugin writes into
`wp-config.php`. If you depend on one, put it in `wordpressExtraConfigContent`
rather than relying on the plugin's edit to persist. Released chart versions
up to 7.1.408 do not read that value; there, set the environment variable
`WORDPRESS_CONFIG_EXTRA` through `extraEnvVars`.

<!-- #endregion cache -->

### Preinstalled plugins

<!-- #region plugins -->

`wordpressPreinstallPlugins` declares plugins the pod installs, activates
and sets to auto-update. The default preinstalls
[two-factor](https://wordpress.org/plugins/two-factor/): given the constant
credential-stuffing against WordPress accounts, every site should at least
have two-factor authentication *available*.

```yaml
wordpressPreinstallPlugins:
  - name: two-factor      # wordpress.org slug
    activate: true        # default
    autoUpdate: true      # default
```

Semantics worth knowing:

* The script runs in the image's application hook on **every container
  start** and is idempotent: it installs only what is missing and
  activates only what is inactive. An existing installation therefore
  picks the plugin up on the first rollout after upgrading the chart — no
  manual step per site.
* Activating `two-factor` makes 2FA **available** per user (profile
  settings); it does not enforce it. Enforcement (e.g. for
  administrators) is a deliberate second step via the plugin's
  `two_factor_*` filters in an mu-plugin, not something a chart default
  should impose silently.
* The install downloads from wordpress.org, so the pod needs egress to
  `downloads.wordpress.org`/`api.wordpress.org` (the same egress WordPress
  auto-updates need anyway). Without it the step logs a warning and the
  pod starts normally.
* Set `wordpressPreinstallPlugins: []` to disable.

<!-- #endregion plugins -->

### PHP Execution Allowlist

<!-- #region php-execution-allowlist -->

Since **7.1.0-2** NGINX only executes PHP for known WordPress entry points:
`index.php`, `wp-login.php`, `wp-cron.php`, `wp-comments-post.php`,
`wp-signup.php`, `wp-activate.php`, `wp-admin/*.php` and the chart's
`healthz.php` probe. Any other `.php` request — most importantly PHP files
written to `wp-content/uploads` — is answered with **403**.

Plugins and themes are not affected: their code is `include()`d by WordPress
and reached through the entry points above (front controller, `admin-ajax.php`,
REST API, cron). Only legacy plugins that expose their own direct-access `.php`
endpoints (typically files that bootstrap `wp-load.php` themselves) need an
explicit allow entry:

```yaml
phpExecutionAllowlist:
  mode: enforce            # enforce | report | off
  extraAllowedPaths:
    - '~*^/wp-content/plugins/myplugin/callback\.php$'
```

| Parameter | Description | Default |
|-----------|-------------|---------|
| `phpExecutionAllowlist.mode` | `enforce` blocks non-allowlisted PHP requests with 403, `report` only logs them, `off` disables the allowlist | `enforce` |
| `phpExecutionAllowlist.extraAllowedPaths` | Additional NGINX map regex patterns allowed to execute PHP | `[]` |

To validate an existing installation before enforcing, set `mode: report` and
watch the container logs for `[php-allowlist]` lines: each one shows a request
that `enforce` would have blocked. If nothing legitimate shows up after a
representative period, switch back to `enforce` (the default). To find plugins
that may need an allow entry up front:

```bash
grep -rl "wp-load\.php" wp-content/plugins/ --include="*.php"
```

<!-- #endregion php-execution-allowlist -->

### REST API and Author Enumeration Hardening

<!-- #region rest-api-hardening -->

**Opt-in, off by default.** Read the limitations below before enabling it.

When enabled, NGINX answers **403** for anonymous requests that reveal the
site's login names:

- the `wp/v2/users` REST route, as `/wp-json/wp/v2/users` and as the
  `/?rest_route=/wp/v2/users` fallback that works with pretty permalinks off
- the author archive addressed by numeric id, `/?author=1`, which redirects to
  `/author/<login>/` and thereby maps an id to a name

Matching runs on the normalized path, so percent-encoding, duplicate slashes and
`.` segments do not get around it. Requests carrying a WordPress session cookie
are exempt — without that, the block editor's author selector and the author
filter in the wp-admin posts list would break, since both request these URLs
from a logged-in browser. The pretty `/author/<slug>/` archive and ordinary REST
author filters such as `/wp-json/wp/v2/posts?author=1` stay reachable.

```yaml
restApiHardening:
  mode: enforce            # off (default) | enforce | report
  extraDeniedPaths:
    - '~*^/wp-json/wp/v2/comments(/|\?)'
```

| Parameter | Description | Default |
|-----------|-------------|---------|
| `restApiHardening.mode` | `off` leaves every route reachable, `enforce` answers denied requests from anonymous callers with 403, `report` only logs them | `off` |
| `restApiHardening.extraDeniedPaths` | Additional NGINX map regex patterns to deny, matched against `"$uri?rest_route=$arg_rest_route&author=$arg_author"` | `[]` |

#### What this does not do

It does not reliably prevent username disclosure, which is why it is not a
default.

The session cookie is checked for presence, not validated — NGINX cannot verify
a WordPress session — so sending a made-up `wordpress_logged_in_` cookie gets
past the check. Beyond that, the same login names remain reachable through the
pretty author archive and through the oEmbed endpoint, neither of which can be
blocked without removing a legitimate public feature.

What it reliably does is stop bulk automated enumeration: a scanner will report
no users found. Treat that as noise reduction, not as a boundary — and be aware
that the scanner's clean report is itself misleading.

#### The fix that actually holds

Author archives expose `user_nicename`, not `user_login`. These are separate
fields; WordPress merely derives the first from the second at registration,
which is why they usually match. Set them apart and no channel exposes a login
name at all — no proxy rules, nothing to bypass, nothing to break:

```bash
wp user update 1 --user_nicename=redaktion
```

The author archive URL changes with it, so on an indexed site this is an SEO
decision as much as a security one: set up redirects, or do it before launch.

To see what enabling the NGINX rules would refuse before turning them on, set
`mode: report` and watch the container logs:

```bash
kubectl logs deploy/<release>-wordpress-nginx | grep '\[rest-hardening\]'
```

<!-- #endregion rest-api-hardening -->

### Applying NGINX configuration changes

<!-- #region nginx-changes -->

`nginxCustomServerBlockAddition`, `phpExecutionAllowlist`,
`restApiHardening`, `nginx.deniedPaths` and `redirect.goneHosts` all render
into ConfigMaps that are mounted with `subPath`; the post-init scripts
(`wordpressPreinstallPlugins`, `wordpressConfigureCache`,
`customPostInitScripts`) are mounted the same way and carry their own
`checksum/postinit` annotation. Such a mount never receives ConfigMap updates — the
kubelet projects the file once when the container starts. Since **7.1.0-7** the
pod template carries a checksum annotation for each of them, so changing any of
these values rolls the pods automatically; leaving them unchanged keeps the
checksum stable and restarts nothing.

On 7.1.0-6 and earlier this did not happen: the ConfigMap was updated, the
Deployment spec stayed byte-identical, no rollout was triggered, and running
pods kept the previous configuration indefinitely. If you are on such a version
and a configuration change appears to have no effect, `kubectl rollout restart`
the deployment.

`nginxConfiguration` and `existingNginxConfigurationConfigMap` do not belong
to this list. The content of the first is rendered into a ConfigMap, the
second names a ConfigMap of your own; either becomes a pod volume that no
container mounts, so the image's `nginx.conf` stays in place. A ConfigMap
named in `existingNginxConfigurationConfigMap` has to exist all the same, or
the pod does not start. Additions to the server block go into
`nginxCustomServerBlockAddition`.

<!-- #endregion nginx-changes -->

### Denied Paths and `.htaccess`

<!-- #region denied-paths -->

`nginx.deniedPaths` declares directories or URL patterns NGINX refuses for
every caller. Rules render into a ConfigMap mounted at
`/etc/nginx/denied-paths.d/10-chart.conf` and are enforced in the rewrite
phase — before any `location` is chosen and before the PHP execution allowlist
answers. They are versioned with your values, not written onto the volume.

```yaml
nginx:
  deniedPaths:
    - path: /wp-content/uploads/dlm_uploads
      action: deny              # 403 (default)
      reason: Download Monitor - force downloads through the permission check
    - path: ~* ^/wp-content/plugins/retired-plugin/
      action: honeypot          # 418
      reason: plugin no longer installed here - only scanners ask for it
  htaccessPolicy: warn          # warn (default) | fail
```

| Parameter | Description | Default |
|-----------|-------------|---------|
| `nginx.deniedPaths[].path` | Directory path (prefix match on the directory — `/a/b` does not match `/a/bc`) or, starting with `~`, a verbatim NGINX regex | — |
| `nginx.deniedPaths[].action` | `deny` answers 403, `honeypot` answers 418 | `deny` |
| `nginx.deniedPaths[].reason` | Rendered as a comment above the rule | — |
| `nginx.htaccessPolicy` | `warn` logs `.htaccess` directories not covered by `deniedPaths`; `fail` refuses to start the pod while any is uncovered | `warn` |

Rendered, the example above becomes:

```nginx
# Download Monitor - force downloads through the permission check
"~*^/wp-content/uploads/dlm_uploads(/|$)" 403;

# plugin no longer installed here - only scanners ask for it
"~*^/wp-content/plugins/retired-plugin/" 418;
```

#### Why not a `location` in the per-site `nginx.conf`

The obvious rule — `location /wp-content/uploads/dlm_uploads { deny all; }` —
does not do what it looks like it does. A plain prefix location loses to any
matching regex location, and the image has one for static files covering
`zip|doc|xls|ppt|tar|…`. So that rule refuses a `.pdf` (not in the list) and
serves a `.zip` (in the list), which is precisely backwards for a download
plugin. It takes `location ^~` to win, and even that cannot produce a honeypot
status on a `.php` path, because the PHP allowlist has already answered 403 in
the rewrite phase. `deniedPaths` runs in that same phase, ahead of the
allowlist, and never enters location matching at all.

#### Why `honeypot`

A 418 is a deliberate signal, not an error. If your edge runs a CrowdSec
scenario that bans any source receiving a 418 (`http-teapot-ban` or similar),
a honeypot rule on a path that no visitor has a reason to request, such as
the directory of a plugin the site no longer has, makes probers ban
themselves, whatever throwaway IP they use next — no per-IP rules to
maintain. Without such a scenario, `honeypot` is just a more conspicuous
`deny`.

#### `.htaccess` files: the plugin thinks it is protected

Plugins that write a `.htaccess` into their directory assume Apache. NGINX
never reads the file, so whatever it was meant to do is not in effect, the
plugin reports nothing wrong, and nothing else does either. The init container
looks for such files under `wp-content` on every start and reports each one —
classified by content, because "an `.htaccess` means deny the directory" is
wrong often enough to do damage:

| class | what the file says | what the report does |
|-------|--------------------|----------------------|
| `deny` | `deny from all` / `Require all denied`, no exceptions | narrowed by what it denies (below); the only class that can block the start under `fail` |
| `partial` | deny plus `<Files>` allow exceptions (e.g. Contact Form 7's captcha directory, which must serve its images) | reports it; a directory deny would break the exception, so nothing is proposed — and if you list it anyway, the report warns |
| `allow` | `allow from all` / `Require all granted`, in particular for `.php` in an upload directory | flags it as **SUSPICIOUS**: that is not a protection but the usual companion of a webshell. NGINX ignores it; find out who wrote it and when |
| `other` | rewrites, headers, mime, `Options` | informational |
| plugin-managed | the directory already has a `location` or `rewrite` in the site's `/wordpress/nginx.conf` | reported as such, whatever the class — W3 Total Cache writes its NGINX rules there itself, and a `deniedPaths` entry would run first and override them |

```
Checking wp-content for .htaccess files …
  plugin-managed: /wp-content/plugins/w3-total-cache/pub/.htaccess - translated in the site's nginx.conf
  SUSPICIOUS:     /wp-content/uploads/2014/05/.htaccess (<Files .*>)
                  This file ALLOWS access - PHP or dotfiles - rather than denying it.
                  In an upload directory that is the usual companion of a webshell.
                  NGINX ignores it, but find out who wrote it and when.
  partial:        /wp-content/uploads/wpcf7_captcha/.htaccess (Order deny,allow) - deny with exceptions; not a candidate for deniedPaths
  UNCOVERED:      /wp-content/ai1wm-backups/.htaccess (deny from all)
    NGINX does not read this file; the directory is open. To close it:
      - path: /wp-content/ai1wm-backups
        action: deny
        reason: .htaccess found (deny from all)
```

With `htaccessPolicy: fail` the pod refuses to start while a `deny`-class
file is uncovered. That is the strict reading — a site should not come up
with a protection its plugin explicitly asked for silently missing — but it is
an opt-in: the `.htaccess` typically appears at runtime, on a plugin update,
and a start-time check only sees it on the next rollout, possibly weeks later.
Failing an unrelated deploy then protects nothing that was not already exposed.
Enable `fail` for new sites, quarantined sites, or where a compliance rule
demands it. `partial`, `allow` and `other` never block, because there is
nothing a `deniedPaths` entry could correctly add for them.

A `deny` is narrowed by what it actually denies, because proposing a directory
deny for every one of them breaks sites:

| the deny covers | example | what the report does |
|-----------------|---------|----------------------|
| the whole directory | `wflogs/`, `uploads/wp-statistics/` | proposes the directory |
| file extensions | `<Files *.php>` in `uploads/`; Wordfence's `<FilesMatch "\.php$">` in `lib/`, `views/`, `waf/`; `<FilesMatch "\.(php\|phtml)$">` | judged per extension. `php` is covered with `phpExecutionAllowlist.mode: enforce` — NGINX answers 403 for that PHP — unless an `extraAllowedPaths` entry lets a PHP file there run. Every other extension (`phtml`, `phps`, `phar`, `log`) NGINX serves as a plain file, so the report proposes a regex closing exactly those extensions — never the directory: for `uploads/` that would block every image |
| named files | `<Files debug.log>` | proposes one regex per name, covering the directory and its subdirectories — `<Files>` governs both |
| dotfiles | `<Files .ht*>`, `<FilesMatch "^\.">` | covered: NGINX denies dotfiles everywhere |

Any other pattern counts as a whole-directory deny, including a `<FilesMatch>`
that looks like a file name: `<FilesMatch "debug.log">` is an unanchored regex
in which `.` is any character, so it also guards `debug.log.1`. The report
proposes nothing narrower than it can state exactly. A plugin-managed
directory (above) stays plugin-managed whatever the deny covers.

Coverage tests paths against every `deniedPaths` entry in the form NGINX gets
it — a case-insensitive regex, plain paths included — with busybox `grep -iE`.
A directory (or an extension or name in it) counts as closed only when a new
file — in the directory and in a subdirectory, which an `.htaccess` governs too
— and every file it holds now are denied, so an entry that matches only the
directory URL, only the top level, or only some names, does not count. Busybox reads ERE, NGINX
PCRE; only entries in the subset both read alike count — one that does not
compile, or that uses `\d`, `\w`, `(?…)`, `{,n}` or a possessive quantifier,
covers nothing in the report, so its directory shows as uncovered rather than
being assumed closed. `extraAllowedPaths` errs the other way: when an entry cannot be read as NGINX
reads it, or lets PHP run in that directory — PHP that exists or PHP added
later — no PHP deny there is credited to the allowlist. The check matches file content,
never evaluates it; the first directive line goes into the log as data.

<!-- #endregion denied-paths -->

### Ingress

<!-- #region ingress -->

```yaml
ingress:
  enabled: true
  hostname: wordpress.example.com
  ingressClassName: nginx
  tls: true
  annotations:
    cert-manager.io/cluster-issuer: letsencrypt-prod
```

TLS ends at the Ingress. The pod serves the site over HTTP on the port
`http`: the image has no listener on port 443 and serves no certificate,
and the chart renders no HTTPS port on the container, the Service or the
NetworkPolicy. `wordpressScheme: https` sets the scheme of the URLs WordPress
writes; the probes ask the pod over HTTP whatever it says.

#### Supported `ingressClassName` values

Since **7.0.0-2** the chart renders correctly under all three values
relevant for the nginx → Traefik migration arc:

| Class | Served by | nginx-style annotations | Use when |
| --- | --- | --- | --- |
| `nginx` | `rke2-ingress-nginx` / upstream ingress-nginx | interpreted natively | legacy path, nginx-ingress is your only controller |
| `nginx-traefik` | Traefik `kubernetesIngressNGINX` bridge provider | **translated** on the fly (proxy-body-size, whitelist-source-range, auth-url, backend-protocol, cors-*, …) | transition — same `kind:Ingress` manifest, swap controllers without touching annotations |
| `traefik` | Traefik native `kubernetesIngress` provider | **silently ignored** | steady state — manage behaviour via `traefik.ingress.kubernetes.io/router.middlewares: …` annotations and Middleware CRDs |

The chart itself emits no `nginx.ingress.kubernetes.io/*` annotations
on the primary Ingress; everything in `ingress.annotations` and
top-level `commonAnnotations` is the user's responsibility. Under
`traefik` the user is expected to attach a middleware chain (e.g. body
size limit, IP allowlist, forward auth) via the standard Traefik
annotation rather than expecting the chart to translate.

A secondary ingress can be configured for `/wp-admin` with separate annotations (e.g., IP restrictions):

```yaml
secondaryIngress:
  enabled: true
  hostname: wordpress.example.com
  path: /wp-admin
  annotations:
    nginx.ingress.kubernetes.io/whitelist-source-range: "10.0.0.0/8"
```

#### Redirects (vanity / backup domains, www variants)

The `redirect:` block emits a permanent redirect from a list of source
hostnames to a single `targetUrl`. Works across all three supported
IngressClasses (`nginx`, `nginx-traefik`, `traefik`) — the chart picks
the right resource shape per class automatically (an Ingress with the
`permanent-redirect` annotation on `nginx`, a Middleware +
IngressRoute + optional Certificate on the Traefik variants).

Example: apex `example.com` is the primary site; `example.org`,
`example.net`, and the `www.` variants of each should all redirect to
`https://example.com`:

```yaml
ingress:
  enabled: true
  hostname: example.com
  ingressClassName: traefik   # or nginx-traefik / nginx
  tls: true
  annotations:
    cert-manager.io/cluster-issuer: letsencrypt-prod

redirect:
  enabled: true
  targetUrl: https://example.com
  annotations:
    cert-manager.io/cluster-issuer: letsencrypt-prod
  hosts:
    - example.org
    - example.net
    - www.example.org
    - www.example.net
  tls:
    - hosts:
        - example.org
        - example.net
        - www.example.org
        - www.example.net
      secretName: example-aliases-tls
```

**Path preservation differs by class**:

| Class | Resource emitted | Path-preserving? | Notes |
| --- | --- | --- | --- |
| `nginx` | `kind:Ingress` with `nginx.ingress.kubernetes.io/permanent-redirect` | **No** | Annotation issues a static-target 308; path is dropped. `https://www.example.org/foo?x=1` → `https://example.com/` |
| `nginx-traefik` | `kind:Middleware` (`redirectRegex` with capture group) + `kind:IngressRoute` (the IngressRoute itself sets `ingressClassName: traefik` regardless of the primary's class — only the chart's main Ingress goes through the bridge provider) | **Yes** | `https://www.example.org/foo?x=1` → `https://example.com/foo?x=1` |
| `traefik` | identical to `nginx-traefik` (the IngressRoute / Middleware shape is the same) | **Yes** | same as above |

When a cert-manager `cluster-issuer` annotation is set on the
`redirect:` block, the chart additionally emits a free-standing
`kind:Certificate` for the redirect hosts (cert-manager's ingress-shim
doesn't watch IngressRoute resources). The Certificate is owned only
by the Helm release — independent of any Ingress lifecycle, survives
chart upgrades.

> **Retired in 7.0.0-2**: the bitnami-compatible
> `nginx.ingress.kubernetes.io/from-to-www-redirect: "true"` annotation
> is no longer honoured. Use `redirect:` for the actual redirect
> (works on every class, supports arbitrary host lists, path-preserving
> on Traefik), and set `ingress.tlsWwwPrefix: true` separately when the
> primary cert should also cover the `www.` variant.

#### Retired domains (`redirect.goneHosts`)

`redirect.hosts` is for aliases: the content lives on at `targetUrl` under
the same path, so everyone — crawlers included — should follow a permanent
redirect, and search engines consolidate onto the canonical name.

A retired domain is the opposite case: the content does not exist anywhere
any more (a shut-down forum, a dropped subproject), only the hostname still
resolves. Redirecting a crawler there keeps the dead URLs alive in its
index and in its crawl queue indefinitely — some crawlers replay a
years-old link graph and never stop. What actually ends this is a **410
Gone** on every path of the host.

```yaml
redirect:
  enabled: true
  targetUrl: https://example.com
  hosts:
    - www.example.com          # alias: everyone is redirected
  goneHosts:
    - forum.example.com        # retired: crawlers 410, browsers 301
```

A `goneHosts` entry behaves per client:

* **Crawlers** (matched by User-Agent keywords — `bot`, `crawl`, `spider`,
  `curl`, `python`, an empty User-Agent, …) are answered `410 Gone` on
  **every** path of the host, including `.php` paths — the response is made
  in the rewrite phase ahead of the PHP execution allowlist, which would
  otherwise answer 403 for exactly the URLs a crawler keeps replaying.
  `deniedPaths` still ranks first, so a `honeypot` path answers 418 on a
  retired host too.
* **Browsers** get a courtesy `301` to `targetUrl`'s **root**. Deliberately
  not path-preserving: the old paths do not exist at the target, and a
  preserved path would only trade the 410 for a 403/404 there.
* A hostname starting with a dot (`.old.example.com`) also covers every
  subdomain of it (NGINX `hostnames` map semantics).

Mechanically, `goneHosts` are **not** wired to the controller-level
redirect resources at all — a redirect answered at the ingress would keep
NGINX from ever making the 410 call. Instead the chart routes them to the
backend through the **primary Ingress** (so `ingress.enabled` is required)
and renders the host list into a ConfigMap mounted at
`/etc/nginx/gone-hosts.d/10-chart.conf`. When the primary Ingress carries a
cert-manager issuer annotation, the chart adds a TLS entry
(`<fullname>-gone-tls`) so the retired hostnames get a certificate through
ingress-shim — a 410 served over a broken certificate convinces nobody.

Verifying after deployment (crawlers and browsers see different answers,
so test both):

```bash
curl -s -o /dev/null -w '%{http_code}\n' -A 'Mozilla/5.0 (compatible; PetalBot)' https://forum.example.com/viewtopic.php   # 410
curl -s -o /dev/null -w '%{http_code} %{redirect_url}\n' -A 'Mozilla/5.0 (X11; Linux x86_64) Chrome/126.0' https://forum.example.com/anything   # 301 https://example.com/
```

Once the crawl volume has died down, delete the DNS record and remove the
entry.

<!-- #endregion ingress -->

### Security Response Headers

<!-- #region security-headers -->

Security headers are **edge policy** and this chart deliberately does not set
them on the pod. They belong on the ingress, next to TLS termination and any
WAF: changing a header there needs no image rebuild and no pod restart, and
`Strict-Transport-Security` can only be set meaningfully by whatever terminates
TLS. The pod's own NGINX cannot serve as a single source of truth anyway —
`add_header` is not inherited into a location that defines any `add_header` of
its own, and the base image's asset locations do exactly that.

Set them through `ingress.annotations`, which is passed through verbatim. A
policy worth starting from:

```
Content-Security-Policy: frame-ancestors 'self'; base-uri 'self'; form-action 'self'; object-src 'none'
Referrer-Policy: strict-origin-when-cross-origin
Strict-Transport-Security: max-age=31536000; includeSubDomains
```

Those four CSP directives block clickjacking, `<base>` tag injection, form
exfiltration and plugin-object abuse without touching script loading, so they
do not break a normal WordPress site. Note what is missing: a `script-src`
without `'unsafe-inline'` is the directive that actually contains XSS, and
WordPress cannot satisfy it without nonces on every inline `<script>` — theme
or mu-plugin work, not something the ingress can add. A CSP that keeps
`'unsafe-inline'` looks like protection in a scanner report and provides none,
so it is better to ship the four directives above honestly than a permissive
`default-src` line.

**Traefik** (`ingressClassName: traefik` or `nginx-traefik`) — a `Middleware`
holding the headers, referenced from the Ingress. `customResponseHeaders`
replaces a header rather than appending to it, so this also cleanly overrides
the `Referrer-Policy` the base image emits:

```yaml
apiVersion: traefik.io/v1alpha1
kind: Middleware
metadata:
  name: wordpress-security-headers
  namespace: my-namespace
spec:
  headers:
    customResponseHeaders:
      Content-Security-Policy: "frame-ancestors 'self'; base-uri 'self'; form-action 'self'; object-src 'none'"
      Referrer-Policy: "strict-origin-when-cross-origin"
    stsSeconds: 31536000
    stsIncludeSubdomains: true
```

```yaml
ingress:
  annotations:
    traefik.ingress.kubernetes.io/router.middlewares: my-namespace-wordpress-security-headers@kubernetescrd
```

**ingress-nginx** (`ingressClassName: nginx`) — a configuration snippet.
`more_set_headers` replaces rather than appends, same as above:

```yaml
ingress:
  annotations:
    nginx.ingress.kubernetes.io/configuration-snippet: |
      more_set_headers "Content-Security-Policy: frame-ancestors 'self'; base-uri 'self'; form-action 'self'; object-src 'none'";
      more_set_headers "Referrer-Policy: strict-origin-when-cross-origin";
```

This requires **`allow-snippet-annotations: true`** in the ingress-nginx
controller ConfigMap. The controller has defaulted it to `false` since v1.9,
and it is a cluster-wide setting owned by the controller, not by this chart —
so on a hardened ingress-nginx the per-site route is closed and the only
built-in alternative is the controller-global `add-headers` ConfigMap, which
applies the same headers to every site behind that controller.

<!-- #endregion security-headers -->

### Search Index (wordpress-idx)

<!-- #region search-index -->

An optional FlexSearch-based full-text search sidecar:

```yaml
idx:
  enabled: true
  port: 3000
  basePath: /idx
  resourcesPreset: "small"
```

When enabled, the chart defines `WORDPRESS_IDX_BASE` in `wp-config.php` as
`http://127.0.0.1:<idx.port><idx.basePath>`, pointing the plugin's server-side
calls at the sidecar over loopback. Without it those calls (update check and
reindex) resolve through `site_url()` to the site's public URL and depend on the
pod being able to reach the site from the inside — which restrictive network
policies may well prevent. Loopback is the shortest path to a sidecar in the
same pod and needs neither DNS nor egress. Note the failure mode if the public
URL is unreachable: the calls fail silently and the plugin stops offering
updates, while the search keeps working, since that runs in the visitor's
browser. Override the constant via `WORDPRESS_CONFIG_EXTRA` if the sidecar does
not share the pod.

`POST /api/reindex` rebuilds the index from the database and asks for a key.
The sidecar always has one. Without a setting the chart generates it at the
installation and keeps it, across upgrades, in the Secret `<fullname>-idx`
under `idx-reindex-api-key`. To choose the key, set `idx.reindexApiKey`, or
name a Secret of your own that holds it under that name:

```yaml
idx:
  enabled: true
  existingReindexApiKeySecret: my-idx-secret   # key: idx-reindex-api-key
```

WordPress' container hands the same key to the search plugin at every start,
so "Rebuild index" under Settings > IDX Search works right after the
installation, without anyone entering the key there. The plugin keeps it as
the option `idx_search_api_key` in the site's database; a key entered in
wp-admin is replaced by the chart's at the next start.

A generated key stays as it is, and so does the last `idx.reindexApiKey` when
the value is taken out again. Both containers read the key when they start:
a new `idx.reindexApiKey` replaces the pod, so the plugin and the sidecar
change over together. After a change to a Secret of your own, replace the pod
yourself (`kubectl rollout restart deployment/<fullname>`): until then the
sidecar answers with the old key, and a restart of WordPress' container alone
would hand the plugin the new one. The plugin's copy is in the database, which
every pod of the release shares: while a rollout with a new key is under way,
and after one that did not complete, "Rebuild index" is refused on a pod whose
sidecar still runs with the old key. A request that brings the key along is
answered by the sidecar of whichever pod receives it, so during such a rollout
it is refused where that sidecar has the other key. The search itself is not
affected.

A tool that renders the chart without access to the cluster (`helm template`,
Argo CD) cannot see the Secret and would generate a new key with every
render. Set the key or name a Secret there.

"Rebuild index" starts the rebuild and shows how it ends, also when it takes
minutes on a large site: the plugin asks the sidecar every three seconds. That
is the plugin of wordpress-idx 1.3.10 and later; with `idx.pluginAutoUpdate:
false` the chart leaves an installed plugin as it is, and an earlier one still
waits for the end in one call and reports an error when that takes too long.
Update it under Plugins in wp-admin. With
`replicaCount` above 1 (a ReadWriteMany volume), every pod runs a sidecar of
its own, and they share what is under `idx/` on the volume: the index file and
the state of the last rebuild. A rebuild runs in the pod that gets the call,
any pod reports it and refuses a second one while it sees it running, and the
sidecars of the other pods load the new index within 30 seconds.

<!-- #endregion search-index -->

### File-Integrity Monitoring

<!-- #region file-integrity-monitoring -->

An optional watcher mounts the site's volume read-only, polls it every
`fim.interval` seconds and reports findings as Prometheus metrics
(`wp_fim_violation{path,rule}`, `wp_fim_violations`,
`wp_fim_last_scan_timestamp_seconds`, `wp_fim_scan_duration_seconds`). It
polls rather than using inotify, which does not see writes made by another
NFS client. It runs PHP from the chart's own image, so it needs no further
image.

```yaml
fim:
  enabled: true
  mode: deployment            # own pod (recommended); or: sidecar
  nameMarkers: [requestentry] # indicators of a known toolkit
  baseline:                   # quote the digests
    salts.php: ["ee9409c0..."]
  serviceMonitor:
    enabled: true
  prometheusRule:
    enabled: true             # leave off if a shared rule set covers the watchers
```

What it reports, structurally rather than by known file names: a
`mu-plugins` directory, executable files directly in `wp-content/`, loose files
directly in `plugins/` or `themes/`, executable files in `uploads/`, `.user.ini`
files, encoded payload carriers (`.b64`, `.bak`, ...), unreadable directories,
drop-ins that differ from their plugin's copy, directives in `nginx.conf` that
run code or map other files, and changes to baselined files. Each finding names
its rule in the `rule` label; `values.yaml` lists them all.

- **Plugin updates need no baseline maintenance.** Plugins update themselves,
  and some rewrite files the watcher checks. Those files are judged by content
  instead of a digest: W3 Total Cache's drop-ins must equal the copies the
  installed plugin ships (`fim.dropins`), `nginx.conf` - where W3 Total Cache
  writes its rules - must not hold directives such as `fastcgi_pass`, `alias`
  or `include`, and an `index.php` is accepted wherever it is a placeholder
  ("Silence is golden"). Baseline only files nothing rewrites on its own.
- **wp-config.php is baselined automatically.** The chart generates it, so the
  digest is computed at render time and follows every chart upgrade without
  manual re-baselining.
- **Web-root mounts are watched as static paths.** Every `extraVolumeMounts`
  entry that mounts a subPath of the chart's volume below `/var/www/html` is
  included; anything executable there is a finding.
- **Re-baselining after a legitimate change:** a `baseline-modified` finding
  carries the digest it found in its `sha256` label. The watcher re-reads its
  configuration on every scan, so a values change takes effect without a
  restart. To scan by hand, run
  `kubectl exec deploy/<release>-wordpress-nginx-fim -- /usr/local/bin/php /fim/fim.php --scan-once`.
- **Own pod or sidecar:** the own pod shares neither the network namespace nor
  the lifecycle of WordPress. It keeps reporting while WordPress is scaled down
  for an investigation, and a compromised WordPress container cannot take over
  its port. It needs the volume on its node. With a volume that is not
  ReadWriteMany, it is scheduled next to WordPress; ReadWriteOncePod and setups
  without persistence need `mode: sidecar`.

<!-- #endregion file-integrity-monitoring -->

### Metrics & Monitoring

With `metrics.enabled` the pod gets a sidecar running the
[NGINX Prometheus exporter](https://github.com/nginx/nginx-prometheus-exporter)
(`metrics.image`, pinned in `values.yaml`). It serves NGINX's connection and
request counters on port 9113 through a Service of its own, and the chart's
NetworkPolicy admits that port.

```yaml
metrics:
  enabled: true
  serviceMonitor:
    enabled: true          # needs the Prometheus Operator
    labels:
      release: prometheus  # whatever your Prometheus selects ServiceMonitors by
```

Without the Prometheus Operator, the Service's `prometheus.io/scrape`
annotations let a Prometheus that discovers targets by annotation find the
exporter.

### Resources

<!-- #region resources -->

Resources can be set explicitly or via presets:

```yaml
# Using a preset
resourcesPreset: "small"  # nano, micro, small, medium, large, xlarge, 2xlarge

# Or explicit resources (overrides preset)
resources:
  requests:
    cpu: 500m
    memory: 512Mi
  limits:
    cpu: 1000m
    memory: 1Gi
```

| Preset | CPU Request | Memory Request |
|--------|------------|----------------|
| nano | 100m | 128Mi |
| micro | 250m | 256Mi |
| small | 500m | 512Mi |
| medium | 500m | 1Gi |
| large | 1.0 | 2Gi |
| xlarge | 2.0 | 4Gi |
| 2xlarge | 4.0 | 8Gi |

<!-- #endregion resources -->

### Autoscaling

<!-- #region autoscaling -->

```yaml
autoscaling:
  enabled: true
  minReplicas: 2
  maxReplicas: 10
  targetCPU: 60
  targetMemory: 70
```

When using multiple replicas, ensure the PVC access mode supports `ReadWriteMany`.

<!-- #endregion autoscaling -->

### Security Context

<!-- #region security-context -->

No container of a release runs as root, and none has a capability. Every
container runs as a user of its own, without privilege escalation, with all
capabilities dropped and the runtime's default seccomp profile, so a
namespace that enforces the `restricted` Pod Security Standard admits every
pod as it is.

| Container | User and group | Values |
|---|---|---|
| WordPress, and the init container that prepares the volume | 33 (www-data), group 0 | `containerSecurityContext`, `podSecurityContext` (`fsGroup: 33`) |
| Search sidecar | 1000, with group 0 next to WordPress without root | `idx.containerSecurityContext` |
| Metrics exporter | 1001 | `metrics.containerSecurityContext` |
| File-integrity watcher | 33 | `fim.containerSecurityContext` |
| Bundled MariaDB | 999 (mysql) | `mariadb.primary.containerSecurityContext`, `mariadb.primary.podSecurityContext` (`fsGroup: 999`) |
| Cache server | 999 (dfly) | `memcached.containerSecurityContext`, `memcached.podSecurityContext` (`fsGroup: 999`) |

Each context has its `enabled` switch, and each user is the one of the
container's image, who owns what an earlier release wrote.

What this means for the WordPress container:

* **The port.** A user without capabilities binds a port below 1024 only
  where the container runtime allows it, so NGINX listens on
  `containerPorts.http`, 8080 by default. The Service, the Ingress and the
  probes reach the container by the port's name and stay as they are, and
  the chart's NetworkPolicy admits the port. A NetworkPolicy of your own
  that names port 80 of the pod has to admit 8080 instead.
* **The image runs as any user that has group 0.** NGINX, PHP-FPM and the
  init system run as the one user, and the start writes its settings to
  paths the image leaves writable for that group. The root filesystem
  therefore stays writable: with `readOnlyRootFilesystem: true` the pod does
  not start.
* **The volume of an existing installation** belongs to www-data, user 33,
  whoever the containers ran as. The pod takes it over as it is.
* **A new volume** has to be writable for the user. `podSecurityContext`
  with `fsGroup: 33` sees to that where the storage applies the setting, as
  block storage and emptyDir do; NFS and hostPath volumes do not, so there
  the storage has to hand out a directory the user can write. A `local`
  volume takes the group at its first mount only: enable the file-integrity
  watcher there after the first start, or it may mount the volume first.
  Where the volume is not writable, the init container stops with a
  message, and the WordPress container names in its log what will fail.
* **Another user**, such as the one OpenShift picks from the project's
  range, needs `runAsGroup: 0` as well and starts on a new volume under the
  same condition. The files of an existing installation have to be writable
  for group 0 first.
* **Two settings fail the render**, because the container would stop while
  it starts: a `runAsGroup` other than 0 next to a user that is not root,
  and dropped capabilities while `allowPrivilegeEscalation` is `true`.

What it costs: without root every process of the container is the same
user, and that user writes the NGINX configuration and the PHP settings
while the container starts. Code that runs in PHP can then change what the
PHP execution allowlist, the REST API hardening
and the denied paths say, and have NGINX read it again. Such a change lasts
until the container restarts, and the file-integrity watcher does not see
it: it reads the volume, not the container's own filesystem. It takes code
execution in PHP to make it, so it opens no way in; it removes a barrier
behind the first one. Running as root keeps that barrier and gives the
container root and its capabilities in exchange: the stricter choice inside
the container, where the default is the stricter one towards the node.

#### Running as root

The image itself starts as root when nothing says otherwise: NGINX and
PHP-FPM start as root and run PHP as www-data, which can neither write the
NGINX configuration and the PHP settings nor signal NGINX, and the init
container sets the owner of the files it creates on the volume.

```yaml
containerSecurityContext:
  enabled: false        # no security context: the containers start as the image does
```

Or as root within a security context, which keeps
`allowPrivilegeEscalation: false` and the seccomp profile:

```yaml
containerSecurityContext:
  runAsUser: 0
  runAsNonRoot: false
  capabilities:
    drop: []            # as root the image does not get ready with all capabilities dropped
```

Either way the port can stay 8080, or go back with `containerPorts.http: 80`.
The way between root and www-data needs nothing on the volume, in both
directions; the search sidecar, the exporter, MariaDB and the cache keep
their own users. A namespace that enforces `restricted` does not admit the
WordPress pod as root.

<!-- #endregion security-context -->

## Upgrading

<!-- #region upgrading -->

### To 7.2.8

* **No container runs as root any more.** The WordPress container and the init container run as www-data (33) with group 0 and without capabilities, NGINX listens on port 8080, and the search sidecar, the metrics exporter, the bundled MariaDB and the cache server run as the users of their images (1000, 1001, 999, 999), each in a security context that the `restricted` Pod Security Standard admits. An installation takes its volumes over as they are: WordPress' files belong to www-data and MariaDB's to its own user already. Check these before the upgrade:
  * **A NetworkPolicy of your own that names port 80 of the WordPress pod** has to admit 8080 as well, or the site is not reached after the upgrade. The chart's own policy, the Service, the Ingress and the probes follow by themselves. `containerPorts.http: 80` keeps the port where the container runtime lets a user without capabilities bind it.
  * **`podSecurityContext` is on, with `fsGroup: 33`** (before: off, with 1001 as its value). Storage that applies the setting gives the volume's top directory that group once, at the first start. A release that has set its own `fsGroup` keeps it.
  * **A release that set `containerSecurityContext.enabled: true` and nothing else** ran as root within a context and runs without root now. To stay as it was, it sets `runAsUser: 0`, `runAsNonRoot: false` and `capabilities.drop: []`.
  * **Hooks and scripts of your own that need root** (`customPostInitScripts`, a `lifecycleHooks` command, `kubectl exec` habits such as `chown` or installing a package) run as www-data now.
  * **A cache server with a persistent volume on storage that does not apply `fsGroup`** (NFS, hostPath) may find a data directory that root owns: it then starts with the snapshot it can read and cannot write a new one. Hand the directory to user 999, or run the cache as before with `memcached.containerSecurityContext.enabled: false`.
  * **The bundled cache server takes connections from the release's WordPress pods only**, by a NetworkPolicy of its own, where `networkPolicy.enabled` is on. Anything else that used the server needs a NetworkPolicy of its own that selects the cache pods. With `externalCache.type: redis` the server no longer listens on the Memcached port (11211), and its Service no longer has it.
  * **To keep WordPress as root**, set `containerSecurityContext.enabled: false`; "Running as root" under Security Context has both ways and what they differ in.
* **The bundled cache server starts again.** With `memcached.enabled: true` it did not start on 7.2.4 to 7.2.7. A release that has it enabled gets a running cache with this version, and the value can be switched on for a release that is already installed.
* **With `wordpressConfigureCache`, the chart switches W3 Total Cache's own HTTP compression off at every start**, and the object cache and the database cache take effect at the first start. Nothing to do: NGINX in the image compresses. A release that set the plugin's compression on by hand finds it off again.

### To 7.2.1

* **Nothing to change.** The first pod that starts on this version upgrades the WordPress database where it is behind, which is the case for an installation that came from WordPress 7.1 and whose administrator has not run the upgrade in wp-admin. The pod's log names the upgrade. The pods of the previous version serve the site meanwhile, as they do during an upgrade in wp-admin.
* **`multisite.*` can go from a values file.** The keys had no effect and are removed; a values file that still sets them installs as before.

### To 7.1.413

* **SMTP credentials outside the chart's SMTP values need `smtpProtocol`.** The chart now switches STARTTLS on itself (`SMTP_TLS=on`) when `smtpProtocol` is empty and `smtpUser`, `smtpPassword` or `smtpExistingSecret` is set; the image no longer does it for any credentials it is handed. A release that sets only the chart's SMTP values needs nothing.
  * A release that hands `SMTP_USER` or `SMTP_PASSWORD` to the container through `extraEnvVars`, `extraEnvVarsCM` or `extraEnvVarsSecret` sets `smtpProtocol: tls` (or `ssl`) before the upgrade, or its mail goes out unencrypted. An entry `SMTP_TLS=off` in `extraEnvVars` takes precedence over `smtpProtocol`: remove it or set it to `on`.
  * A release with credentials in the chart's SMTP values that hands `SMTP_TLS=off` to the container through `extraEnvVarsCM` or `extraEnvVarsSecret` sets `smtpProtocol: none` before the upgrade: the chart's own `SMTP_TLS=on` wins over a variable from those sources.
  * Whoever runs the image without the chart sets `SMTP_TLS=on` next to `SMTP_USER` and `SMTP_PASSWORD`.
* **The search sidecar moves to wordpress-idx 1.3.11. Nothing has to be done.** It loads the index of 1.3.9 that is there and builds nothing at its first start, unless `idx.forceUpdate` is set or the index is missing, empty or cannot be read. An upgrade from 7.1.410 or earlier builds the index once, with what "To 7.1.411" says about the room on the volume and the time until the pod is ready.

### To 7.1.412

* **Nothing to change.** The release frees the PHP-FPM pool between requests again: on 7.1.4-6 to 7.1.411 every PHP request bound its worker to NGINX for a minute after the response, so a few requests per minute left a site slow, its readiness probe timing out and NGINX answering 502. Upgrade every installation on those versions. An installation that pins the image by `image.digest` keeps the image of that digest whatever the chart version says: set the digest of the 7.1.412 image, or clear the value so that the chart's tag applies. Until then, a script in `customPostInitScripts` helps a site, since the image runs it before NGINX starts: `sed -i 's/fastcgi_keep_conn   on;/fastcgi_keep_conn   off;/' /etc/nginx/custom.d/01-common.conf`.

### To 7.1.411

* **The pod has no HTTPS port any more.** The image listens on port 80 only and the chart renders no port `https`: not on the container, not on the Service, not in the NetworkPolicy. TLS ends at the Ingress, as before; an installation that reaches the site through the Ingress or the Service's port `http` needs nothing.
  * Whatever used the Service's port `https` (443), which answered with a placeholder certificate, has to use the port `http`, or the Ingress: a Service of type `LoadBalancer` or `NodePort` addressed on 443, an Ingress or a route of your own that names the Service's port `https`, a rule that forwards to 443.
  * `containerPorts.https`, `service.ports.https`, `service.httpsTargetPort` and `service.nodePorts.https` are gone from `values.yaml`. A values file that still sets them renders as before, apart from the missing port, and the notes after `helm upgrade` name the ones that are set. Take them out.
* **The readiness and the startup probe ask over HTTP.** Their defaults followed `wordpressScheme`, so a site with `wordpressScheme: https` was asked on the port `https`. They now ask `/healthz.php` on the port `http` with the scheme `HTTP`, whatever `wordpressScheme` is; a release that leaves the probes at their defaults needs nothing. One that sets `readinessProbe.httpGet`, `startupProbe.httpGet` or a custom probe with the port `https` or 443, or the scheme `HTTPS`, has to change it to `http` and `HTTP`: the chart refuses to render such a probe, because its pods would never become ready. `helm template` with the release's values shows it before the upgrade.
* Responses no longer carry an `Alt-Svc` header that announces HTTP/3 on port 443. An Ingress controller that serves HTTP/3 announces it itself.
* **The reindex endpoint of the search sidecar has a key from this version.** With `idx.enabled` and neither `idx.reindexApiKey` nor `idx.existingReindexApiKeySecret`, `POST /api/reindex` was switched off. The chart now generates a key at the upgrade, keeps it in the Secret `<fullname>-idx`, and hands it to the search plugin, so "Rebuild index" in wp-admin works. Nothing has to be done. A tool that renders the chart without access to the cluster (`helm template`, Argo CD) would generate a new key with every render: set `idx.reindexApiKey` or name a Secret there.
* **The pod is ready a little later after the upgrade, and the index build needs room on the volume.** With `idx.enabled`, the sidecar builds its index anew once, at its first start with this version, and needs the database for that start. The pod is not ready before the index is written: with the chart's default update strategy the earlier pod serves the site until then, with `Recreate` the site is away for that time.
  * The index is on the WordPress volume, under `idx/`. The build needs room there for three to four times the new index file while it runs, next to the file of the earlier version, which is removed once the new index is written. On a site of 15,600 posts and pages the new file has 143 MB and the earlier one 415 MB. Check the free space on the volume before the upgrade of a large site: without room the build fails and is tried again every 5 seconds, and the pod does not get ready.

### To 7.1.410

* **Back the database up before the upgrade.** With `mariadb.enabled` and the chart's default `mariadb.image`, the bundled MariaDB moves from 12.2 to 12.3 and starts on the existing data directory. It updates its system tables at that first start, and MariaDB does not support going back to the earlier series. An installation that sets `mariadb.image` itself keeps its image, and an external database is not affected.
* **The search is ready a little later after the upgrade.** With `idx.enabled`, the sidecar builds its index anew once, at its first start with this version. Nothing has to be done by hand.

### To 7.1.409

* **The search sidecar's image carries the chart version as its tag.** It is built by this project's release from now on: with `idx.enabled`, the chart runs `ghcr.io/ioanalytica/wordpress-idx:7.1.409`, where it ran a `1.x.y` tag before. An installation that takes the image from its default repository needs nothing. One that points `idx.image.registry` or `idx.image.repository` at a mirror copies the image there under the chart version before it upgrades; `idx.image.digest` still wins over the tag.
* **Helm checks every value against the schema.** `values.schema.json` now covers every value and refuses a value of a kind the chart cannot use, such as a list where the chart reads a single value. `helm template` with the release's values shows before the upgrade whether one of them is refused.
* **`wordpressExtraConfigContent` takes effect.** A release that has set it, so far without effect, gets its PHP statements evaluated in `wp-config.php`. Check the content first: a statement PHP cannot parse stops every request.
* `customHTAccessCM` and `metrics.prometheusRule` are gone from `values.yaml`. Neither had an effect, and a values file that still sets them renders as before.
* **The defaults under `containerSecurityContext` changed.** They apply only with `containerSecurityContext.enabled: true`, which stays off by default. With the earlier defaults (user 1001, a read-only root filesystem, all capabilities dropped) neither container started; the defaults are now what the image runs with: `runAsUser: 0`, `runAsGroup: 0`, `runAsNonRoot: false`, `readOnlyRootFilesystem: false`, `capabilities.drop: []`. A release that enables the context and sets these values itself renders as before.
* **With `metrics.enabled`, the NetworkPolicy admits the exporter's port**, like the HTTP port: from every source with `networkPolicy.allowExternal: true`, the default. A rule in `networkPolicy.extraIngress` that admitted the scrape is no longer needed; a release whose rule admitted it from selected sources only has the port open to every source now, and `networkPolicy.allowExternal: false` narrows all of the pod's ports.
* `metrics.serviceMonitor.metricRelabelings` and `metrics.serviceMonitor.selector` take effect: rules and labels set there, so far without effect, reach the ServiceMonitor with this version.
* Both images and the chart are signed; [Verify a release](../README.md#verify-a-release) has the commands.

### To 7.1.408

The chart version scheme changed: `7.1.408` follows `7.1.4-7`. The build number moved from a `-N` suffix into the patch component (see [Chart versions](#chart-versions)), so releases are stable SemVer versions and no longer pre-releases. Chart and image are otherwise the same as in `7.1.4-7`; no values changes are required.

* A deployment that pins an exact version (`--version`, a Flux `HelmRelease`, an Argo CD `targetRevision`) changes the pin to the new form with its next upgrade.
* `--devel` is no longer needed to install or upgrade without `--version`.
* A range that named a pre-release to match the earlier versions needs a look at its upper bound:
  * Without one, it keeps matching. `>=7.1.0-0` selects the new versions too, and its pre-release part is no longer needed (`>=7.1.0`).
  * Bounded to one WordPress patch release, it matches nothing new and upgrades stop without an error: `>=7.1.4-0 <7.1.5-0` accepts `7.1.4-7` but not `7.1.408`. The builds on WordPress 7.1.4 are now `>=7.1.400 <7.1.500`.
* Earlier versions and their image tags stay published unchanged.

### To 7.0.0-2

* **First-class Traefik support**: `ingress.ingressClassName: traefik`
  is now a fully supported steady-state value alongside `nginx` and
  `nginx-traefik`. See "Supported `ingressClassName` values" in the
  Ingress section for the per-class behaviour matrix (which provider
  serves the Ingress, whether nginx-style annotations are translated,
  silently ignored, or interpreted natively).

* **New**: `redirect:` values block (see Ingress → Redirects section
  above). Backwards-compatible — opt-in, defaults to disabled. Renders
  a `kind:Ingress` on `nginx` and a `kind:Middleware` +
  `kind:IngressRoute` (+ optional `kind:Certificate`) on
  `nginx-traefik` / `traefik`. **Note**: the `nginx`-path redirect
  drops the request path (annotation limitation); the Traefik-path
  redirect preserves it (`redirectRegex` with capture group).

* **Breaking**: the bitnami-compatible
  `nginx.ingress.kubernetes.io/from-to-www-redirect: "true"` annotation
  is no longer honoured. If you relied on it for cert expansion only,
  set `ingress.tlsWwwPrefix: true` (or
  `secondaryIngress.tlsWwwPrefix: true`). If you relied on it for the
  actual www-magic redirect, declare the redirect explicitly via the
  new `redirect:` block.

### To 7.0.0-1

Updates WordPress to 7.0.0. Review the [WordPress 7.0 release notes](https://wordpress.org/news/) for breaking changes before upgrading. No chart values changes required.

### To 6.9.4-13

Two nginx behavior fixes:

- Removes an overly restrictive method allow-list in the image's nginx config that returned `444` (TCP RST) for any method outside `GET` / `HEAD` / `POST`. This silently broke the WordPress REST API for `OPTIONS` (capability discovery + CORS preflights), `PUT`, `DELETE`, and `PATCH` — methods the Gutenberg block editor and most REST clients rely on. After upgrading, all HTTP methods reach PHP-FPM, and WordPress handles unsupported methods itself with proper `405 Method Not Allowed` responses.
- Fixes a dead `volumeMount` so that `nginxCustomServerBlockAddition` / `existingCustomServerBlockAdditionConfigMap` actually take effect. Previously the ConfigMap volume was declared in the Deployment but never mounted, so user-supplied server-block additions were ignored.

No values changes are required. If you use `existingCustomServerBlockAdditionConfigMap`, ensure the ConfigMap exposes its content under the key `01_userconfig.conf`.

### To 6.9.4-9

Version 6.9.4-9 removes all Bitnami chart dependencies. Key changes:

- **MariaDB**: Now uses a native internal deployment (image: `mariadb:12.2.2-noble`) instead of the Bitnami MariaDB subchart. The `mariadb.image` parameter is new. The `mariadb.architecture` parameter (replication mode) is no longer supported for internal deployments.
- **Cache**: The `memcached.enabled` key is preserved for backward compatibility. When enabled, it now deploys [Dragonfly](https://www.dragonflydb.io/) (serving both Redis and Memcached protocols) instead of the Bitnami Memcached subchart. New parameters: `memcached.image`, `memcached.password`, `memcached.persistence.*`.
- **Resource presets**: Still available via `resourcesPreset` but now provided by the `ioanalytica/common` library chart.
- **Volume permissions**: The `volumePermissions` section has been removed.
- **Default credentials**: Database defaults changed from `bitnami_wordpress`/`bn_wordpress` to `wordpress`/`wp_user`.
- **Common chart**: Switched from `bitnami/common` to `ioanalytica/common`.

<!-- #endregion upgrading -->

## License

<!-- #region license -->

Apache-2.0 — see [LICENSE](../LICENSE)

The WordPress software deployed by this chart is licensed under GPL-2.0+.

<!-- #endregion license -->
