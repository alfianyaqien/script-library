#!/bin/bash

# ══════════════════════════════════════════════════════════════════════
# Automated Code Sync: TSP GitLab → SHIPHATS GitLab
# ══════════════════════════════════════════════════════════════════════
#
# Auto-detects the latest `deploy/prod-rel-YYYYMMDD` branch from TSP
# repos and syncs to SHIPHATS repos on `r1/sync-prod` branch.
#
# Features:
#   - Auto-detects latest deploy/prod-rel-* branch (no more hardcoding)
#   - Tracks last synced commit to avoid redundant syncs
#   - Supports both directory-based and remote-based sync methods
#   - Cross-platform: Linux, macOS, Windows (MSYS/Cygwin)
#   - Webhook notifications (Google Chat)
#   - GPG commit signing
#
# Usage:
#   ./sync-auto-detect.sh                    # Interactive mode
#   ./sync-auto-detect.sh --cron             # Non-interactive (for scheduler)
#   ./sync-auto-detect.sh --dry-run          # Preview without syncing
#   ./sync-auto-detect.sh --force            # Force sync even if up-to-date
#
# Requirements: git, rsync (Linux/macOS) or robocopy (Windows)
#
# ══════════════════════════════════════════════════════════════════════

set -euo pipefail

# ── Runtime Flags ──────────────────────────────────────────────────────
CRON_MODE=false
DRY_RUN=false
FORCE_SYNC=false

for arg in "$@"; do
  case "$arg" in
    --cron)    CRON_MODE=true ;;
    --dry-run) DRY_RUN=true ;;
    --force)   FORCE_SYNC=true ;;
    --help|-h)
      echo "Usage: $0 [--cron] [--dry-run] [--force]"
      echo "  --cron     Non-interactive mode (for schedulers)"
      echo "  --dry-run  Preview what would be synced without making changes"
      echo "  --force    Force sync even if no changes detected"
      exit 0
      ;;
    *)
      echo "Unknown argument: $arg"
      exit 1
      ;;
  esac
done

# ── Configuration ──────────────────────────────────────────────────────
# Directories
SOURCE_DIR="C:/Users/MuhammadAlfianNurulY/Documents/Projects/HSA-SHARE/TSP-PROD/medics"
REMOTE_DIR="C:/Users/MuhammadAlfianNurulY/Documents/Projects/HSA-SHARE/SHIP-SYNC-PROD"
LOG_DIR="$HOME/logs"
STATE_DIR="$HOME/.sync-state"
LOCK_FILE="$HOME/.sync-state/.sync.lock"

# Branch patterns
TSP_BRANCH_PATTERN="deploy/prod-rel-"
SHIP_BRANCH="r1/sync-prod"

# Git identity
TSP_USER_NAME="alfian_yaqien"
TSP_USER_EMAIL="alfian_yaqien@thesoftwarepractice.com"
SHIP_USER_NAME="muhammad_alfian_nurul_yaqien"
SHIP_USER_EMAIL="alfian_yaqien@thesoftwarepractice.com"

# GPG
GPG_PROGRAM=$(which gpg 2>/dev/null) || GPG_PROGRAM="C:\Program Files (x86)\GnuPG\bin"
GPG_INSTALL=false
SIGN_ID="8C453F130D4D9EDA"
GPG_PASSPHRASE=""

# Sync method
USE_DIRECTORY=true
TEST=false

# Webhook
WEBHOOK_SPACE=""
WEBHOOK_API_KEY=""

# Exclude patterns for file sync
EXCLUDE_DIRS=(".git" "lib" "scripts" "helm" "dev_config" "solution-filters")
EXCLUDE_FILES=(".gitlab-ci.yml" ".gitmodules" "nuget.config" "Dockerfile")

# Predefined Data (populated at runtime)
COMMIT_MESSAGE=""
SOURCE_REPO=""
TARGET_REPO=""
TSP_BRANCH=""

# ── Repository List ────────────────────────────────────────────────────
# Format: "app_name=origin:<tsp_repo_url> upstream:<shiphats_repo_url>"
list_app=(
    "applications=origin:git@git.tsp.dev:hsa-share/medics/applications.git upstream:git@sgts.gitlab-dedicated.com:wog/hsa/hsa---ship-hats-2.0/hsa-share/medics/share-medics-applications.git"
    # "share-medics-insights=origin:git@git.tsp.dev:hsa-share/medics/share-medics-insights.git upstream:git@sgts.gitlab-dedicated.com:wog/hsa/hsa---ship-hats-2.0/hsa-share/medics/share-medics-insights.git"
    # "share-medics-smdr=origin:git@git.tsp.dev:hsa-share/medics/share-medics-smdr.git upstream:git@sgts.gitlab-dedicated.com:wog/hsa/hsa---ship-hats-2.0/hsa-share/medics/share-medics-smdr.git"
)

