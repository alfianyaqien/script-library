#!/bin/bash
# filepath: /Users/muhammadalfiannurulyaqien/Documents/TSP/repositories/script-library/fetch-logs/export-logs.sh

### export-logs.sh version 1.3 - Mac/Linux Compatible ###

set -o pipefail

# === Defaults ===
REGION="ap-southeast-1"                 # Singapore region
LOG_GROUP="cwl-dash-intranet-EKS-logs"      # Default value to fetch medics uat logs
STREAM_SUBSTRING=""                     # Use our service name here. Eg. files-api
FILTER_PATTERN=""                       # Leave blank to retrieve all logs. Use "ERR" to retrieve only error logs (app specific pattern)
OUTPUT_FILE="exported_logs.csv"         # Specify --output parameter to avoid log file overwriting
TIMEZONE="Asia/Singapore"               # Default to Singapore timezone

# === Set UTF-8 encoding ===
export LC_ALL=en_US.UTF-8
export LANG=en_US.UTF-8

# === Check dependencies ===
command -v aws >/dev/null 2>&1 || { echo "ERROR: AWS CLI is required but not installed. Aborting."; exit 1; }
command -v jq >/dev/null 2>&1 || { echo "ERROR: jq is required but not installed. Install with: brew install jq"; exit 1; }

# === Parse arguments ===
while [[ $# -gt 0 ]]; do
    case $1 in
        --start) START_TIME_STR="$2"; shift 2 ;;
        --end) END_TIME_STR="$2"; shift 2 ;;
        --log-group) LOG_GROUP="$2"; shift 2 ;;
        --stream-substring) STREAM_SUBSTRING="$2"; shift 2 ;;
        --filter-pattern) FILTER_PATTERN="$2"; shift 2 ;;
        --output) OUTPUT_FILE="$2"; shift 2 ;;
        --timezone) TIMEZONE="$2"; shift 2 ;;
        --help) 
            echo "Usage: $0 --start 'YYYY-MM-DD HH:MM' --end 'YYYY-MM-DD HH:MM' [OPTIONS]"
            echo ""
            echo "Options:"
            echo "  --log-group         CloudWatch log group name (default: cw-share-uatizmgmt-eks)"
            echo "  --stream-substring  Filter by log stream name substring (e.g., files-api)"
            echo "  --filter-pattern    Filter by message pattern (e.g., ERR)"
            echo "  --output            Output file path (default: exported_logs.csv)"
            echo "  --timezone          Timezone (default: Asia/Singapore)"
            echo ""
            echo "Examples:"
            echo "  $0 --start '2025-12-15 09:00' --end '2025-12-15 10:00' --stream-substring application-api"
            echo "  $0 --start '2025-12-15 09:00' --end '2025-12-15 10:00' --filter-pattern ERR"
            exit 0
            ;;
        *) echo "ERROR: Unknown option: $1. Use --help for usage."; exit 1 ;;
    esac
done

# === Validate time ===
if [[ -z "$START_TIME_STR" || -z "$END_TIME_STR" ]]; then
    echo "ERROR: Please provide --start and --end in 'YYYY-MM-DD HH:MM' format, enclosed with quotes"
    echo "Example: --start '2025-10-31 09:00' --end '2025-10-31 10:00'"
    exit 1
fi

# === Check Stream Substring ===
if [[ -z "$STREAM_SUBSTRING" && -z "$FILTER_PATTERN" ]]; then
    echo "ERROR: Please provide either --stream-substring or --filter-pattern argument."
    echo "Example: --stream-substring files-api"
    echo "Example: --filter-pattern ERR"
    exit 1
fi

# === Convert to epoch (Mac/Linux compatible) ===
convert_to_epoch() {
    local time_str="$1"
    local epoch
    
    # Mac (BSD date) - uses -j flag
    if date -j -f "%Y-%m-%d %H:%M" "$time_str" "+%s" >/dev/null 2>&1; then
        epoch=$(TZ="$TIMEZONE" date -j -f "%Y-%m-%d %H:%M" "$time_str" "+%s" 2>/dev/null)
    # Linux (GNU date)
    elif date -d "$time_str" "+%s" >/dev/null 2>&1; then
        epoch=$(TZ="$TIMEZONE" date -d "$time_str" "+%s" 2>/dev/null)
    else
        echo "ERROR: Failed to parse date. Please ensure format is 'YYYY-MM-DD HH:MM'"
        exit 1
    fi
    
    echo "$epoch"
}

START_TIME=$(convert_to_epoch "$START_TIME_STR")
END_TIME=$(convert_to_epoch "$END_TIME_STR")

# === Validate epoch conversion ===
if [[ -z "$START_TIME" || -z "$END_TIME" ]]; then
    echo "ERROR: Failed to parse time. Please ensure format is 'YYYY-MM-DD HH:MM'"
    exit 1
fi

if [[ "$END_TIME" -le "$START_TIME" ]]; then
    echo "ERROR: End time must be after start time"
    exit 1
fi

# Convert to seconds for CloudWatch (AWS CLI expects seconds, not milliseconds)
# Do NOT multiply by 1000

