#!/bin/bash

# Append key-value pairs from reformatted secret YAML files
# into corresponding configmap.yaml files, sorted alphabetically.
#
# Mapping logic:
#   Configmap folder: {configmap-dir}/{category}/Share.{Name.Parts}/templates/configmap.yaml
#   Secret file:      {secret-dir}/{prefix}-{name-parts-lowercased-hyphenated}.yaml
#
#   Example:
#     Share.Common.AccessControl.Auth.Api
#       -> asm-share-rgrsizapp-common-accesscontrol-auth-api.yaml

# Check if awk is available
if ! command -v awk &> /dev/null; then
  echo "Error: awk is required but not installed."
  exit 1
fi

# Prompt for inputs
read -p "Enter the secret YAML source folder (e.g., 597088036834/secret-rgrs-sorted-yaml-reformat): " SECRET_DIR
read -p "Enter the configmap base folder (e.g., configmap-sources/rgrs): " CONFIGMAP_DIR
read -p "Enter the secret filename prefix (e.g., asm-share-rgrsizapp): " SECRET_PREFIX

# Validate folders
if [ ! -d "$SECRET_DIR" ]; then
  echo "Error: Secret source folder '$SECRET_DIR' does not exist."
  exit 1
fi

if [ ! -d "$CONFIGMAP_DIR" ]; then
  echo "Error: Configmap base folder '$CONFIGMAP_DIR' does not exist."
  exit 1
fi

PROCESSED=0
SKIPPED=0
NOT_FOUND=0

# Iterate over category folders (common, medics, etc.)
for CATEGORY_DIR in "$CONFIGMAP_DIR"/*/; do
  CATEGORY=$(basename "$CATEGORY_DIR")
  echo "=== Category: $CATEGORY ==="

  # Iterate over application folders
  for APP_DIR in "$CATEGORY_DIR"/*/; do
    APP_NAME=$(basename "$APP_DIR")
    CONFIGMAP_FILE="$APP_DIR/templates/configmap.yaml"

    # Check configmap.yaml exists
    if [ ! -f "$CONFIGMAP_FILE" ]; then
      echo "  ✗ No configmap.yaml: $APP_NAME"
      SKIPPED=$((SKIPPED + 1))
      continue
    fi

    # Check configmap has a 'data:' section
    if ! grep -q '^data:' "$CONFIGMAP_FILE"; then
      echo "  ✗ No 'data:' section in configmap: $APP_NAME"
      SKIPPED=$((SKIPPED + 1))
      continue
    fi

    # Convert folder name to secret filename
    # e.g., "Share.Common.AccessControl.Auth.Api" -> "common-accesscontrol-auth-api"
    SECRET_SUFFIX=$(echo "$APP_NAME" | sed 's/^Share\.//' | tr '[:upper:]' '[:lower:]' | tr '.' '-')
    SECRET_FILE="$SECRET_DIR/${SECRET_PREFIX}-${SECRET_SUFFIX}.yaml"

    if [ ! -f "$SECRET_FILE" ]; then
      echo "  ⚠ No secret file for $APP_NAME (expected: $(basename "$SECRET_FILE"))"
      NOT_FOUND=$((NOT_FOUND + 1))
      continue
    fi

    echo "  ► Processing: $APP_NAME"
    echo "    Secret:    $(basename "$SECRET_FILE")"
    echo "    Configmap: $CONFIGMAP_FILE"

    # --- Extract YAML header (everything up to and including 'data:') ---
    HEADER=$(sed -n '1,/^data:/p' "$CONFIGMAP_FILE")

    # --- Extract comments from data section (lines starting with #) ---
    COMMENTS=$(sed '1,/^data:/d' "$CONFIGMAP_FILE" | grep '^[[:space:]]*#')

    # --- Extract existing data key-value pairs (non-comment, non-empty) ---
    EXISTING_KV=$(sed '1,/^data:/d' "$CONFIGMAP_FILE" | grep -v '^[[:space:]]*#' | grep -v '^[[:space:]]*$')

    # --- Merge entries ---
    # Secret entries first (lower priority), then existing configmap entries (higher priority).
    # awk keeps last occurrence of each key, so configmap values win on conflict.
    MERGED=$(
      {
        cat "$SECRET_FILE"
        if [ -n "$EXISTING_KV" ]; then
          printf '%s\n' "$EXISTING_KV"
        fi
      } | awk '
      /^[[:space:]]*$/ { next }
      /^[[:space:]]*#/ { next }
      {
        line = $0
        gsub(/^[[:space:]]+/, "", line)
        idx = index(line, ":")
        if (idx > 0) {
          key = substr(line, 1, idx - 1)
          entries[key] = line
        }
      }
      END {
        for (key in entries) print entries[key]
      }' | LC_ALL=C sort
    )

    # Count merged entries
    if [ -n "$MERGED" ]; then
      TOTAL=$(echo "$MERGED" | wc -l)
    else
      TOTAL=0
    fi

    # --- Write updated configmap ---
    {
      printf '%s\n' "$HEADER"
      if [ -n "$COMMENTS" ]; then
        printf '%s\n' "$COMMENTS"
      fi
      if [ -n "$MERGED" ]; then
        echo "$MERGED" | sed 's/^/  /'
      fi
    } > "$CONFIGMAP_FILE"

    echo "    ✓ $TOTAL entries (sorted alphabetically)"
    PROCESSED=$((PROCESSED + 1))
  done
done

echo ""
echo "Complete: $PROCESSED updated, $NOT_FOUND no matching secret, $SKIPPED skipped."
