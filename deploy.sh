#!/bin/sh
# Builds the admin panel and publishes it to https://udaytejach.github.io/aflah-admin/
set -e
cd "$(dirname "$0")"
flutter build web --release --base-href /aflah-admin/
cp build/web/index.html build/web/404.html   # deep links work on GitHub Pages
touch build/web/.nojekyll
TMP=$(mktemp -d)
git clone -q --depth 1 --branch gh-pages https://github.com/udaytejach/aflah-admin.git "$TMP"
find "$TMP" -mindepth 1 -maxdepth 1 ! -name .git -exec rm -rf {} +
cp -R build/web/. "$TMP"/
cd "$TMP"
git add -A
git commit -qm "Deploy $(date '+%Y-%m-%d %H:%M')" || { echo "Nothing changed."; exit 0; }
git push -q origin gh-pages
echo "Deployed — live in about a minute at https://udaytejach.github.io/aflah-admin/"
