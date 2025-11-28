#!/bin/bash

set -o pipefail

LOG_GROUP="cw-share-uatizmgmt-eks"

# Function to display usage
usage() {
    echo "Usage: $0 <deployment-name> <start-time> <end-time> [--output <filename>] [--debug]"
    echo ""
    echo "Parameters:"
    echo "  <deployment-name>  Deployment (e.g., finance-api-deployment)"
    echo "  <start-time>       SGT start in 'YYYY-MM-DD HH:MM:SS'"
    echo "  <end-time>         SGT end in 'YYYY-MM-DD HH:MM:SS'"
    echo ""
    echo "Options:"
    echo "  --output <file>    CSV output file"
    echo "  --check-retention  Check log group retention settings"
    echo "  --debug           Show debug information and test query"
    exit 1
}

require_cmd() {
    command -v "$1" >/dev/null 2>&1 || {
        echo "Error: $1 is required"
        exit 1
    }
}

convert_sgt_to_epoch() {
    local sgt="$1"
    local epoch
    epoch=$(TZ="Asia/Singapore" date -j -f "%Y-%m-%d %H:%M:%S" "$sgt" "+%s" 2>/dev/null) || {
        echo "Error: invalid date '$sgt'"
        exit 1
    }
    echo "$epoch"
}

epoch_to_sgt() {
    local epoch="$1"
    TZ="Asia/Singapore" date -j -f "%s" "$epoch" "+%Y-%m-%d %H:%M:%S"
}

utc_to_sgt() {
    local utc_time="$1"
    # Convert UTC timestamp to SGT
    local epoch
    if [[ "$utc_time" =~ ^[0-9]{4}-[0-9]{2}-[0-9]{2} ]]; then
        # Parse UTC timestamp and convert to epoch
        epoch=$(date -j -u -f "%Y-%m-%d %H:%M:%S" "${utc_time:0:19}" "+%s" 2>/dev/null)
        if [ -n "$epoch" ]; then
            # Convert to SGT (UTC+8)
            TZ="Asia/Singapore" date -j -f "%s" "$epoch" "+%Y-%m-%d %H:%M:%S.000"
        else
            echo "$utc_time"
        fi
    else
        echo "$utc_time"
    fi
}

escape_regex() {
    printf '%s' "$1" | sed 's/[.[\()*^$+?{|\\]/\\&/g'
}

check_log_group_info() {
    echo "Checking log group information..."
    
    # Get log group details
    LOG_GROUP_INFO=$(aws logs describe-log-groups --log-group-name-prefix "$LOG_GROUP" --output json 2>/dev/null)
    
    if [ -z "$LOG_GROUP_INFO" ] || [ "$(echo "$LOG_GROUP_INFO" | jq '.logGroups | length')" -eq 0 ]; then
        echo "Error: Log group '$LOG_GROUP' not found"
        exit 1
    fi
    
    RETENTION_DAYS=$(echo "$LOG_GROUP_INFO" | jq -r '.logGroups[0].retentionInDays // "Never expires"')
    CREATION_TIME=$(echo "$LOG_GROUP_INFO" | jq -r '.logGroups[0].creationTime')
    
    echo "Log Group: $LOG_GROUP"
    echo "Retention: $RETENTION_DAYS days"
    
    if [ "$CREATION_TIME" != "null" ]; then
        CREATION_TIME_EPOCH=$((CREATION_TIME / 1000))
        CREATION_TIME_SGT=$(epoch_to_sgt "$CREATION_TIME_EPOCH")
        echo "Created: $CREATION_TIME_SGT (SGT)"
    fi
    
    # Calculate oldest available log time
    if [ "$RETENTION_DAYS" != "Never expires" ] && [ "$RETENTION_DAYS" -gt 0 ]; then
        CURRENT_EPOCH=$(date +%s)
        OLDEST_EPOCH=$((CURRENT_EPOCH - (RETENTION_DAYS * 86400)))
        OLDEST_TIME_SGT=$(epoch_to_sgt "$OLDEST_EPOCH")
        echo "Oldest available logs: $OLDEST_TIME_SGT (SGT)"
        echo "Latest available logs: $(epoch_to_sgt "$CURRENT_EPOCH") (SGT)"
    fi
    
    echo ""
    
    # Show sample log streams
    echo "Sample log streams in this log group:"
    aws logs describe-log-streams \
        --log-group-name "$LOG_GROUP" \
        --max-items 10 \
        --output json | jq -r '.logStreams[].logStreamName' | head -5
    echo ""
}

