#!/bin/bash

# ══════════════════════════════════════════════════════════════════════
# Setup Scheduler for Automated Sync
# ══════════════════════════════════════════════════════════════════════
#
# Installs a cron job (Linux/macOS) or Windows Task Scheduler
# to run sync-auto-detect.sh at a configurable interval.
#
# Usage:
#   ./sync-scheduler-setup.sh install    # Install scheduler
#   ./sync-scheduler-setup.sh uninstall  # Remove scheduler
#   ./sync-scheduler-setup.sh status     # Check scheduler status
#
# ══════════════════════════════════════════════════════════════════════

set -euo pipefail

# ── Configuration ──────────────────────────────────────────────────────
SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
SYNC_SCRIPT="$SCRIPT_DIR/sync-auto-detect.sh"
LOG_FILE="$HOME/logs/sync-cron.log"
CRON_IDENTIFIER="# sync-auto-detect-tsp-shiphats"

# Schedule: Every 10 minutes (configurable)
# For Linux/macOS cron: minute hour day month weekday
CRON_SCHEDULE="*/10 * * * *"

# For Windows Task Scheduler
WIN_TASK_NAME="Sync-Auto-TSP-SHIPHATS-PROD"
WIN_INTERVAL=10  # minutes

# ── Functions ──────────────────────────────────────────────────────────

log() {
  echo "[$(date '+%Y-%m-%d %H:%M:%S')] $*"
}

detect_os() {
  if [[ "$OSTYPE" == "linux-gnu"* ]]; then
    echo "linux"
  elif [[ "$OSTYPE" == "darwin"* ]]; then
    echo "macos"
  elif [[ "$OSTYPE" == "cygwin" ]] || [[ "$OSTYPE" == "msys" ]]; then
    echo "windows"
  else
    echo "unknown"
  fi
}

# ── Linux/macOS: Cron ─────────────────────────────────────────────────

install_cron() {
  log "Installing cron job..."

  # Ensure script is executable
  chmod +x "$SYNC_SCRIPT"

  # Ensure log directory
  mkdir -p "$(dirname "$LOG_FILE")"

  # Build cron entry
  local CRON_CMD="$CRON_SCHEDULE $SYNC_SCRIPT --cron >> $LOG_FILE 2>&1 $CRON_IDENTIFIER"

  # Check if already installed
  if crontab -l 2>/dev/null | grep -q "$CRON_IDENTIFIER"; then
    log "Cron job already exists. Updating..."
    # Remove old entry
    crontab -l 2>/dev/null | grep -v "$CRON_IDENTIFIER" | crontab -
  fi

  # Add new cron entry
  (crontab -l 2>/dev/null; echo "$CRON_CMD") | crontab -

  log "Cron job installed successfully."
  log "Schedule: $CRON_SCHEDULE"
  log "Script: $SYNC_SCRIPT"
  log "Log: $LOG_FILE"
  echo ""
  echo "Current crontab:"
  crontab -l | grep "$CRON_IDENTIFIER"
}

uninstall_cron() {
  log "Removing cron job..."

  if crontab -l 2>/dev/null | grep -q "$CRON_IDENTIFIER"; then
    crontab -l | grep -v "$CRON_IDENTIFIER" | crontab -
    log "Cron job removed."
  else
    log "No cron job found."
  fi
}

