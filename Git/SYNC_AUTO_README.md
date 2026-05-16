# Automated Code Sync: TSP GitLab → SHIPHATS GitLab

Automatically sync code when `deploy/prod-rel-YYYYMMDD` branches are updated in TSP repos to `r1/sync-prod` in SHIPHATS repos.

> **Constraint:** The CI runner does NOT have network access to `sgts.gitlab-dedicated.com`.
> Only a specific licensed laptop can access both TSP GitLab and SHIPHATS GitLab.
> Therefore, the sync process **must run on that laptop**.

---

## Approaches

### 1. Smart Polling Script + Windows Scheduler — **Recommended**

The sync script runs on the licensed laptop via Windows Task Scheduler. It auto-detects
the latest `deploy/prod-rel-YYYYMMDD` branch and only syncs when new commits are found.

**How it works:**
```
Windows Scheduler (every N min)
  → sync-auto-detect.sh --cron
    → Fetch TSP repos
    → Auto-detect latest deploy/prod-rel-* branch
    → Compare commit hash with last synced state
    → If changed: robocopy files → commit → push to SHIPHATS
    → Notify via Google Chat webhook
```

**Setup:**
```bash
# 1. Edit sync-auto-detect.sh to update:
#    - SOURCE_DIR, REMOTE_DIR paths
#    - Git identity (TSP_USER_NAME, SHIP_USER_NAME, etc.)
#    - GPG key settings
#    - list_app[] with your repositories
#    - Webhook settings (optional)

# 2. Test with dry run
./sync-auto-detect.sh --dry-run

# 3. Test actual sync
./sync-auto-detect.sh --force

# 4. Install scheduler (choose one):

# Option A: Windows Task Scheduler (for the licensed laptop)
./sync-scheduler-setup.sh install
# Or directly via .bat:
sync-windows-scheduler-auto.bat

# Option B: Cron/launchd (if running on Linux/macOS)
./sync-scheduler-setup.sh install
```

**Commands:**
```bash
./sync-auto-detect.sh                 # Interactive mode
./sync-auto-detect.sh --cron          # Non-interactive (for scheduler)
./sync-auto-detect.sh --dry-run       # Preview without changes
./sync-auto-detect.sh --force         # Force sync even if up-to-date

./sync-scheduler-setup.sh install     # Install scheduler (cron/launchd/schtasks)
./sync-scheduler-setup.sh uninstall   # Remove scheduler
./sync-scheduler-setup.sh status      # Check scheduler & sync state
```

**Pros:** Works immediately, no infra changes, runs on the licensed laptop  
**Cons:** Not real-time (delay = polling interval, default every 10 minutes)

---

### 2. CI/CD Notification + Laptop Polling — **Hybrid** (Optional Enhancement)

Since the CI runner CAN access TSP GitLab (just not SHIPHATS), it can still serve as a
**push notification** to alert you (via Google Chat) the moment code is pushed to
`deploy/prod-rel-*`. The laptop scheduler then picks it up on the next poll cycle.

**How it works:**
```
Push to deploy/prod-rel-*
  ├─→ GitLab CI triggers → Sends Google Chat notification (instant alert)
  └─→ Laptop scheduler polls every 10 min → Detects change → Syncs to SHIPHATS
```

**Setup:**
1. Copy `.gitlab-ci-sync.yml` as `.gitlab-ci.yml` in each TSP repository
2. Configure **one** CI/CD Variable in GitLab → Settings → CI/CD → Variables:

| Variable | Description | Required |
|---|---|---|
| `GOOGLE_CHAT_WEBHOOK` | Google Chat webhook URL for push notifications | Yes |

**Pros:** Instant awareness of pushes; laptop catches up within minutes  
**Cons:** Still not real-time sync (depends on laptop poll interval)

> **Note:** The CI pipeline only sends notifications. It does NOT perform the sync.
> The actual sync is handled by `sync-auto-detect.sh` running on the laptop.

---

### Why Not Full CI/CD Sync?

The GitLab CI runner does not have network access to `sgts.gitlab-dedicated.com` (SHIPHATS GitLab).
Only the specific licensed laptop can reach both GitLab instances. Until network access is
granted to the CI runner, the laptop-based polling approach is the only viable automation.

If CI runner network access is granted in the future, the full CI/CD sync pipeline
(stage: sync in `.gitlab-ci-sync.yml`) can be re-enabled.

---

## Files

| File | Description |
|---|---|
| `sync-auto-detect.sh` | Smart polling sync script with auto branch detection and lock file |
| `sync-scheduler-setup.sh` | Cross-platform scheduler installer (cron/launchd/schtasks) |
| `sync-windows-scheduler-auto.bat` | Windows Task Scheduler setup for the licensed laptop |
| `.gitlab-ci-sync.yml` | GitLab CI/CD pipeline — **notification only** (alerts on push) |
| `sync-repo-medics-prod.sh` | Original manual sync script (reference) |
| `sync-windows-schduler-medics-prod.bat` | Original Windows scheduler (reference) |

## Key Improvements Over Manual Script

| Feature | Manual (`sync-repo-medics-prod.sh`) | Auto (`sync-auto-detect.sh`) |
|---|---|---|
| Branch detection | Hardcoded `deploy/prod-rel-20260318` | Auto-detects latest `deploy/prod-rel-*` |
| Change detection | Checks `git status -uno` | Tracks last synced commit hash |
| Redundant syncs | May re-sync unchanged code | Skips if no new commits |
| Concurrent runs | No protection | Lock file prevents overlap |
| Dry run | Not supported | `--dry-run` flag |
| Force sync | Not supported | `--force` flag |
| Logging | Minimal | Structured with timestamps |
| Error handling | Basic | `set -euo pipefail` + per-app error tracking |
| Scheduler | Windows-only `.bat` (hardcoded) | Cross-platform + auto-detect `.bat` |

## Architecture

```
┌─────────────────────────────────┐
│         TSP GitLab              │
│  deploy/prod-rel-YYYYMMDD       │
└──────────────┬──────────────────┘
               │
       ┌───────┴────────────────────────┐
       │                                 │
  [CI Runner]                    [Licensed Laptop]
  (TSP network only)            (TSP + SHIPHATS network)
       │                                 │
  Sends Google Chat              Windows Task Scheduler
  notification on push           polls every 10 minutes
  (optional)                            │
       │                                 │
       └──────── You get notified ───────┘
                                         │
                                         ▼
                              ┌──────────────────────┐
                              │  sync-auto-detect.sh  │
                              │  1. Fetch TSP remote   │
                              │  2. Detect branch      │
                              │  3. Check commit hash  │
                              │  4. robocopy files     │
                              │  5. Commit & push      │
                              │  6. Notify webhook     │
                              └──────────┬─────────────┘
                                         │
                                         ▼
                          ┌──────────────────────────────────┐
                          │        SHIPHATS GitLab           │
                          │        r1/sync-prod              │
                          └──────────────────────────────────┘
```

## State Tracking

The polling script stores sync state in `~/.sync-state/`:
```
~/.sync-state/
  ├── applications.last-sync          # Contains last synced commit hash
  ├── share-medics-insights.last-sync
  └── share-medics-smdr.last-sync
```

A lock file at `~/.sync-state/.sync.lock` prevents concurrent scheduler runs.

Logs are stored in `~/logs/`:
```
~/logs/
  ├── sync-auto.log     # Main sync log
  ├── sync-cron.log     # Scheduler output
  └── CHANGES.log       # Commit history
```
