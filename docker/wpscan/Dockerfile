FROM alpine:3.24

# Links the GHCR package to this repository.
LABEL org.opencontainers.image.source="https://github.com/ioanalytica/wordpress-nginx"

# community repo + upgrades for CVE freshness.
RUN sed -i 's/#\(.*\/community\)/\1/' /etc/apk/repositories
RUN apk update && apk upgrade --no-cache && rm -rf /var/cache/apk/*

# Runtime dependencies. libcurl is loaded via FFI by wpscan's HTTP stack
# (typhoeus/ethon), libffi by the fiddle gem's extension and libstdc++ by the
# other native extensions, so all three must survive the removal of the build
# toolchain below. bash/curl/less are for interactive use.
# hadolint ignore=DL3018
RUN apk add --no-cache ruby libcurl libffi libstdc++ ca-certificates bash curl less \
    && rm -rf /var/cache/apk/*

# The compiler and the libffi headers are only needed to build wpscan's native
# gems (fiddle, no longer a default gem since Ruby 4.0, links against the system
# libffi); they are dropped again so the scanner image stays small and carries
# no build tooling.
# wpscan is deliberately unpinned: each build pulls the newest release so the
# bundled vulnerability data is current.
# hadolint ignore=DL3018,DL3028
RUN apk add --no-cache --virtual .build-deps build-base libffi-dev ruby-dev \
    && gem install --no-document wpscan \
    && gem cleanup \
    && apk del .build-deps \
    && rm -rf /var/cache/apk/* /root/.gem /usr/lib/ruby/gems/*/cache

CMD ["/bin/bash"]
