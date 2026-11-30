#!/usr/bin/env bash
#
# Installs what the base PHP image lacks for building and testing a Drupal
# module. It runs as root while the image builds. CI also runs it on its own,
# in each base image, so a mistake shows before an image build that takes far
# longer finds it.
set -euo pipefail

# Renovate keeps these up to date.
# renovate: datasource=github-releases depName=cloudflare/cloudflared
CLOUDFLARED_VERSION=2026.11.2
# renovate: datasource=gitlab-releases depName=gitlab-org/cli
GLAB_VERSION=1.133.0
# renovate: datasource=github-releases depName=ahoy-cli/ahoy
AHOY_VERSION=3.0.2
# renovate: datasource=github-releases depName=vale-cli/vale
VALE_VERSION=3.18.0
# renovate: datasource=github-releases depName=jdx/mise
MISE_VERSION=2026.11.14
# renovate: datasource=github-releases depName=mglaman/drupalorg-cli
DRUPALORG_VERSION=0.16.0

# renovate: datasource=packagist depName=mglaman/composer-drupal-lenient
LENIENT_VERSION=2.0.0

ARCH="$(dpkg --print-architecture)"
export DEBIAN_FRONTEND=noninteractive

echo "==> System packages"
# The image libraries are gd's and zip's. sqlite3 is the client drush uses for
# sql:cli. chromium and chromium-driver are found on PATH by Eddy's
# browser-start, on amd64 and arm64: Google Chrome has no Linux arm64 build.
apt-get update
apt-get install -y --no-install-recommends \
  libpng-dev libjpeg62-turbo-dev libfreetype-dev libwebp-dev libzip-dev \
  sqlite3 chromium chromium-driver make
rm -rf /var/lib/apt/lists/*

echo "==> PHP extensions"
# Drupal core requires gd, and its archiver and many contrib modules need
# zip. The base image leaves both out. pcov is for the coverage the module
# Makefiles collect.
docker-php-ext-configure gd --with-jpeg --with-freetype --with-webp
docker-php-ext-install -j"$(nproc)" gd zip
pecl install pcov
docker-php-ext-enable pcov
rm -rf /tmp/pear

# docker-php-ext-install writes its ini under PHP_INI_DIR, which sudo drops.
# Kept, the container's user can add an extension with sudo.
echo 'Defaults env_keep += "PHP_INI_DIR"' > /etc/sudoers.d/php-ini-dir
chmod 0440 /etc/sudoers.d/php-ini-dir
visudo -cf /etc/sudoers.d/php-ini-dir

# The base image starts Xdebug on every PHP run, and each run then warns that
# no debugger is listening. Off here, it is still installed: Eddy's
# `make debug` turns it on with -d xdebug.mode=debug. The XDEBUG_MODE
# environment variable would override that flag, so it is not used.
printf 'xdebug.mode=off\n' > /usr/local/etc/php/conf.d/zz-xdebug-off.ini

echo "==> Chromium without a screen"
# A container has no display, and the tests do not pass --headless.
# chromedriver starts /usr/lib/chromium/chromium itself, past Debian's
# wrapper and its flags, so the binary is moved aside and a shim that adds
# the flag takes its place. dpkg-divert keeps the shim through upgrades.
dpkg-divert --quiet --local --rename --divert /usr/lib/chromium/chromium.real --add /usr/lib/chromium/chromium
cat > /usr/lib/chromium/chromium <<'SHIM'
#!/bin/sh
exec /usr/lib/chromium/chromium.real --headless=new "$@"
SHIM
chmod 0755 /usr/lib/chromium/chromium

echo "==> cloudflared ${CLOUDFLARED_VERSION}"
curl -fsSL -o /tmp/cloudflared.deb \
  "https://github.com/cloudflare/cloudflared/releases/download/${CLOUDFLARED_VERSION}/cloudflared-linux-${ARCH}.deb"
dpkg -i /tmp/cloudflared.deb
rm /tmp/cloudflared.deb

echo "==> glab ${GLAB_VERSION}"
curl -fsSL -o /tmp/glab.deb \
  "https://gitlab.com/gitlab-org/cli/-/releases/v${GLAB_VERSION}/downloads/glab_${GLAB_VERSION}_linux_${ARCH}.deb"
dpkg -i /tmp/glab.deb
rm /tmp/glab.deb

echo "==> ahoy ${AHOY_VERSION}"
curl -fsSL -o /usr/local/bin/ahoy \
  "https://github.com/ahoy-cli/ahoy/releases/download/v${AHOY_VERSION}/ahoy-bin-linux-${ARCH}"
chmod +x /usr/local/bin/ahoy

echo "==> Vale ${VALE_VERSION}"
case "$ARCH" in amd64) VALE_ARCH=64-bit ;; *) VALE_ARCH="$ARCH" ;; esac
curl -fsSL "https://github.com/vale-cli/vale/releases/download/v${VALE_VERSION}/vale_${VALE_VERSION}_Linux_${VALE_ARCH}.tar.gz" \
  | tar -xz -C /usr/local/bin vale

echo "==> mise ${MISE_VERSION}"
case "$ARCH" in amd64) MISE_ARCH=x64 ;; *) MISE_ARCH="$ARCH" ;; esac
curl -fsSL -o /usr/local/bin/mise \
  "https://github.com/jdx/mise/releases/download/v${MISE_VERSION}/mise-v${MISE_VERSION}-linux-${MISE_ARCH}"
chmod +x /usr/local/bin/mise

echo "==> drupalorg ${DRUPALORG_VERSION}"
curl -fsSL -o /usr/local/bin/drupalorg \
  "https://github.com/mglaman/drupalorg-cli/releases/download/${DRUPALORG_VERSION}/drupalorg.phar"
chmod +x /usr/local/bin/drupalorg

echo "==> composer-drupal-lenient ${LENIENT_VERSION}, for the container's user"
# A Drupal 12 build of a module whose dev dependencies don't allow Drupal 12
# yet needs this global plugin, as the module CI installs it. It reads the
# allowed list from the module's composer.dev.json.
su vscode -c "composer global config --no-plugins allow-plugins.mglaman/composer-drupal-lenient true \
  && composer global require --no-interaction --quiet mglaman/composer-drupal-lenient:${LENIENT_VERSION}"

echo "==> Checks"
# Kept in the image, so a container can say what it has.
install -m 0755 "$(dirname "$0")/check.sh" /usr/local/bin/drupal-devcontainer-check
# Node, gh and Claude Code come from features, added after this script.
drupal-devcontainer-check --base