# ── Utility Functions ──────────────────────────────────────────────────

log() {
  local level="$1"
  shift
  local timestamp
  timestamp=$(date "+%Y-%m-%d %H:%M:%S")
  echo -e "[$timestamp] [$level] $*"
  echo "[$timestamp] [$level] $*" >> "$LOG_DIR/sync-auto.log"
}

log_info()  { log "INFO"  "$@"; }
log_warn()  { log "WARN"  "$@"; }
log_error() { log "ERROR" "$@"; }
log_ok()    { log "OK"    "$@"; }

ensure_dirs() {
  mkdir -p "$LOG_DIR"
  mkdir -p "$STATE_DIR"
}

# ── Lock File ──────────────────────────────────────────────────────────
# Prevents concurrent scheduler runs from overlapping

acquire_lock() {
  if [ -f "$LOCK_FILE" ]; then
    local lock_pid
    lock_pid=$(cat "$LOCK_FILE" 2>/dev/null)
    # Check if the process is still running
    if kill -0 "$lock_pid" 2>/dev/null; then
      log_warn "Another sync is already running (PID: $lock_pid). Exiting."
      exit 0
    else
      log_warn "Stale lock file found (PID: $lock_pid no longer running). Removing."
      rm -f "$LOCK_FILE"
    fi
  fi
  echo $$ > "$LOCK_FILE"
  log_info "Lock acquired (PID: $$)"
}

release_lock() {
  rm -f "$LOCK_FILE" 2>/dev/null
  log_info "Lock released."
}

# Ensure lock is released on exit (normal, error, or signal)
trap release_lock EXIT INT TERM

# ── Branch Detection ───────────────────────────────────────────────────
# Auto-detect the latest deploy/prod-rel-YYYYMMDD branch from remote

detect_latest_branch() {
  local repo_dir="$1"

  log_info "Detecting latest '${TSP_BRANCH_PATTERN}*' branch..."

  cd "$repo_dir"
  git fetch --prune origin 2>/dev/null

  # List remote branches matching the pattern, extract date suffix, sort descending
  local latest_branch
  latest_branch=$(
    git branch -r --list "origin/${TSP_BRANCH_PATTERN}*" \
    | sed 's|^[[:space:]]*origin/||' \
    | grep -E "^${TSP_BRANCH_PATTERN}[0-9]{8}$" \
    | sort -t'-' -k4 -rn \
    | head -n 1
  )

  if [ -z "$latest_branch" ]; then
    log_error "No branch matching '${TSP_BRANCH_PATTERN}YYYYMMDD' found in remote."
    return 1
  fi

  log_info "Detected branch: $latest_branch"
  echo "$latest_branch"
}

# ── State Tracking ─────────────────────────────────────────────────────
# Track last synced commit per app to avoid redundant syncs

get_state_file() {
  local app_name="$1"
  echo "$STATE_DIR/${app_name}.last-sync"
}

get_last_synced_commit() {
  local state_file
  state_file=$(get_state_file "$1")
  if [ -f "$state_file" ]; then
    cat "$state_file"
  else
    echo ""
  fi
}

save_synced_commit() {
  local app_name="$1"
  local commit_hash="$2"
  local state_file
  state_file=$(get_state_file "$app_name")
  echo "$commit_hash" > "$state_file"
  log_info "Saved sync state: $app_name -> $commit_hash"
}

# ── Change Detection ───────────────────────────────────────────────────

has_changes() {
  local app_name="$1"
  local repo_dir="$2"
  local branch="$3"

  cd "$repo_dir"
  git fetch --prune origin 2>/dev/null

  local current_commit
  current_commit=$(git rev-parse "origin/$branch" 2>/dev/null)

  if [ -z "$current_commit" ]; then
    log_warn "Could not resolve origin/$branch for $app_name"
    return 1
  fi

  local last_synced
  last_synced=$(get_last_synced_commit "$app_name")

  if [ "$FORCE_SYNC" = true ]; then
    log_info "Force sync enabled, skipping change detection."
    return 0
  fi

  if [ "$current_commit" = "$last_synced" ]; then
    log_info "$app_name: No changes since last sync (commit: ${current_commit:0:8})"
    return 1
  fi

  log_info "$app_name: Changes detected (last: ${last_synced:0:8}, current: ${current_commit:0:8})"
  return 0
}

