# CloudWatch Logs Fetch Script Documentation

## Overview

A bash script to fetch logs from AWS CloudWatch Logs Insights for EKS services deployed on AWS Fargate. The script queries logs from the `cw-share-uatizmgmt-eks` log group and exports them to a text file with raw log messages.

## Prerequisites

### Required Tools
- **AWS CLI**: Must be installed and configured with valid credentials
  ```bash
  aws --version
  ```
- **jq**: JSON processor for parsing AWS CLI output
  ```bash
  brew install jq
  ```

### Required AWS Permissions
The AWS credentials must have the following IAM permissions:
- `logs:DescribeLogGroups`
- `logs:DescribeLogStreams`
- `logs:StartQuery`
- `logs:GetQueryResults`

Example IAM policy:
```json
{
  "Version": "2012-10-17",
  "Statement": [
    {
      "Effect": "Allow",
      "Action": [
        "logs:DescribeLogGroups",
        "logs:DescribeLogStreams",
        "logs:StartQuery",
        "logs:GetQueryResults"
      ],
      "Resource": "*"
    }
  ]
}
```

## Installation

1. Navigate to the script directory:
   ```bash
   cd /Users/muhammadalfiannurulyaqien/Documents/TSP/repositories/scripts/CloudWatch
   ```

2. Make the script executable:
   ```bash
   chmod +x fetch-logs.sh
   ```

## Usage

### Basic Syntax
```bash
./fetch-logs.sh <deployment-name> <start-time> <end-time> [options]
```

### Parameters
- `<deployment-name>` (required): The deployment name (e.g., finance-api-deployment)
- `<start-time>` (required): Start time in SGT format 'YYYY-MM-DD HH:MM:SS'
- `<end-time>` (required): End time in SGT format 'YYYY-MM-DD HH:MM:SS'

### Options
- `--output <filename>`: Specify custom output filename (default: logs_<deployment-name>_<timestamp>.csv)
- `--check-retention`: Check log group retention settings and available time ranges
- `--debug`: Show debug information and test queries

### Examples

#### Check Log Group Information
```bash
./fetch-logs.sh --check-retention
```

#### Debug Mode (Troubleshooting)
```bash
./fetch-logs.sh finance-api-deployment '2024-11-28 10:00:00' '2024-11-28 11:00:00' --debug
```

#### Fetch Logs (Basic)
```bash
./fetch-logs.sh finance-api-deployment '2024-11-28 10:00:00' '2024-11-28 11:00:00'
```

#### Fetch Logs with Custom Output File
```bash
./fetch-logs.sh finance-api-deployment '2024-11-28 10:00:00' '2024-11-28 11:00:00' --output my-logs.txt
```

#### Common Deployment Names
```bash
# Finance API logs
./fetch-logs.sh finance-api-deployment '2024-11-28 10:00:00' '2024-11-28 11:00:00'

# Files Consumer Service logs
./fetch-logs.sh files-consumer-service-deployment '2024-11-28 10:00:00' '2024-11-28 11:00:00'

# Insights Service logs
./fetch-logs.sh insights-service-deployment '2024-11-28 10:00:00' '2024-11-28 11:00:00'

# Web Internet Service logs
./fetch-logs.sh web-internet-deployment '2024-11-28 10:00:00' '2024-11-28 11:00:00'

# Finance Service logs
./fetch-logs.sh finance-service-deployment '2024-11-28 10:00:00' '2024-11-28 11:00:00'
```

## Log Stream Pattern

The script searches for log streams matching this pattern:
```
from-fluent-bit-kube.var.log.containers.{deployment-name}-{pod-id}_{namespace}_{container-name}-{hash}.log
```

Example log streams:
- `from-fluent-bit-kube.var.log.containers.finance-api-deployment-d8d5f56f9-c49sf_ns-common_finance-api-3aaa98dc...`
- `from-fluent-bit-kube.var.log.containers.files-consumer-service-deployment-6fd6bb5d6-m6wkc_ns-common_files-consumer-service-6b22...`
- `from-fluent-bit-kube.var.log.containers.insights-service-deployment-5c575df9bd-z74lj_ns-medics_insights-service-90a0eff6...`

## Output Format

### File Structure
The generated output file contains raw log messages, one per line, without any CSV formatting or quotes:

### Sample Output
```
INFO: Application started successfully
DEBUG: Processing request ID 12345
ERROR: Database connection failed
WARN: Retrying connection attempt 3/5
INFO: Request processed successfully in 245ms
```

**Note:** The output is a plain text file with raw log messages only. No timestamps, log streams, or CSV headers are included in the output.

## Troubleshooting

### Issue: "No logs found for the specified range"

**Possible Causes:**
1. **Wrong deployment name**: The deployment name doesn't match the log stream pattern
2. **Time range issues**: Logs don't exist in the specified time range
3. **Retention period**: Logs have been deleted due to retention policy

**Solutions:**
1. **Use debug mode to see available log streams:**
   ```bash
   ./fetch-logs.sh your-deployment-name '2024-11-28 10:00:00' '2024-11-28 11:00:00' --debug
   ```

2. **Check retention settings:**
   ```bash
   ./fetch-logs.sh --check-retention
   ```

3. **Try a different time range:**
   ```bash
   # Try last hour
   ./fetch-logs.sh finance-api-deployment '2024-11-28 15:00:00' '2024-11-28 16:00:00'
   ```