echo "=========================================="
echo "CloudWatch Logs Export"
echo "=========================================="
echo "Time range: $START_TIME_STR to $END_TIME_STR ($TIMEZONE)"
echo "Log group: $LOG_GROUP"
[[ -n "$STREAM_SUBSTRING" ]] && echo "Stream substring: $STREAM_SUBSTRING"
[[ -n "$FILTER_PATTERN" ]] && echo "Filter pattern: $FILTER_PATTERN"
echo "Output file: $OUTPUT_FILE"
echo "=========================================="
echo ""

# === Construct query (only @message field) ===
INSIGHTS_QUERY="fields @message"

# Add filter if provided
if [[ -n "$FILTER_PATTERN" ]]; then
    INSIGHTS_QUERY+=" | filter @message like /$FILTER_PATTERN/"
fi

# Add substring filter if provided
if [[ -n "$STREAM_SUBSTRING" ]]; then
    INSIGHTS_QUERY+=" | filter @logStream like /$STREAM_SUBSTRING/"
fi

# Add sorting by timestamp
INSIGHTS_QUERY+=" | sort @timestamp asc"

echo "Query: $INSIGHTS_QUERY"
echo ""

# === Start query ===
echo "Starting CloudWatch Logs Insights query..."
QUERY_ID=$(aws logs start-query \
    --log-group-name "$LOG_GROUP" \
    --start-time "$START_TIME" \
    --end-time "$END_TIME" \
    --region "$REGION" \
    --query-string "$INSIGHTS_QUERY" \
    --query "queryId" \
    --output text 2>&1)

if [[ $? -ne 0 ]]; then
    echo "ERROR: Failed to start query: $QUERY_ID"
    exit 1
fi

echo "Query ID: $QUERY_ID"
echo "Waiting for query to complete..."

# === Wait for query results with spinner ===
SPIN='-\|/'
SPIN_INDEX=0
STATUS="Running"
RETRY_COUNT=0
MAX_RETRIES=60

while [[ "$STATUS" == "Running" || "$STATUS" == "Scheduled" ]]; do
    sleep 2
    
    SPIN_INDEX=$(( (SPIN_INDEX + 1) % 4 ))
    printf "\r[%c] Status: %s (attempt %d/%d)" "${SPIN:$SPIN_INDEX:1}" "$STATUS" "$RETRY_COUNT" "$MAX_RETRIES"
    
    STATUS=$(aws logs get-query-results \
        --region "$REGION" \
        --query-id "$QUERY_ID" \
        --query "status" \
        --output text 2>&1)
    
    if [[ $? -ne 0 ]]; then
        printf "\n"
        echo "ERROR: Failed to get query status: $STATUS"
        exit 1
    fi
    
    RETRY_COUNT=$((RETRY_COUNT + 1))
    if [[ $RETRY_COUNT -ge $MAX_RETRIES ]]; then
        printf "\n"
        echo "ERROR: Query timeout after $MAX_RETRIES attempts"
        exit 1
    fi
done

printf "\n\n"

# === Check if query failed ===
if [[ "$STATUS" == "Failed" || "$STATUS" == "Cancelled" ]]; then
    echo "ERROR: Query $STATUS"
    exit 1
fi

echo "Query completed successfully!"
echo ""

# === Get query results ===
echo "Fetching results..."
QUERY_RESULT=$(aws logs get-query-results \
    --region "$REGION" \
    --query-id "$QUERY_ID" \
    --output json 2>&1)

if [[ $? -ne 0 ]]; then
    echo "ERROR: Failed to get query results: $QUERY_RESULT"
    exit 1
fi

# === Extract statistics ===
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

if [[ "$TOTAL_RECORDS" -eq 0 ]]; then
    echo "WARNING: No logs found for the specified criteria"
    exit 0
fi

# === Convert JSON to CSV format ===
echo "Processing results and generating CSV..."

# Write CSV header with UTF-8 BOM for Excel compatibility
printf '\xEF\xBB\xBF' > "$OUTPUT_FILE"
echo "@message" >> "$OUTPUT_FILE"

# Extract and properly escape messages for CSV
PROCESSED=0
echo "$QUERY_RESULT" | jq -c '.results[]' | while IFS= read -r row; do
    PROCESSED=$((PROCESSED + 1))
    MESSAGE=$(echo "$row" | jq -r '.[] | select(.field=="@message") | .value')
    
    # Properly escape CSV: wrap in quotes and escape internal quotes
    MESSAGE_ESCAPED=$(printf '%s' "$MESSAGE" | sed 's/"/""/g')
    printf '"%s"\n' "$MESSAGE_ESCAPED" >> "$OUTPUT_FILE"
    
    if [[ $((PROCESSED % 100)) -eq 0 ]]; then
        printf "\rProcessed: %d / %d records" "$PROCESSED" "$TOTAL_RECORDS"
    fi
done

printf "\rProcessed: %d / %d records\n" "$TOTAL_RECORDS" "$TOTAL_RECORDS"
echo ""

# === Verify output ===
if [[ ! -f "$OUTPUT_FILE" || ! -s "$OUTPUT_FILE" ]]; then
    echo "ERROR: Failed to create CSV output"
    exit 1
fi

FILE_SIZE=$(ls -lh "$OUTPUT_FILE" | awk '{print $5}')

echo "=========================================="
echo "Export Summary:"
echo "  Total Records: $TOTAL_RECORDS"
echo "  Output File:   $OUTPUT_FILE"
echo "  File Size:     $FILE_SIZE"
echo "=========================================="
echo "SUCCESS: Logs exported successfully!"