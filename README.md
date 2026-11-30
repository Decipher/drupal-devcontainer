# Drupal module dev container

A dev container image for building and testing a Drupal module, with the tools ready when the container starts. You name the image when you start the container, so the module doesn't need a dev container file of its own. It suits a module built with the [Eddy](https://github.com/drevops/eddy) scaffold, whose `make build` builds a site from the module.

## Use it

With [DevPod](https://devpod.sh), start a module's container from the image:

```sh
devpod up https://git.drupalcode.org/project/vale.git --id vale --ide vscode \
  --devcontainer-image ghcr.io/decipher/drupal-devcontainer:8.3
```

Then, in the container:

```sh
DRUPAL_VERSION=11 make build
make test
```

`make start` serves on 127.0.0.1, where the port forward connects, and `drush` is on the path once `make build` has built the site.

`make start` also opens a [Cloudflare quick tunnel](https://developers.cloudflare.com/cloudflare-one/connections/connect-networks/do-more-with-tunnels/trycloudflare/), and Eddy uses its `*.trycloudflare.com` address as the site URL. While the tunnel is up, anyone with that address can reach the site. Use test data only, and run `make stop` when you're done. To keep the site local, run `CLOUDFLARE_TUNNEL=0 make start`, or `export CLOUDFLARE_TUNNEL=0` for the whole session. A `.env` value doesn't turn it off, because the container's value wins.

DevPod clones the module with your machine's credentials, and the container doesn't keep them. For a private remote, sign in again inside it with `gh auth login` or `glab auth login` before you fetch or push.

There is one tag for each PHP version: `8.3`, `8.4` and `8.5`. Each is built for amd64 and arm64, and rebuilt every week.

## What it has

- PHP with Composer and the extensions Drupal needs, `gd`, `pdo_sqlite` and `sodium` among them
- pcov for coverage, and Xdebug installed but off. Eddy's `make debug` turns it on
- Node 22 with npm
- Chromium and its chromedriver, for FunctionalJavascript tests. Chromium runs headless, as a container has no screen
- The global Composer plugin `mglaman/composer-drupal-lenient`, so a Drupal 12 build works while a dev dependency doesn't allow Drupal 12 yet
- `sqlite3`, `make`, Ahoy and mise
- `gh`, `glab`, the [Drupal.org CLI](https://github.com/mglaman/drupalorg-cli) and `cloudflared`, for the tunnel `make start` opens
- Vale and Claude Code
- VS Code extensions for PHP, Drupal, Twig, Xdebug and the linters

`drupal-devcontainer-check` lists the versions, and checks that Chromium answers a WebDriver session.

## Change it

The definition is in `.devcontainer`. `install.sh` installs what the base image lacks, and pins each tool's version for Renovate to update. A pull request builds every image and runs the check in each, and a merge to `1.0.x` publishes them.
