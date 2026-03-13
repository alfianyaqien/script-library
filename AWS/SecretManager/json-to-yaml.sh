#!/bin/bash

# Convert secret files from JSON format to flattened YAML format
# Nested keys are joined with __ separator (e.g. TLS__CertificatePath)
# Array items use numeric indices (e.g. AllowedFileExtensions__0)
# All values are double-quoted
# Requires: jq

# Check if jq is available
if ! command -v jq &> /dev/null; then
  echo "Error: jq is required but not installed. Please install jq to use this script."
  exit 1
fi

# Prompt for source folder
read -p "Enter the source folder (containing JSON .txt files): " SOURCE_DIR

# Validate source folder
if [ ! -d "$SOURCE_DIR" ]; then
  echo "Error: Source folder '$SOURCE_DIR' does not exist."
  exit 1
fi

# Prompt for destination folder
read -p "Enter the destination folder (for YAML output): " DEST_DIR

# Ensure the destination directory exists
mkdir -p "$DEST_DIR"

# Count files
FILE_COUNT=$(find "$SOURCE_DIR" -maxdepth 1 -name "*.txt" -type f | wc -l)

if [ "$FILE_COUNT" -eq 0 ]; then
  echo "No .txt files found in '$SOURCE_DIR'."
  exit 0
fi

echo "Found $FILE_COUNT file(s) to convert."

CONVERTED=0
SKIPPED=0

for FILE in "$SOURCE_DIR"/*.txt; do
  FILENAME=$(basename "$FILE")
  BASENAME="${FILENAME%.txt}"
  OUTPUT_FILE="$DEST_DIR/$BASENAME.yaml"

  # Read file content
  CONTENT=$(cat "$FILE")

  # Check if valid JSON
  if echo "$CONTENT" | jq empty 2>/dev/null; then
    # Flatten nested JSON using __ as separator, convert all values to strings, and output as YAML with double-quoted values
    echo "$CONTENT" | jq -r '
      [paths(scalars) as $p | {
        key: ($p | map(tostring) | join("__")),
        value: (getpath($p) | tostring)
      }] | sort_by(.key) | from_entries | to_entries[] |
      "\(.key): \"\(.value)\""
    ' > "$OUTPUT_FILE"
    echo "  ✓ Converted: $FILENAME -> $BASENAME.yaml"
    CONVERTED=$((CONVERTED + 1))
  else
    echo "  ✗ Skipped (not valid JSON): $FILENAME"
    SKIPPED=$((SKIPPED + 1))
  fi
done

echo ""
echo "Conversion completed: $CONVERTED converted, $SKIPPED skipped."
echo "YAML files are stored in '$DEST_DIR'."
