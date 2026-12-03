#!/bin/sh
# Deploy the BeatLasso website to Cloudflare Pages (beatlasso.pages.dev).
# Double-click won't work from Finder; run it in Terminal:  sh deploy.sh
# It gets the newest code from GitHub first, then deploys site/ plus functions/.
set -e
cd "$(dirname "$0")"
echo "Getting the newest BeatLasso code…"
git pull --ff-only
echo "Deploying to Cloudflare Pages…"
npx --yes wrangler pages deploy site --project-name beatlasso --branch main --commit-dirty=true
echo "Done: https://beatlasso.pages.dev"