# ── GPG Signing ────────────────────────────────────────────────────────

setup_gpg() {
  if [ "$GPG_INSTALL" = true ]; then
    apt update && apt-get install -y gnupg
  fi

  git config user.signingkey "$SIGN_ID"

  if ! gpgconf --list-dir agent-socket > /dev/null 2>&1; then
    eval "$(gpg-agent --daemon)"
  fi

  git config commit.gpgSign true
}

# ── File Sync (Directory Method) ──────────────────────────────────────

sync_files() {
  local source="$1"
  local app_name="$2"
  local dest="$REMOTE_DIR/$app_name"

  # Build exclude arguments for rsync
  local rsync_excludes=""
  for dir in "${EXCLUDE_DIRS[@]}"; do
    rsync_excludes="$rsync_excludes --exclude=$dir"
  done
  for file in "${EXCLUDE_FILES[@]}"; do
    rsync_excludes="$rsync_excludes --exclude=$file"
  done

  echo -e "\n"
  if [[ "$OSTYPE" == "linux-gnu"* ]]; then
    log_info "Syncing files (Linux rsync)..."
    rsync -av --delete $rsync_excludes "${source}/" "${dest}"
  elif [[ "$OSTYPE" == "cygwin" ]] || [[ "$OSTYPE" == "msys" ]]; then
    log_info "Syncing files (Windows robocopy)..."
    local xd_args=""
    local xf_args=""
    for dir in "${EXCLUDE_DIRS[@]}"; do xd_args="$xd_args \"$dir\""; done
    for file in "${EXCLUDE_FILES[@]}"; do xf_args="$xf_args \"$file\""; done
    eval robocopy "${source}/" "${dest}" /MIR /NFL /NDL /XD $xd_args /XF $xf_args || true
  elif [[ "$OSTYPE" == "darwin"* ]]; then
    log_info "Syncing files (macOS rsync)..."
    rsync -av --delete $rsync_excludes "${source}/" "${dest}"
  else
    log_error "Unknown operating system: $OSTYPE"
    return 1
  fi
  log_ok "File sync complete."
}

# ── Remote Directory Setup ─────────────────────────────────────────────

remote_dir() {
  local source="$1"
  local remote="$2"
  local app_name="$3"

  SOURCE_REPO=$(git remote get-url origin)
  git pull

  COMMIT_MESSAGE=$(git log -1 --format="%h - %B")

  rm -rf "$REMOTE_DIR/$app_name/src"
  mkdir -p "$REMOTE_DIR/$app_name"
  cd "$REMOTE_DIR/$app_name"

  if git remote get-url ship > /dev/null 2>&1; then
    TARGET_REPO=$(git remote get-url ship)
  fi

  git init
  if ! git remote get-url ship > /dev/null 2>&1; then
    git remote add ship "$remote"
  fi
  git fetch -p ship
  git checkout --orphan "$SHIP_BRANCH"
  git reset --hard "ship/$SHIP_BRANCH"

  sync_files "$source" "$app_name"
}

# ── Remote Add Setup ──────────────────────────────────────────────────

remote_add() {
  local origin="$1"
  local upstream="$2"

  log_info "Remote Repository Start..."
  echo "-----------------------------------------------------------------------------------"
  if git remote get-url tsp > /dev/null 2>&1 && git remote get-url ship > /dev/null 2>&1; then
    echo "TSP Repo: $(git remote get-url tsp)"
    echo "SHIP Repo: $(git remote get-url ship)"
  else
    log_info "Adding Repository: ${origin}"
    git remote add tsp "$origin"
    log_info "Adding Repository: ${upstream}"
    git remote add ship "$upstream"
  fi
  echo "-----------------------------------------------------------------------------------"
  log_info "Remote Repository Done"
}

# ── Pre/Post Hooks ────────────────────────────────────────────────────

pre() {
  setup_gpg
  git config user.name "${SHIP_USER_NAME}"
  git config user.email "${SHIP_USER_EMAIL}"
}

