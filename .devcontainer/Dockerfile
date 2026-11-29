# The image for a Drupal module's dev container. The PHP version is a build
# argument, so one definition gives the 8.3, 8.4 and 8.5 images.
ARG PHP_VERSION=8.3
# Trixie, as Drupal 12 needs SQLite 3.45 or later and bookworm has 3.40.
FROM mcr.microsoft.com/devcontainers/php:${PHP_VERSION}-trixie

COPY install.sh check.sh /tmp/drupal-devcontainer/
RUN bash /tmp/drupal-devcontainer/install.sh && rm -rf /tmp/drupal-devcontainer
