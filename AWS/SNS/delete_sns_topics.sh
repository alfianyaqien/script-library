#!/bin/bash

# Function to display usage
usage() {
    echo "Usage: $0 <prefix> [--execute]"
    echo ""
    echo "Options:"
    echo "  <prefix>    The prefix to match SNS topic names"
    echo "  --execute   Actually delete the topics (default is dry-run)"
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
echo "SNS Topic Deletion Script"
echo "=========================================="
echo "Prefix: $PREFIX"
echo "Mode: $([ "$DRY_RUN" = true ] && echo "DRY RUN" || echo "EXECUTE")"
echo "=========================================="
echo ""

# Get all SNS topics
echo "Searching for SNS topics with prefix '$PREFIX'..."
echo ""

# Fetch all topics and filter by prefix
TOPICS=$(aws sns list-topics --output json | jq -r '.Topics[].TopicArn')

if [ -z "$TOPICS" ]; then
    echo "No SNS topics found in your account."
    exit 0
fi

# Filter topics by prefix
MATCHING_TOPICS=()
while IFS= read -r topic_arn; do
    topic_name=$(echo "$topic_arn" | awk -F: '{print $NF}')
    if [[ "$topic_name" == "$PREFIX"* ]]; then
        MATCHING_TOPICS+=("$topic_arn")
    fi
done <<< "$TOPICS"

# Check if any matching topics found
if [ ${#MATCHING_TOPICS[@]} -eq 0 ]; then
    echo "No topics found matching prefix '$PREFIX'."
    exit 0
fi

# Display topics that will be removed
echo "Found ${#MATCHING_TOPICS[@]} topic(s) to delete:"
echo ""

counter=1
for topic_arn in "${MATCHING_TOPICS[@]}"; do
    topic_name=$(echo "$topic_arn" | awk -F: '{print $NF}')
    echo "  $counter. $topic_name"
    echo "     ARN: $topic_arn"
    counter=$((counter + 1))
done

echo ""
echo "=========================================="
echo ""

# Exit if dry run
if [ "$DRY_RUN" = true ]; then
    echo "DRY RUN MODE - No topics will be deleted."
    echo "Run with --execute flag to perform deletion."
    echo ""
    exit 0
fi

# Confirm deletion
read -p "Are you sure you want to delete ${#MATCHING_TOPICS[@]} topic(s)? (yes/no): " confirmation
echo ""

if [ "$confirmation" != "yes" ]; then
    echo "Deletion cancelled."
    echo ""
    exit 0
fi

# Delete topics
echo "Starting deletion process..."
echo ""

success_count=0
failed_count=0
total=${#MATCHING_TOPICS[@]}
current=0

for topic_arn in "${MATCHING_TOPICS[@]}"; do
    current=$((current + 1))
    topic_name=$(echo "$topic_arn" | awk -F: '{print $NF}')
    
    printf "[$current/$total] Deleting: $topic_name... "
    
    if aws sns delete-topic --topic-arn "$topic_arn" 2>/dev/null; then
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