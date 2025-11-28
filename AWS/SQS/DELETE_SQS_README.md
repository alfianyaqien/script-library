# SQS Queue Deletion Script Documentation

## Overview

A bash script to delete AWS SQS queues based on a name prefix. The script provides a dry-run mode by default to preview queues before deletion, and includes detailed progress reporting.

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
- `sqs:ListQueues`
- `sqs:DeleteQueue`

Example IAM policy:
```json
{
  "Version": "2012-10-17",
  "Statement": [
    {
      "Effect": "Allow",
      "Action": [
        "sqs:ListQueues",
        "sqs:DeleteQueue"
      ],
      "Resource": "*"
    }
  ]
}
```

## Installation

1. Navigate to the script directory:
   ```bash
   cd /Users/muhammadalfiannurulyaqien/Documents/TSP/repositories/scripts/SQS
   ```

2. Make the script executable:
   ```bash
   chmod +x delete_sqs.sh
   ```

## Usage

### Basic Syntax
```bash
./delete_sqs.sh <prefix> [--execute]
```

### Parameters
- `<prefix>` (required): The prefix to match SQS queue names
- `--execute` (optional): Execute the deletion. Without this flag, the script runs in dry-run mode

### Examples

#### Dry Run (Preview Mode)
Preview queues that would be deleted without actually deleting them:
```bash
./delete_sqs.sh my-app-
```

#### Execute Deletion
Actually delete the queues:
```bash
./delete_sqs.sh my-app- --execute
```

#### Common Prefix Patterns
```bash
# Delete all queues starting with "test-"
./delete_sqs.sh test- --execute

# Delete all queues starting with "dev-processing-"
./delete_sqs.sh dev-processing- --execute

# Preview deletion for "staging-" prefix
./delete_sqs.sh staging-
```

## Output

### Dry Run Output
```
==========================================
SQS Queue Deletion Script
==========================================
Prefix: my-app-
Mode: DRY RUN
==========================================

Searching for SQS queues with prefix 'my-app-'...

Found 3 queue(s) to delete:

  1. my-app-orders
     URL: https://sqs.us-east-1.amazonaws.com/123456789012/my-app-orders
  2. my-app-notifications
     URL: https://sqs.us-east-1.amazonaws.com/123456789012/my-app-notifications
  3. my-app-deadletter
     URL: https://sqs.us-east-1.amazonaws.com/123456789012/my-app-deadletter

==========================================

DRY RUN MODE - No queues will be deleted.
Run with --execute flag to perform deletion.
```

### Execute Mode Output
```
==========================================
SQS Queue Deletion Script
==========================================
Prefix: my-app-
Mode: EXECUTE
==========================================

Searching for SQS queues with prefix 'my-app-'...

Found 3 queue(s) to delete:

  1. my-app-orders
     URL: https://sqs.us-east-1.amazonaws.com/123456789012/my-app-orders
  2. my-app-notifications
     URL: https://sqs.us-east-1.amazonaws.com/123456789012/my-app-notifications
  3. my-app-deadletter
     URL: https://sqs.us-east-1.amazonaws.com/123456789012/my-app-deadletter

==========================================

Are you sure you want to delete 3 queue(s)? (yes/no): yes

Starting deletion process...

[1/3] Deleting: my-app-orders... Success
[2/3] Deleting: my-app-notifications... Success
[3/3] Deleting: my-app-deadletter... Success

==========================================
Deletion Summary:
  Successfully deleted: 3
  Failed: 0
  Total processed: 3
==========================================
```

## Safety Features

1. **Dry Run by Default**: Prevents accidental deletions by requiring explicit `--execute` flag
2. **Preview List**: Shows all matching queues before deletion
3. **Confirmation Prompt**: Requires typing "yes" to proceed with deletion
4. **Progress Reporting**: Shows real-time progress for each deletion
5. **Error Handling**: Continues processing if individual deletions fail

## Exit Codes

- `0`: Success or dry-run completed
- `1`: Error (missing parameters, no queues found, etc.)

## Troubleshooting

### No queues found
```
No SQS queues found in your account.
```
**Solution**: Verify AWS credentials and region are correctly configured.

### jq command not found
```
jq: command not found
```
**Solution**: Install jq using Homebrew:
```bash
brew install jq
```

### AWS CLI not configured
```
Unable to locate credentials
```
**Solution**: Configure AWS CLI:
```bash
aws configure
```

### Permission denied
**Solution**: Make the script executable:
```bash
chmod +x delete_sqs.sh
```

## Best Practices

1. **Always run dry-run first**: Preview what will be deleted before executing
2. **Use specific prefixes**: Avoid overly broad prefixes to prevent unintended deletions
3. **Backup important queues**: Document queue configurations and dead-letter queue settings before deletion
4. **Check for messages**: Verify queues are empty or messages are no longer needed
5. **Test in non-production**: Test the script in a development/test environment first
6. **Review AWS region**: Ensure you're targeting the correct AWS region
7. **Dead Letter Queues**: Be aware that deleting a source queue won't delete its associated DLQ

## Important Notes

### Queue Deletion Delay
- SQS queues enter a deletion state immediately but may take up to 60 seconds to be fully deleted
- You cannot recreate a queue with the same name immediately after deletion
- Wait at least 60 seconds before creating a new queue with the same name

### Messages and Subscriptions
- All messages in the queue will be permanently deleted
- Any Lambda functions or applications polling the queue will receive errors
- Dead letter queue associations will be removed

## Limitations

- Script operates in the currently configured AWS region only
- Does not delete messages separately (all messages are lost when queue is deleted)
- Does not backup queue attributes, policies, or configurations
- Cannot recover deleted queues or messages

## Queue Types

The script works with all SQS queue types:
- Standard queues
- FIFO queues (ending with .fifo)
- Dead letter queues

## Script Location

```
/Users/muhammadalfiannurulyaqien/Documents/TSP/repositories/scripts/SQS/delete_sqs.sh
```

## Related Files

- Script: `delete_sqs.sh`
- Documentation: `DELETE_SQS_README.md`

## Example Scenarios

### Cleaning Up Test Queues
```bash
# Preview all test queues
./delete_sqs.sh test-

# Delete if satisfied
./delete_sqs.sh test- --execute
```

### Removing Environment-Specific Queues
```bash
# Remove all dev environment queues
./delete_sqs.sh dev- --execute

# Remove all staging queues
./delete_sqs.sh staging- --execute
```

### Cleaning Up FIFO Queues
```bash
# Preview FIFO queues with specific prefix
./delete_sqs.sh myapp-fifo-

# Execute deletion
./delete_sqs.sh myapp-fifo- --execute
```