status_cron() {
  echo "=== Cron Scheduler Status ==="
  echo ""

  if crontab -l 2>/dev/null | grep -q "$CRON_IDENTIFIER"; then
    echo "Status: INSTALLED"
    echo ""
    echo "Entry:"
    crontab -l | grep "$CRON_IDENTIFIER"
  else
    echo "Status: NOT INSTALLED"
  fi

  echo ""
  echo "=== Recent Logs ==="
  if [ -f "$LOG_FILE" ]; then
    tail -20 "$LOG_FILE"
  else
    echo "No logs found."
  fi

  echo ""
  echo "=== Sync State ==="
  if [ -d "$HOME/.sync-state" ]; then
    for state_file in "$HOME/.sync-state"/*.last-sync; do
      if [ -f "$state_file" ]; then
        local app_name
        app_name=$(basename "$state_file" .last-sync)
        local last_commit
        last_commit=$(cat "$state_file")
        echo "  $app_name: last synced commit ${last_commit:0:8}"
      fi
    done
  else
    echo "  No sync state found (first run pending)."
  fi
}

# ── macOS: launchd (Alternative to Cron) ──────────────────────────────

install_launchd() {
  local PLIST_NAME="com.tsp.sync-auto-detect"
  local PLIST_PATH="$HOME/Library/LaunchAgents/${PLIST_NAME}.plist"

  log "Installing launchd agent (macOS)..."

  chmod +x "$SYNC_SCRIPT"
  mkdir -p "$(dirname "$LOG_FILE")"
  mkdir -p "$HOME/Library/LaunchAgents"

  cat > "$PLIST_PATH" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>Label</key>
    <string>${PLIST_NAME}</string>
    <key>ProgramArguments</key>
    <array>
        <string>/bin/bash</string>
        <string>${SYNC_SCRIPT}</string>
        <string>--cron</string>
    </array>
    <key>StartInterval</key>
    <integer>600</integer>
    <key>StandardOutPath</key>
    <string>${LOG_FILE}</string>
    <key>StandardErrorPath</key>
    <string>${LOG_FILE}</string>
    <key>RunAtLoad</key>
    <true/>
    <key>EnvironmentVariables</key>
    <dict>
        <key>PATH</key>
        <string>/usr/local/bin:/usr/bin:/bin:/usr/sbin:/sbin</string>
    </dict>
</dict>
</plist>
EOF

  launchctl unload "$PLIST_PATH" 2>/dev/null || true
  launchctl load "$PLIST_PATH"

  log "launchd agent installed: $PLIST_PATH"
  log "Interval: every 600 seconds (10 minutes)"
}

uninstall_launchd() {
  local PLIST_NAME="com.tsp.sync-auto-detect"
  local PLIST_PATH="$HOME/Library/LaunchAgents/${PLIST_NAME}.plist"

  log "Removing launchd agent..."

  if [ -f "$PLIST_PATH" ]; then
    launchctl unload "$PLIST_PATH" 2>/dev/null || true
    rm -f "$PLIST_PATH"
    log "launchd agent removed."
  else
    log "No launchd agent found."
  fi
}

# ── Windows: Task Scheduler ───────────────────────────────────────────

install_windows() {
  log "Installing Windows Task Scheduler job..."

  schtasks //CREATE \
    //TN "$WIN_TASK_NAME" \
    //TR "bash \"$SYNC_SCRIPT\" --cron" \
    //SC MINUTE \
    //MO "$WIN_INTERVAL" \
    //F

  log "Task '$WIN_TASK_NAME' created (every $WIN_INTERVAL minutes)."
}

uninstall_windows() {
  log "Removing Windows Task Scheduler job..."

  schtasks //DELETE //TN "$WIN_TASK_NAME" //F 2>/dev/null || true
  log "Task '$WIN_TASK_NAME' removed."
}

status_windows() {
  echo "=== Windows Task Scheduler Status ==="
  schtasks //QUERY //TN "$WIN_TASK_NAME" 2>/dev/null || echo "Task not found."
}

# ── Main ──────────────────────────────────────────────────────────────

main() {
  local action="${1:-status}"
  local os
  os=$(detect_os)

  echo "OS detected: $os"
  echo ""

  case "$action" in
    install)
      case "$os" in
        linux)
          install_cron
          ;;
        macos)
          echo "Choose scheduler:"
          echo "  1) cron (simple, traditional)"
          echo "  2) launchd (macOS native, recommended)"
          read -p "Enter choice [2]: " choice
          choice="${choice:-2}"
          if [ "$choice" = "1" ]; then
            install_cron
          else
            install_launchd
          fi
          ;;
        windows)
          install_windows
          ;;
        *)
          echo "Unsupported OS for automatic scheduler setup."
          echo "Please manually configure a scheduler to run:"
          echo "  $SYNC_SCRIPT --cron"
          exit 1
          ;;
      esac
      ;;
    uninstall)
      case "$os" in
        linux)   uninstall_cron ;;
        macos)   uninstall_cron; uninstall_launchd ;;
        windows) uninstall_windows ;;
      esac
      ;;
    status)
      case "$os" in
        linux|macos) status_cron ;;
        windows)     status_windows ;;
      esac
      ;;
    *)
      echo "Usage: $0 {install|uninstall|status}"
      exit 1
      ;;
  esac
}

main "$@"