debug_query() {
    local deployment_name="$1"
    local start_epoch="$2"
    local end_epoch="$3"
    
    echo "Debug Information:"
    echo "=================="
    echo "Deployment name: $deployment_name"
    echo "Escaped regex: $(escape_regex "$deployment_name")"
    echo ""
    
    # Test simple query first - get all log streams in time range
    echo "Testing: Getting all log streams in time range..."
    read -r -d '' TEST_QUERY <<EOF
fields @logStream
| stats count() by @logStream
| sort count desc
EOF
    
    echo "Query: $TEST_QUERY"
    echo ""
    
    TEST_QUERY_ID=$(aws logs start-query \
        --log-group-name "$LOG_GROUP" \
        --start-time "$start_epoch" \
        --end-time "$end_epoch" \
        --query-string "$TEST_QUERY" \
        --output text --query 'queryId')
    
    if [ -n "$TEST_QUERY_ID" ]; then
        echo "Waiting for test query to complete..."
        sleep 5
        
        TEST_RESULT=$(aws logs get-query-results --query-id "$TEST_QUERY_ID" --output json)
        TEST_STATUS=$(echo "$TEST_RESULT" | jq -r '.status')
        
        if [ "$TEST_STATUS" = "Complete" ]; then
            echo "Available log streams in your time range:"
            echo "$TEST_RESULT" | jq -r '.results[] | .[] | select(.field=="@logStream") | .value' | head -10
        else
            echo "Test query status: $TEST_STATUS"
        fi
    fi
    echo ""
    
    # Now test with deployment filter - using the correct pattern
    echo "Testing: Deployment-specific query (corrected pattern)..."
    read -r -d '' DEPLOY_QUERY <<EOF
fields @logStream, @message
| filter @logStream like "from-fluent-bit-kube.var.log.containers.${deployment_name}-"
| stats count() by @logStream
EOF
    
    echo "Query: $DEPLOY_QUERY"
    echo ""
    
    DEPLOY_QUERY_ID=$(aws logs start-query \
        --log-group-name "$LOG_GROUP" \
        --start-time "$start_epoch" \
        --end-time "$end_epoch" \
        --query-string "$DEPLOY_QUERY" \
        --output text --query 'queryId')
    
    if [ -n "$DEPLOY_QUERY_ID" ]; then
        echo "Waiting for deployment query to complete..."
        sleep 5
        
        DEPLOY_RESULT=$(aws logs get-query-results --query-id "$DEPLOY_QUERY_ID" --output json)
        DEPLOY_STATUS=$(echo "$DEPLOY_RESULT" | jq -r '.status')
        
        if [ "$DEPLOY_STATUS" = "Complete" ]; then
            DEPLOY_RECORDS=$(echo "$DEPLOY_RESULT" | jq '[.results[]] | length')
            echo "Found $DEPLOY_RECORDS matching log streams:"
            if [ "$DEPLOY_RECORDS" -gt 0 ]; then
                echo "$DEPLOY_RESULT" | jq -r '.results[] | .[] | select(.field=="@logStream") | .value'
            else
                echo "No matching streams found. This suggests the deployment name pattern doesn't match."
            fi
        else
            echo "Deployment query status: $DEPLOY_STATUS"
        fi
    fi
    echo ""
}

