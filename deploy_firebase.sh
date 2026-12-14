#!/bin/sh
# Builds the app and publishes it to Firebase Hosting (site: aflah-admin).
# Live at https://aflah-admin.web.app, and on its custom domain once that is connected.
# deploy.sh still publishes the GitHub Pages copy.
set -e
cd "$(dirname "$0")"
flutter build web --release --base-href /
firebase deploy --only hosting:aflah-admin --project aflahecom
echo "Deployed — live at https://aflah-admin.web.app"