post() {
  git config user.name "${TSP_USER_NAME}"
  git config user.email "${TSP_USER_EMAIL}"
}

# ── Commit & Push ─────────────────────────────────────────────────────

do_commit() {
  local NOW
  NOW=$(date +%F)

  echo "-------------------------" >> "$LOG_DIR/CHANGES.log"

  if [ "$USE_DIRECTORY" = false ]; then
    echo "$(date) - Sync-Code Start" >> "$LOG_DIR/CHANGES.log"
    track_repository
    check_sync_status "tsp/${TSP_BRANCH}" "ship/${SHIP_BRANCH}"

    git switch --quiet "$SHIP_BRANCH"
    git pull --quiet tsp "$TSP_BRANCH"

    COMMIT_MESSAGE=$(git log -1 --format="%h - %B")
  fi

  echo "$COMMIT_MESSAGE" >> CHANGES.log

  echo "$(date) - Sync-Code End" >> "$LOG_DIR/CHANGES.log"
  echo "-------------------------" >> "$LOG_DIR/CHANGES.log"

  if [ "$DRY_RUN" = true ]; then
    log_info "[DRY RUN] Would commit: SYNC - $NOW - $COMMIT_MESSAGE"
    return 0
  fi

  if [ "$USE_DIRECTORY" = false ]; then
    if git log "$SHIP_BRANCH" --oneline | grep -q "${COMMIT_MESSAGE}"; then
      log_info "$SHIP_BRANCH up to date"
    else
      git add .
      git restore --staged logs 2>/dev/null || true
      git commit -S -m "SYNC - $NOW - $COMMIT_MESSAGE"
      git push ship
    fi
  else
    git add .
    git commit -m "SYNC - $NOW - $COMMIT_MESSAGE"
    git push --set-upstream ship "$SHIP_BRANCH"
    send_webhook "${COMMIT_MESSAGE}"
  fi
}

# ── Track Repository ──────────────────────────────────────────────────

track_repository() {
  log_info "Check Branch Availability Start..."
  echo "-----------------------------------------------------------------------------------"
  if git show-ref --verify "refs/heads/${TSP_BRANCH}" > /dev/null 2>&1 \
     && git show-ref --verify "refs/heads/${SHIP_BRANCH}" > /dev/null 2>&1; then
    echo "Branches exist locally."
  else
    log_info "Tracking: tsp/${TSP_BRANCH}"
    git checkout --track -q "tsp/${TSP_BRANCH}"
    log_info "Tracking: ship/${SHIP_BRANCH}"
    git checkout --track -q "ship/${SHIP_BRANCH}"
  fi
  echo "-----------------------------------------------------------------------------------"
  log_info "Check Branch Availability Done"
}

# ── Check Sync Status ─────────────────────────────────────────────────

check_sync_status() {
  local origin="$1"
  local upstream="$2"

  log_info "Check Sync Status Start..."
  echo "-----------------------------------------------------------------------------------"
  if git diff --quiet --no-merges "${upstream}...${origin}"; then
    log_info "No differences between origin and upstream, nothing to update"
    echo "-----------------------------------------------------------------------------------"
    log_ok "Sync Code is Done (already in sync)"
    return 1
  fi
  echo "-----------------------------------------------------------------------------------"
  return 0
}

# ── Webhook Notification ──────────────────────────────────────────────

send_webhook() {
  local message="$1"

  local CHAT_WEBHOOK="https://chat.googleapis.com/v1/spaces/${WEBHOOK_SPACE}/messages?key=${WEBHOOK_API_KEY}"

  if [ -z "$WEBHOOK_SPACE" ] || [ -z "$WEBHOOK_API_KEY" ]; then
    log_warn "Webhook not configured, skipping notification."
    return 0
  fi

  local SYNC_NOTIFY_MESSAGE
  SYNC_NOTIFY_MESSAGE=$(cat <<EOF
{
  "text": " *[PROD]* \n New commit from TSP Gitlab was pushed to SHIP HATS Gitlab. \n\n *message*: \`${message}\` \n\n *source_repository*: \`${SOURCE_REPO}\` \n *target_repository*: \`${TARGET_REPO}\`\n *source_branch*: \`${TSP_BRANCH}\` \n *target_branch*: \`${SHIP_BRANCH}\` \n \n *status*: Synced  "
}
EOF
  )

  log_info "Sending webhook notification..."
  curl -s -H 'Content-Type: application/json' -H 'charset=UTF-8' \
       -X POST "${CHAT_WEBHOOK}" --data "${SYNC_NOTIFY_MESSAGE}" > /dev/null 2>&1 || true
}