validate_time_range() {
    local current_epoch=$(date +%s)
    
    # Get log group retention info
    LOG_GROUP_INFO=$(aws logs describe-log-groups --log-group-name-prefix "$LOG_GROUP" --output json 2>/dev/null)
    RETENTION_DAYS=$(echo "$LOG_GROUP_INFO" | jq -r '.logGroups[0].retentionInDays // 0')
    
    # Calculate boundaries
    local oldest_epoch
    if [ "$RETENTION_DAYS" -gt 0 ]; then
        oldest_epoch=$((current_epoch - (RETENTION_DAYS * 86400)))
    else
        oldest_epoch=0  # No retention limit
    fi
    
    # Validate and adjust start time
    if [ "$START_EPOCH" -lt "$oldest_epoch" ]; then
        echo "Warning: Start time is older than retention period ($RETENTION_DAYS days)"
        echo "Adjusting start time to oldest available logs"
        START_EPOCH="$oldest_epoch"
        START_TIME_SGT=$(epoch_to_sgt "$START_EPOCH")
        echo "Adjusted start time: $START_TIME_SGT (SGT)"
    fi
    
    # Validate and adjust end time
    if [ "$END_EPOCH" -gt "$current_epoch" ]; then
        echo "Warning: End time is in the future, adjusting to current time"
        END_EPOCH="$current_epoch"
        END_TIME_SGT=$(epoch_to_sgt "$END_EPOCH")
        echo "Adjusted end time: $END_TIME_SGT (SGT)"
    fi
    
    # Final check: ensure end time is still after start time
    if [ "$END_EPOCH" -le "$START_EPOCH" ]; then
        echo "Error: After adjustments, end time ($END_TIME_SGT) is not after start time ($START_TIME_SGT)"
        echo "This usually means your time range is completely outside the retention period."
        exit 1
    fi
    
    echo "Final validated time range:"
    echo "  Start: $(epoch_to_sgt "$START_EPOCH") (SGT)"
    echo "  End:   $(epoch_to_sgt "$END_EPOCH") (SGT)"
}

require_cmd aws
require_cmd jq
require_cmd date

[ $# -lt 1 ] && usage

# Check for --check-retention flag
if [ "$1" = "--check-retention" ]; then
    check_log_group_info
    exit 0
fi

[ $# -lt 3 ] && usage

DEPLOYMENT_NAME="$1"; shift
START_TIME_SGT="$1"; shift
END_TIME_SGT="$1"; shift

OUTPUT_FILE=""
DEBUG=false

while [ $# -gt 0 ]; do
    case "$1" in
        --output)
            [ -n "${2:-}" ] || usage
            OUTPUT_FILE="$2"
            shift 2
            ;;
        --check-retention)
            check_log_group_info
            exit 0
            ;;
        --debug)
            DEBUG=true
            shift
            ;;
        *)
            usage
            ;;
    esac
done

if [ -z "$OUTPUT_FILE" ]; then
    NOW_TAG=$(date +%Y%m%d_%H%M%S)
    OUTPUT_FILE="logs_${DEPLOYMENT_NAME}_${NOW_TAG}.csv"
fi

START_EPOCH=$(convert_sgt_to_epoch "$START_TIME_SGT")
END_EPOCH=$(convert_sgt_to_epoch "$END_TIME_SGT")

# Initial validation
if [ "$END_EPOCH" -le "$START_EPOCH" ]; then
    echo "Error: end time must be after start time"
    exit 1
fi

echo "=========================================="
echo "CloudWatch Logs Fetch Script"
echo "=========================================="
echo "Log Group: $LOG_GROUP"
echo "Deployment: $DEPLOYMENT_NAME"
echo "Time Range (SGT): $START_TIME_SGT -> $END_TIME_SGT"
echo "Output File: $OUTPUT_FILE"
echo "=========================================="
echo ""

# Check and validate time range - this may modify START_EPOCH and END_EPOCH
validate_time_range
echo ""

# Run debug if requested
if [ "$DEBUG" = true ]; then
    debug_query "$DEPLOYMENT_NAME" "$START_EPOCH" "$END_EPOCH"
    exit 0
fi

# Fixed filter pattern based on actual log stream structure
read -r -d '' QUERY <<EOF
fields @message
| filter @logStream like "from-fluent-bit-kube.var.log.containers.${DEPLOYMENT_NAME}-"
| sort @timestamp asc
EOF

echo "Starting CloudWatch Logs Insights query..."
echo "Query: $QUERY"
echo ""

