#!/bin/bash

# Function to display usage
usage() {
    echo "Usage: $0 <prefix> [--execute]"
    echo ""
    echo "Options:"
    echo "  <prefix>    The prefix to match SQS queue names"
    echo "  --execute   Actually delete the queues (default is dry-run)"
    exit 1
}

# Check if prefix is provided
if [ $# -lt 1 ]; then
    usage
fi

PREFIX="$1"
DRY_RUN=true

# Check for execute flag
if [ "$2" = "--execute" ]; then
    DRY_RUN=false
fi

echo "=========================================="
echo "SQS Queue Deletion Script"
echo "=========================================="
echo "Prefix: $PREFIX"
echo "Mode: $([ "$DRY_RUN" = true ] && echo "DRY RUN" || echo "EXECUTE")"
echo "=========================================="
echo ""

# Get all SQS queues
echo "Searching for SQS queues with prefix '$PREFIX'..."
echo ""

# Fetch all queue URLs
QUEUE_URLS=$(aws sqs list-queues --output json 2>/dev/null | jq -r '.QueueUrls[]? // empty')

if [ -z "$QUEUE_URLS" ]; then
    echo "No SQS queues found in your account."
    exit 0
fi

# Filter queues by prefix
MATCHING_QUEUES=()
while IFS= read -r queue_url; do
    if [ -n "$queue_url" ]; then
        queue_name=$(echo "$queue_url" | awk -F/ '{print $NF}')
        if [[ "$queue_name" == "$PREFIX"* ]]; then
            MATCHING_QUEUES+=("$queue_url")
        fi
    fi
done <<< "$QUEUE_URLS"

# Check if any matching queues found
if [ ${#MATCHING_QUEUES[@]} -eq 0 ]; then
    echo "No queues found matching prefix '$PREFIX'."
    exit 0
fi

# Display queues that will be removed
echo "Found ${#MATCHING_QUEUES[@]} queue(s) to delete:"
echo ""

counter=1
for queue_url in "${MATCHING_QUEUES[@]}"; do
    queue_name=$(echo "$queue_url" | awk -F/ '{print $NF}')
    echo "  $counter. $queue_name"
    echo "     URL: $queue_url"
    counter=$((counter + 1))
done

echo ""
echo "=========================================="
echo ""

# Exit if dry run
if [ "$DRY_RUN" = true ]; then
    echo "DRY RUN MODE - No queues will be deleted."
    echo "Run with --execute flag to perform deletion."
    echo ""
    exit 0
fi

# Confirm deletion
read -p "Are you sure you want to delete ${#MATCHING_QUEUES[@]} queue(s)? (yes/no): " confirmation
echo ""

if [ "$confirmation" != "yes" ]; then
    echo "Deletion cancelled."
    echo ""
    exit 0
fi

# Delete queues
echo "Starting deletion process..."
echo ""

success_count=0
failed_count=0
total=${#MATCHING_QUEUES[@]}
current=0

for queue_url in "${MATCHING_QUEUES[@]}"; do
    current=$((current + 1))
    queue_name=$(echo "$queue_url" | awk -F/ '{print $NF}')
    
    printf "[$current/$total] Deleting: $queue_name... "
    
    if aws sqs delete-queue --queue-url "$queue_url" 2>/dev/null; then
        echo "Success"
        success_count=$((success_count + 1))
    else
        echo "Failed"
        failed_count=$((failed_count + 1))
    fi
done

# Summary
echo ""
echo "=========================================="
echo "Deletion Summary:"
echo "  Successfully deleted: $success_count"
echo "  Failed: $failed_count"
echo "  Total processed: $total"
echo "=========================================="
echo ""