4. **Verify deployment name pattern:**
   - Make sure the deployment name exactly matches what appears in the log streams
   - Use the debug mode to see all available log streams in your time range

### Issue: "End time cannot be less than Start time"

**Cause:** Time range validation adjusted the times incorrectly due to retention limits.

**Solution:** 
- Check your time format and ensure it's within the retention period
- Use `--check-retention` to see available time ranges

### Issue: "Log group not found"

**Cause:** AWS credentials are configured for wrong region or insufficient permissions.

**Solution:**
1. Check AWS region: `aws configure get region`
2. Verify credentials: `aws sts get-caller-identity`
3. Ensure you have the required IAM permissions listed above

### Issue: "jq: command not found"

**Solution:** Install jq using Homebrew:
```bash
brew install jq
```

### Issue: "mapfile: command not found"

**Cause:** Your shell doesn't support the `mapfile` command.

**Solution:** This has been fixed in the current version - the script now uses a compatible `while read` loop instead.

## CloudWatch Logs Insights Query

The script uses this CloudWatch Logs Insights query:
```sql
fields @message
| filter @logStream like "from-fluent-bit-kube.var.log.containers.{deployment-name}-"
| sort @timestamp asc
```

**Note:** Only the `@message` field is retrieved to provide clean log output without timestamps or metadata.

## Time Zone Handling

- **Input**: Times are specified in Singapore Time (SGT, UTC+8)
- **Processing**: Internally converted to UTC for CloudWatch API
- **Query Range**: The script validates and adjusts time ranges to fit within retention periods
- **Output**: Raw log messages only (no timestamp conversion needed)

## Performance Notes

- **Query Limits**: CloudWatch Logs Insights has query limits (10,000 log events per query by default)
- **Time Range**: Larger time ranges may take longer to process and may hit query limits
- **Retention**: Log group has a 68-day retention period
- **Cost**: Each query incurs CloudWatch Logs Insights charges based on data scanned

## Best Practices

1. **Start with debug mode** when troubleshooting or exploring available deployments
2. **Use specific time ranges** to improve query performance and reduce costs
3. **Check retention settings** before querying old logs
4. **Use exact deployment names** that match your Kubernetes deployments
5. **Monitor query costs** for large log volumes
6. **Test with small time ranges** first to verify the deployment name is correct

## Compatibility

- **macOS**: Fully supported (uses BSD date command)
- **Shell**: Compatible with bash and zsh
- **Dependencies**: AWS CLI v1/v2, jq, standard Unix utilities

## Error Codes

- `0`: Success
- `1`: Error (missing parameters, query failed, invalid time range, etc.)

## Script Location

```
/Users/muhammadalfiannurulyaqien/Documents/TSP/repositories/scripts/CloudWatch/fetch-logs.sh
```

## Related Files

- Script: `fetch-logs.sh`
- Documentation: `FETCH_LOGS_README.md`

## Configuration

### Log Group Configuration
- **Log Group**: `cw-share-uatizmgmt-eks`
- **Retention**: 68 days
- **Region**: Based on AWS CLI configuration

### Supported Deployments
The script works with any deployment that creates log streams following the Fluent Bit pattern:
- API services (finance-api-deployment, files-api-deployment)
- Consumer services (files-consumer-service-deployment)
- Web applications (web-internet-deployment)
- Background services (insights-service-deployment, finance-service-deployment)

## Examples by Use Case

### Debugging Application Issues
```bash
# Get recent logs for troubleshooting
./fetch-logs.sh finance-api-deployment '2024-11-28 14:00:00' '2024-11-28 15:00:00'
```

### Performance Analysis
```bash
# Get logs during high traffic period
./fetch-logs.sh api-service-deployment '2024-11-28 12:00:00' '2024-11-28 13:00:00' --output peak-traffic-logs.txt
```

### Security Audit
```bash
# Get logs for specific time range
./fetch-logs.sh auth-service-deployment '2024-11-28 00:00:00' '2024-11-28 23:59:59' --output security-audit.txt
```

### Development Debugging
```bash
# Get logs around a specific incident
./fetch-logs.sh my-app-deployment '2024-11-28 10:30:00' '2024-11-28 10:45:00' --output incident-logs.txt
```

## Advanced Usage

### Getting Logs from Multiple Deployments
```bash
# Script multiple deployments
for deployment in finance-api-deployment files-api-deployment; do
    ./fetch-logs.sh "$deployment" '2024-11-28 10:00:00' '2024-11-28 11:00:00' --output "${deployment}-logs.txt"
done
```

### Continuous Monitoring
```bash
# Get logs from the last hour
HOUR_AGO=$(date -j -v-1H "+%Y-%m-%d %H:%M:%S")
NOW=$(date "+%Y-%m-%d %H:%M:%S")
./fetch-logs.sh finance-api-deployment "$HOUR_AGO" "$NOW"
```

## Limitations

1. **Query Limit**: CloudWatch Logs Insights limits results to 10,000 log events per query
2. **Time Range**: Very large time ranges may timeout or hit limits
3. **Retention**: Cannot query logs older than the retention period (68 days)
4. **Rate Limits**: AWS API rate limits may affect frequent queries
5. **Output Format**: Currently outputs raw messages only (no structured data)

## Future Enhancements

Potential improvements for future versions:
- Support for multiple deployment patterns in a single query
- Optional timestamp inclusion in output
- JSON or structured output formats
- Pagination support for large result sets
- Real-time log streaming capabilities