#!/usr/bin/env bash
# Puts what gets published in ./_site.
#   a website      -> its files (built first when package.json has a build script)
#   an Android app -> a signed .apk and a download page for testers
# The kind is found by itself; the repository variable SITE_KIND (site or
# android) settles it when that guess is wrong, and SITE_DIR names a website's
# folder when it is not dist, build, out or public.
set -euo pipefail
rm -rf _site && mkdir _site

is_expo() { [ -f package.json ] && grep -q '"expo"[[:space:]]*:' package.json; }
gradle_app() { grep -rqs "com.android.application" --include='*.gradle' --include='*.gradle.kts' --include='*.toml' "$1"; }

kind="${SITE_KIND:-}"
if [ -z "$kind" ]; then
  if [ -n "${SITE_DIR:-}" ]; then kind=site
  elif is_expo || [ -f android/gradlew ] || { [ -f gradlew ] && gradle_app .; }; then kind=android
  else kind=site
  fi
fi

install_node_deps() {
  [ -f package.json ] || return 0
  if [ -f package-lock.json ]; then npm ci; else npm install; fi
}

build_site() {
  local dir="${SITE_DIR:-}"
  if [ -z "$dir" ] && [ -f package.json ] && grep -q '"build"[[:space:]]*:' package.json; then
    install_node_deps
    npm run build
    for d in dist build out public; do
      if [ -f "$d/index.html" ]; then dir="$d"; break; fi
    done
    [ -n "$dir" ] || { echo "The build made no dist, build, out or public folder with an index.html. Set the repository variable SITE_DIR."; exit 1; }
  fi
  dir="${dir:-.}"
  case "$dir" in /*|*..*) echo "SITE_DIR must be a folder inside the repository."; exit 1 ;; esac
  # A repository nobody has built in yet (no page, no package.json) is not a
  # failed deploy: say so and let the run end green.
  if [ "$dir" = "." ] && [ ! -f package.json ] && [ -z "$(find . -name '*.html' -not -path './.git/*' -not -path './_site/*' | head -n1)" ]; then
    echo "::notice title=Nothing to publish yet::This repository has no website yet. The first merge that adds one goes live."
    [ -z "${GITHUB_OUTPUT:-}" ] || echo "publish=false" >> "$GITHUB_OUTPUT"
    exit 0
  fi
  [ -f "$dir/index.html" ] || { echo "No index.html in '$dir': nothing to publish."; exit 1; }
  tar -C "$dir" --exclude=./.git --exclude=./.github --exclude=./deploy --exclude=./node_modules \
      --exclude=./_site --exclude=./CLAUDE.md --exclude='./.env*' -cf - . | tar -C _site -xf -
  echo "Publishing $(find _site -type f | wc -l) files from '$dir'."
}

build_android() {
  : "${ANDROID_KEYSTORE_B64:?The secret ANDROID_KEYSTORE_B64 is not set: run setup_site.py with --android}"
  : "${ANDROID_KEYSTORE_PASSWORD:?The secret ANDROID_KEYSTORE_PASSWORD is not set: run setup_site.py with --android}"
  local adir
  if is_expo; then
    install_node_deps
    CI=1 npx expo prebuild --platform android
    adir=android
  elif [ -f android/gradlew ]; then
    install_node_deps
    adir=android
  elif [ -f gradlew ]; then
    adir=.
  else
    echo "No Android project found (no Expo app, no android/gradlew, no gradlew)."; exit 1
  fi
  # The same key signs every build, so a new build installs over the last one.
  local ks="${RUNNER_TEMP:-/tmp}/release.p12"
  ( umask 077; printf '%s' "$ANDROID_KEYSTORE_B64" | base64 -d > "$ks" )
  ( cd "$adir" && chmod +x gradlew && ./gradlew --no-daemon assembleRelease \
      -Pandroid.injected.signing.store.file="$ks" \
      -Pandroid.injected.signing.store.password="$ANDROID_KEYSTORE_PASSWORD" \
      -Pandroid.injected.signing.key.alias=app \
      -Pandroid.injected.signing.key.password="$ANDROID_KEYSTORE_PASSWORD" )
  rm -f "$ks"
  local apk
  apk="$(find "$adir" -path '*/outputs/apk/release/*.apk' ! -name '*unsigned*' | head -n1)"
  [ -n "$apk" ] || { echo "The build finished without a signed release .apk."; exit 1; }
  local build="${GITHUB_RUN_NUMBER:-0}" sha="${GITHUB_SHA:-local}" name="${GITHUB_REPOSITORY:-app}"
  name="${name##*/}"; name="${name//[^A-Za-z0-9 ._-]/}"
  local file="app-$build.apk" size
  cp "$apk" "_site/$file"
  size="$(du -h "_site/$file" | cut -f1)"
  cat > _site/index.html <<HTML
<!doctype html>
<html lang="en">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<meta name="robots" content="noindex">
<title>$name: test build $build</title>
<style>
  body { font: 16px/1.5 system-ui, sans-serif; max-width: 34rem; margin: 3rem auto; padding: 0 1.25rem; color: #1c1c1c; background: #fafafa; }
  h1 { font-size: 1.4rem; margin-bottom: .25rem; }
  .meta { color: #666; font-size: .9rem; }
  a.get { display: block; margin: 1.75rem 0; padding: .9rem 1rem; border-radius: 10px; background: #1a6b4f; color: #fff; text-align: center; text-decoration: none; font-weight: 600; }
  ol { padding-left: 1.2rem; color: #333; }
  @media (prefers-color-scheme: dark) { body { background: #151515; color: #eee; } .meta { color: #aaa; } ol { color: #ddd; } }
</style>
</head>
<body>
<h1>$name</h1>
<p class="meta">Test build $build &middot; ${sha:0:7} &middot; $(date -u '+%d %b %Y %H:%M') UTC &middot; $size</p>
<a class="get" href="$file">Download for Android</a>
<ol>
  <li>Open this page on your Android phone and tap the button.</li>
  <li>When the phone asks, allow your browser to install apps.</li>
  <li>Open the downloaded file and tap Install. A newer build installs over this one.</li>
</ol>
</body>
</html>
HTML
  echo "Publishing $file ($size) with its download page."
}

case "$kind" in
  site) build_site ;;
  android) build_android ;;
  *) echo "SITE_KIND must be site or android, not '$kind'."; exit 1 ;;
esac
