#!/bin/bash

export AWS_DEFAULT_REGION="ap-southeast-1"

# Set the output directory
read -p "Enter the output folder: " OUTPUT_DIR
# Ensure the output directory exists
mkdir -p "$OUTPUT_DIR"

# Prompt for prefix (optional)
read -p "Enter the prefix to filter secrets (leave empty to export all): " PREFIX

# List secrets with the given prefix
echo "Fetching list of secrets..."
if [ -z "$PREFIX" ]; then
  SECRET_LIST=$(aws secretsmanager list-secrets --query "SecretList[].Name" --output json)
else
  SECRET_LIST=$(aws secretsmanager list-secrets --filter Key="name",Values="$PREFIX" --query "SecretList[].Name" --output json)
fi

# Check if jq is available
if ! command -v jq &> /dev/null; then
  echo "Error: jq is required but not installed. Please install jq to use this script."
  exit 1
fi

# Count secrets
SECRET_COUNT=$(echo "$SECRET_LIST" | jq '. | length' 2>/dev/null)

if [ -z "$SECRET_COUNT" ] || [ "$SECRET_COUNT" -eq 0 ]; then
  echo "No secrets found with the prefix '$PREFIX'."
  exit 0
fi

echo "Found $SECRET_COUNT secret(s) to export."

# Loop through each secret by index
for i in $(seq 0 $((SECRET_COUNT - 1))); do
  # Extract secret name by index
  SECRET_NAME=$(echo "$SECRET_LIST" | jq -r ".[$i]" 2>/dev/null)
  
  # Skip if extraction failed
  if [ -z "$SECRET_NAME" ] || [ "$SECRET_NAME" = "null" ]; then
    continue
  fi
  
  echo "Exporting secret [$((i+1))/$SECRET_COUNT]: $SECRET_NAME"

  # Fetch the secret value using JSON output to preserve formatting
  SECRET_JSON=$(aws secretsmanager get-secret-value --secret-id "$SECRET_NAME" --output json 2>/dev/null)

  if [ $? -eq 0 ]; then
    # Extract the SecretString and check if it's valid JSON
    SECRET_VALUE=$(echo "$SECRET_JSON" | jq -r '.SecretString' 2>/dev/null)
    
    if [ $? -ne 0 ] || [ -z "$SECRET_VALUE" ]; then
      echo "Warning: Failed to extract secret value for: $SECRET_NAME"
      continue
    fi
    
    # Sanitize the secret name to ensure it is a valid filename
    SAFE_SECRET_NAME=$(echo "$SECRET_NAME" | sed 's/[^a-zA-Z0-9._-]/_/g')
    OUTPUT_FILE="$OUTPUT_DIR/$SAFE_SECRET_NAME.txt"
    
    # Check if the secret value is JSON and pretty-print it with sorted keys
    if echo "$SECRET_VALUE" | jq empty 2>/dev/null; then
      # It's valid JSON, pretty-print with keys sorted alphabetically (-S flag)
      echo "$SECRET_VALUE" | jq -S '.' > "$OUTPUT_FILE"
      echo "  ✓ Exported (formatted JSON, keys sorted alphabetically) to: $OUTPUT_FILE"
    else
      # Not JSON, write as-is
      printf '%s\n' "$SECRET_VALUE" > "$OUTPUT_FILE"
      echo "  ✓ Exported (plain text) to: $OUTPUT_FILE"
    fi
  else
    echo "  ✗ Failed to fetch secret: $SECRET_NAME (check permissions and secret name)"
  fi
done

echo "Secrets export completed. Files are stored in the '$OUTPUT_DIR' directory."
