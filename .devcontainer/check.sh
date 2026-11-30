#!/usr/bin/env bash
#
# Checks the image has every tool a module needs, and that Chromium answers a
# WebDriver session. With --base it skips the tools features add.
set -euo pipefail

fail() { echo "FAIL: $*" >&2; exit 1; }

for extension in gd zip pdo_sqlite sodium pcov xdebug; do
  php -r "exit(extension_loaded('$extension') ? 0 : 1);" || fail "PHP has no $extension"
done
# Drupal 12 needs SQLite 3.45 or later, and PHP uses the system library.
sqlite="$(php -r 'echo SQLite3::version()["versionString"];')"
php -r 'exit(version_compare($argv[1], "3.45", ">=") ? 0 : 1);' "$sqlite" || fail "PHP's SQLite is $sqlite, and Drupal 12 needs 3.45 or later"
echo "sqlite: $sqlite"

# Xdebug is off: a PHP run prints no warning about a missing debugger. With
# Xdebug off, ini_get() reads no mode at all, so the output is the test.
noise="$(php -r '' 2>&1)"
[ -z "$noise" ] || fail "a PHP run printed: $noise"
# And the flag Eddy's `make debug` passes still turns step debugging on.
debug="$(php -d xdebug.mode=debug -d xdebug.start_with_request=no -r 'echo implode(",", xdebug_info("mode"));' 2>&1)"
[ "$debug" = debug ] || fail "-d xdebug.mode=debug gave the mode '$debug'"

tools=(composer sqlite3 make chromium chromedriver cloudflared glab ahoy vale mise drupalorg)
[ "${1:-}" = --base ] || tools+=(node npm gh claude)
for tool in "${tools[@]}"; do
  command -v "$tool" > /dev/null || fail "$tool is not on PATH"
done

# The lenient plugin is the container user's, so root has none.
if [ "$(id -u)" != 0 ]; then
  composer global show mglaman/composer-drupal-lenient > /dev/null 2>&1 || fail "composer-drupal-lenient is not installed for $(id -un)"
  echo "composer-drupal-lenient: $(composer global show mglaman/composer-drupal-lenient 2>/dev/null | sed -n 's/^versions *: *//p')"
  # docker-php-ext-install needs PHP_INI_DIR to enable what it builds.
  [ -n "$PHP_INI_DIR" ] && [ "$(sudo -n printenv PHP_INI_DIR)" = "$PHP_INI_DIR" ] || fail "sudo does not keep PHP_INI_DIR"
fi

php --version | head -1
for tool in "${tools[@]}"; do
  case "$tool" in
    make | sqlite3) ;;
    chromium) chromium --version ;;
    *) printf '%s: %s\n' "$tool" "$("$tool" --version 2>&1 | head -1)" ;;
  esac
done

# The real test of the browser: chromedriver starts Chromium headless, as
# Eddy's browser-start and Drupal's WebDriver tests do, and reads a page.
port=9515
# A log of its own: the check runs as root while the image builds, and again
# as the container's user, who could not write to a log root left behind.
log="$(mktemp)"
chromedriver --port="$port" --verbose --log-path="$log" > /dev/null 2>&1 &
driver=$!
trap 'kill "$driver" 2>/dev/null || true; rm -f "$log"' EXIT
ready=
for _ in $(seq 1 50); do
  curl -fs "http://127.0.0.1:$port/status" > /dev/null && ready=1 && break
  sleep 0.2
done
[ -n "$ready" ] || fail "chromedriver did not start. Its log: $(tail -5 "$log")"
answer="$(curl -sS -H 'Content-Type: application/json' \
  -d '{"capabilities":{"alwaysMatch":{"browserName":"chrome","goog:chromeOptions":{"args":["--no-sandbox"]}}}}' \
  "http://127.0.0.1:$port/session")"
session="$(printf '%s' "$answer" | php -r 'echo json_decode(stream_get_contents(STDIN))->value->sessionId ?? "";')"
[ -n "$session" ] || fail "chromedriver started no Chromium session. It answered: $answer. Its log: $(grep -iE "Launching|binary|exited|error|DISPLAY|headless" "$log" | head -20)"
curl -fsS -H 'Content-Type: application/json' -d '{"url":"data:text/html,<title>ok</title>"}' \
  "http://127.0.0.1:$port/session/$session/url" > /dev/null
title="$(curl -fsS "http://127.0.0.1:$port/session/$session/title" | php -r 'echo json_decode(stream_get_contents(STDIN))->value;')"
curl -fsS -X DELETE "http://127.0.0.1:$port/session/$session" > /dev/null
[ "$title" = ok ] || fail "Chromium read the page title as '$title'"
echo "chromium: answered a headless WebDriver session"