# ── Job Orchestrator ──────────────────────────────────────────────────

job() {
  local CURRENT_BRANCH
  CURRENT_BRANCH=$(git branch --show-current)

  pre

  if [ "$USE_DIRECTORY" = false ]; then
    git fetch -p --all
  fi

  do_commit

  git switch "$CURRENT_BRANCH" 2>/dev/null || true
  post
}

# ══════════════════════════════════════════════════════════════════════
# Main Entry Point
# ══════════════════════════════════════════════════════════════════════

main() {
  export MSYS_NO_PATHCONV=1
  export GPG_TTY=$(tty 2>/dev/null || echo "")

  ensure_dirs
  acquire_lock

  log_info "════════════════════════════════════════════════════════"
  log_info "Automated Sync Starting..."
  log_info "Mode: cron=$CRON_MODE dry_run=$DRY_RUN force=$FORCE_SYNC"
  log_info "════════════════════════════════════════════════════════"

  local synced=0
  local skipped=0
  local failed=0

  for i in "${list_app[@]}"; do
    local app_name
    app_name=$(echo "$i" | cut -d'=' -f1)

    local remotes
    remotes=$(echo "$i" | cut -d'=' -f2)

    local origin
    origin=$(echo "$remotes" | cut -d' ' -f1 | cut -d':' -f2-)

    local upstream
    upstream=$(echo "$remotes" | cut -d' ' -f2 | cut -d':' -f2-)

    log_info "──────────────────────────────────────────────────────"
    log_info "Processing: $app_name"
    log_info "  TSP:     $origin"
    log_info "  SHIPHATS: $upstream"

    # Navigate to source repo
    if [ ! -d "${SOURCE_DIR}/${app_name}" ]; then
      log_error "Source directory not found: ${SOURCE_DIR}/${app_name}"
      failed=$((failed + 1))
      continue
    fi

    cd "${SOURCE_DIR}/${app_name}"

    # Auto-detect the latest deploy/prod-rel-* branch
    TSP_BRANCH=$(detect_latest_branch "${SOURCE_DIR}/${app_name}") || {
      log_error "Failed to detect branch for $app_name"
      failed=$((failed + 1))
      continue
    }

    log_info "Using branch: $TSP_BRANCH"

    # Check for changes
    if ! has_changes "$app_name" "${SOURCE_DIR}/${app_name}" "$TSP_BRANCH"; then
      skipped=$((skipped + 1))
      continue
    fi

    if [ "$DRY_RUN" = true ]; then
      log_info "[DRY RUN] Would sync $app_name from $TSP_BRANCH"
      skipped=$((skipped + 1))
      continue
    fi

    # Checkout and prepare
    cd "${SOURCE_DIR}/${app_name}"
    git fetch
    git checkout "$TSP_BRANCH"
    git reset HEAD~1 2>/dev/null || true
    git restore . 2>/dev/null || true
    git clean -fd 2>/dev/null || true

    # Check if behind remote (has updates to pull)
    if git remote update > /dev/null 2>&1 && git status -uno | grep -q 'Your branch is behind'; then
      if [ "$USE_DIRECTORY" = true ]; then
        remote_dir "${SOURCE_DIR}/${app_name}" "$upstream" "$app_name"
      else
        remote_add "$origin" "$upstream"
      fi

      job

      # Save synced commit
      local current_commit
      cd "${SOURCE_DIR}/${app_name}"
      current_commit=$(git rev-parse "origin/$TSP_BRANCH" 2>/dev/null)
      save_synced_commit "$app_name" "$current_commit"

      synced=$((synced + 1))
      log_ok "$app_name synced successfully."
    else
      # Still save state even if up-to-date (first run scenario)
      local current_commit
      current_commit=$(git rev-parse "origin/$TSP_BRANCH" 2>/dev/null)
      save_synced_commit "$app_name" "$current_commit"

      log_info "$app_name: Up-to-date"
      skipped=$((skipped + 1))
    fi
  done

  log_info "════════════════════════════════════════════════════════"
  log_info "Sync Complete: $synced synced, $skipped skipped, $failed failed"
  log_info "════════════════════════════════════════════════════════"
}

main
