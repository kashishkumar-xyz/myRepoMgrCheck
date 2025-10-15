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

# ---------- Tracking ----------
declare -A STATUS_GIT STATUS_GH RESULT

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
  echo
  info "🚀 Processing: ${line}"

  dir_name="$(basename "$line")"
  STATUS_GIT["$dir_name"]="—"
  STATUS_GH["$dir_name"]="—"
  RESULT["$dir_name"]="❌ Failed"

  if [ ! -d "$line" ]; then
    warn "Skipping — directory not found: $line"
    continue
  fi

  # ---- Initialize Git if needed ----
  if [ ! -d "$line/.git" ]; then
    warn "No .git directory found."
    if git init "$line" >/dev/null; then
      ok "Initialized new git repo at: $dir_name"
      STATUS_GIT["$dir_name"]="Initialized"
    else
      err "Failed to initialize git repo."
      continue
    fi
  else
    STATUS_GIT["$dir_name"]="Exists"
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

  # ---- Sync with GitHub ----
  if ! git remote | grep -q origin; then
    warn "No remote 'origin' found. Creating GitHub repo..."
    if gh repo create "$dir_name" --source=. --public >/dev/null 2>&1; then
      ok "Repo '$dir_name' created on GitHub."
      git remote add origin git@github.com:kashishkumar-xyz/"$dir_name"
      STATUS_GH["$dir_name"]="Created"
      RESULT["$dir_name"]="✅ Success"
    else
      err "Failed to create GitHub repo."
      STATUS_GH["$dir_name"]="Failed"
    fi
  else
    info "Pushing updates to existing GitHub repo..."
    if git push origin --all >/dev/null 2>&1; then
      ok "All branches pushed successfully."
      STATUS_GH["$dir_name"]="Updated"
      RESULT["$dir_name"]="✅ Success"
    else
      err "Push failed."
      STATUS_GH["$dir_name"]="Push Failed"
    fi
  fi
done

# ---------- Summary Table ----------
echo
echo -e "${BLUE}──────────────────────────────────────────────${RESET}"
echo -e "${BLUE}📊 SUMMARY${RESET}"
echo -e "${BLUE}──────────────────────────────────────────────${RESET}"
printf "%-25s %-15s %-15s %-10s\n" "Directory" "Git" "GitHub" "Result"
echo -e "${GRAY}──────────────────────────────────────────────${RESET}"

for dir in "${!RESULT[@]}"; do
  printf "%-25s %-15s %-15s %-10s\n" \
    "$dir" \
    "${STATUS_GIT[$dir]}" \
    "${STATUS_GH[$dir]}" \
    "${RESULT[$dir]}"
done | sort

echo -e "${BLUE}──────────────────────────────────────────────${RESET}"
ok "✨ All repositories processed."
