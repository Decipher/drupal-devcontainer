# The image for a Drupal module's dev container. The PHP version is a build
# argument, so one definition gives the 8.3, 8.4 and 8.5 images.
ARG PHP_VERSION=8.3
FROM mcr.microsoft.com/devcontainers/php:${PHP_VERSION}-bookworm

COPY install.sh check.sh /tmp/drupal-devcontainer/
RUN bash /tmp/drupal-devcontainer/install.sh && rm -rf /tmp/drupal-devcontainer
