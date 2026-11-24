#!/usr/bin/env bash
# Update the API on the VPS:  ssh -p 222 admin@38.54.13.87 'bash ~/growth/deploy/deploy.sh'
# Pulls main, installs, builds, applies migrations, syncs reference data, reloads PM2.
set -euo pipefail
export NVM_DIR="$HOME/.nvm"; [ -s "$NVM_DIR/nvm.sh" ] && . "$NVM_DIR/nvm.sh"

cd "$(dirname "$0")/.."
git pull --ff-only origin main

cd server
npm ci --no-audit --no-fund
npx prisma generate
npm run build
npx prisma migrate deploy
node dist/scripts/seed.js

if pm2 describe growth-api >/dev/null 2>&1; then
  pm2 reload ecosystem.config.cjs --update-env
else
  pm2 start ecosystem.config.cjs
fi
pm2 save
sleep 2
curl -fsS http://127.0.0.1:3020/health && echo
