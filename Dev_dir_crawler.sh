#!/bin/bash

# ================================================================
# 🌀 Auto Git + GitHub Sync Script
# Scans for *_current/ directories up to 3 levels deep,
# initializes missing git repos, and syncs them to GitHub.
# ================================================================

set -euo pipefail
IFS=$'\n\t'

# ---------- Styling & Logging ----------
GREEN="\033[1;32m"
YELLOW="\033[1;33m"
RED="\033[1;31m"
BLUE="\033[1;34m"
GRAY="\033[0;37m"
RESET="\033[0m"

log() { echo -e "${GRAY}[$(date +'%H:%M:%S')]${RESET} $*"; }
info() { echo -e "${BLUE}ℹ️  $*${RESET}"; }
ok() { echo -e "${GREEN}✅ $*${RESET}"; }
warn() { echo -e "${YELLOW}⚠️  $*${RESET}"; }
err() { echo -e "${RED}❌ $*${RESET}" >&2; }

# ---------- Config ----------
ROOT_DIR="/home/kaz/Dev"
LEVEL=3
FILTER="_current/"

# ---------- Main Logic ----------
log "🔍 Scanning '$ROOT_DIR' for directories containing '$FILTER' (depth=$LEVEL)..."

mapfile -t dirs < <(
  eza --tree --absolute --level "$LEVEL" "$ROOT_DIR" |
    grep -E "$FILTER" |
    awk '{print $NF}' |
    sort -u
)

if [ ${#dirs[@]} -eq 0 ]; then
  warn "No directories found matching pattern '$FILTER'."
  exit 0
fi

log "📁 Found ${#dirs[@]} directories to process."

for line in "${dirs[@]}"; do
  echo # blank line for readability
  info "🚀 Processing: ${line}"

  # ---- Check if directory exists ----
  if [ ! -d "$line" ]; then
    warn "Skipping — directory not found: $line"
    continue
  fi

  # ---- Initialize Git if needed ----
  if [ ! -d "$line/.git" ]; then
    warn "No .git directory found."
    git init "$line" >/dev/null
    ok "Initialized new git repo at: $(basename "$line")"
  else
    ok "Git repository already initialized."
  fi

  cd "$line" || {
    err "Failed to enter $line"
    continue
  }

  # ---- Stage and commit changes ----
  git add . >/dev/null 2>&1 || warn "Nothing to add."
  if git diff --cached --quiet; then
    info "No new changes to commit."
  else
    git commit -m "auto generated sync ♻️ commit" >/dev/null 2>&1
    ok "Committed local changes."
  fi

  # ---- Check for GitHub remote ----
  if ! git remote | grep -q origin; then
    warn "No remote 'origin' found. Creating GitHub repo..."
    gh repo create "$(basename "$PWD")" --source=. --public --push >/dev/null 2>&1 &&
      ok "Repo '$(basename "$PWD")' created and pushed to GitHub." ||
      err "Failed to create GitHub repo."
  else
    info "Pushing updates to existing GitHub repo..."
    git push origin --all >/dev/null 2>&1 && ok "All branches pushed successfully." || err "Push failed."
  fi
done

echo
ok "✨ All repositories processed successfully!"