QUERY_ID=$(aws logs start-query \
    --log-group-name "$LOG_GROUP" \
    --start-time "$START_EPOCH" \
    --end-time "$END_EPOCH" \
    --query-string "$QUERY" \
    --output text --query 'queryId')

if [ -z "$QUERY_ID" ]; then
    echo "Error: failed to start query"
    echo ""
    echo "Try running with --check-retention to see log group information:"
    echo "$0 --check-retention"
    echo "Or run with --debug to troubleshoot:"
    echo "$0 $DEPLOYMENT_NAME '$START_TIME_SGT' '$END_TIME_SGT' --debug"
    exit 1
fi

echo "Query ID: $QUERY_ID"
echo "Waiting for query to complete..."

SPIN='-\|/'
SPIN_INDEX=0
QUERY_STATUS="Running"
QUERY_RESULT=""

while [ "$QUERY_STATUS" = "Running" ] || [ "$QUERY_STATUS" = "Scheduled" ]; do
    sleep 2
    QUERY_RESULT=$(aws logs get-query-results --query-id "$QUERY_ID" --output json)
    QUERY_STATUS=$(echo "$QUERY_RESULT" | jq -r '.status')
    printf "\rQuery Status: %s %s" "$QUERY_STATUS" "${SPIN:SPIN_INDEX:1}"
    SPIN_INDEX=$(( (SPIN_INDEX + 1) % 4 ))
done

printf "\n\n"

if [ "$QUERY_STATUS" != "Complete" ]; then
    echo "Error: query ended with status $QUERY_STATUS"
    exit 1
fi

TOTAL_RECORDS=$(echo "$QUERY_RESULT" | jq '[.results[]] | length')
BYTES_SCANNED=$(echo "$QUERY_RESULT" | jq -r '.statistics.bytesScanned // 0')
RECORDS_MATCHED=$(echo "$QUERY_RESULT" | jq -r '.statistics.recordsMatched // 0')
RECORDS_SCANNED=$(echo "$QUERY_RESULT" | jq -r '.statistics.recordsScanned // 0')

echo "Query Statistics:"
echo "  Records Found:    $TOTAL_RECORDS"
echo "  Records Matched:  $RECORDS_MATCHED"
echo "  Records Scanned:  $RECORDS_SCANNED"
echo "  Bytes Scanned:    $BYTES_SCANNED"
echo ""

if [ "$TOTAL_RECORDS" -eq 0 ]; then
    echo "No logs found for the specified range."
    echo ""
    echo "Troubleshooting suggestions:"
    echo "1. Run with --debug to see available log streams:"
    echo "   $0 $DEPLOYMENT_NAME '$START_TIME_SGT' '$END_TIME_SGT' --debug"
    echo ""
    echo "2. Check log group information:"
    echo "   $0 --check-retention"
    echo ""
    echo "3. Verify deployment name matches log stream pattern"
    exit 0
fi

echo "Processing results and generating CSV..."
# echo "[Timestamp (SGT) STATUS],Message" > "$OUTPUT_FILE"

PROCESSED=0
echo "$QUERY_RESULT" | jq -c '.results[]' | while IFS= read -r row; do
    PROCESSED=$((PROCESSED + 1))
    MESSAGE=$(echo "$row" | jq -r '.[] | select(.field=="@message") | .value')
    
    # MESSAGE_ESCAPED=$(printf '%s' "$MESSAGE" | sed 's/"/""/g')
    printf '%s\n' "$MESSAGE" >> "$OUTPUT_FILE"
    if [ $((PROCESSED % 100)) -eq 0 ]; then
        printf "\rProcessed: %d / %d records" "$PROCESSED" "$TOTAL_RECORDS"
    fi
done

printf "\rProcessed: %d / %d records\n" "$TOTAL_RECORDS" "$TOTAL_RECORDS"
echo ""

FILE_SIZE=$(ls -lh "$OUTPUT_FILE" | awk '{print $5}')

echo "=========================================="
echo "Export Summary:"
echo "  Total Records: $TOTAL_RECORDS"
echo "  Output File:   $OUTPUT_FILE"
echo "  File Size:     $FILE_SIZE"
echo "=========================================="
echo "Logs exported successfully."