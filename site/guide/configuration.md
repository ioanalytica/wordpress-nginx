---
source: chart/README.md
editPage: true
---

# Configuration

The chart is configured through its values. Each one is described in
[`values.yaml`](https://github.com/ioanalytica/wordpress-nginx/blob/main/chart/values.yaml);
[Parameters](/reference/parameters) says which page covers which group. This
page covers the settings most sites change first.

## WordPress settings

<!--@include: ../../chart/README.md#wordpress-settings-->

The chart writes `wp-config.php` every time a pod starts, so a constant that
a plugin adds to the file is gone with the next pod. Set constants of your
own in `wordpressExtraConfigContent`, as PHP statements without an opening
tag; the generated file evaluates them before it loads WordPress:

```yaml
wordpressExtraConfigContent: |
  define('WP_POST_REVISIONS', 10);
```

The content reaches the container as the environment variable
`WORDPRESS_CONFIG_EXTRA`. Released chart versions up to 7.1.408 do not read
`wordpressExtraConfigContent`; there, set that variable yourself:

```yaml
extraEnvVars:
  - name: WORDPRESS_CONFIG_EXTRA
    value: |
      define('WP_POST_REVISIONS', 10);
```

An `extraEnvVars` entry of that name still takes precedence over the value.

## Persistence

The site's volume holds `wp-content`, the site's own `nginx.conf` and, with
the search sidecar, its index. By default the chart requests a 10Gi `ReadWriteOnce` volume from the cluster's
default storage class:

```yaml
persistence:
  enabled: true
  storageClass: ""        # "" = the cluster's default
  accessModes:
    - ReadWriteOnce
  size: 10Gi
  existingClaim: ""       # use a claim that already exists
```

## Resources

<!--@include: ../../chart/README.md#resources-->

The default is `resourcesPreset: "micro"`.

## Autoscaling

<!--@include: ../../chart/README.md#autoscaling-->

## Security context

Every container of a release has a security context by default, and none
runs as root:

<!--@include: ../../chart/README.md#security-context-->

::: warning Released chart versions up to 7.2.7
There root was the default: both security contexts of the WordPress pod were
off, NGINX listened on port 80, and the sidecar, the exporter, MariaDB and
the cache had no context of their own. [Upgrading](/operations/upgrading) says
what to check when such a release moves on. Up to 7.1.408 the defaults of
`containerSecurityContext` were those of the Bitnami chart (user 1001, a
read-only root filesystem), and a pod with `enabled: true` did not start.
:::
