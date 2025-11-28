# SNS Topic Deletion Script Documentation

## Overview

A bash script to delete AWS SNS topics based on a name prefix. The script provides a dry-run mode by default to preview topics before deletion, and includes detailed progress reporting.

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
- `sns:ListTopics`
- `sns:DeleteTopic`

Example IAM policy:
```json
{
  "Version": "2012-10-17",
  "Statement": [
    {
      "Effect": "Allow",
      "Action": [
        "sns:ListTopics",
        "sns:DeleteTopic"
      ],
      "Resource": "*"
    }
  ]
}
```

## Installation

1. Download or create the script:
   ```bash
   cd /Users/muhammadalfiannurulyaqien/Documents/TSP/repositories/scripts
   ```

2. Make the script executable:
   ```bash
   chmod +x delete_sns_topics.sh
   ```

## Usage

### Basic Syntax
```bash
./delete_sns_topics.sh <prefix> [--execute]
```

### Parameters
- `<prefix>` (required): The prefix to match SNS topic names
- `--execute` (optional): Execute the deletion. Without this flag, the script runs in dry-run mode

### Examples

#### Dry Run (Preview Mode)
Preview topics that would be deleted without actually deleting them:
```bash
./delete_sns_topics.sh my-app-
```

#### Execute Deletion
Actually delete the topics:
```bash
./delete_sns_topics.sh my-app- --execute
```

#### Common Prefix Patterns
```bash
# Delete all topics starting with "test-"
./delete_sns_topics.sh test- --execute

# Delete all topics starting with "dev-notifications-"
./delete_sns_topics.sh dev-notifications- --execute

# Preview deletion for "staging-" prefix
./delete_sns_topics.sh staging-
```

## Output

### Dry Run Output
```
==========================================
SNS Topic Deletion Script
==========================================
Prefix: my-app-
Mode: DRY RUN
==========================================

Searching for SNS topics with prefix 'my-app-'...

Found 3 topic(s) to delete:

  1. my-app-notifications
     ARN: arn:aws:sns:us-east-1:123456789012:my-app-notifications
  2. my-app-alerts
     ARN: arn:aws:sns:us-east-1:123456789012:my-app-alerts
  3. my-app-events
     ARN: arn:aws:sns:us-east-1:123456789012:my-app-events

==========================================

DRY RUN MODE - No topics will be deleted.
Run with --execute flag to perform deletion.
```

### Execute Mode Output
```
==========================================
SNS Topic Deletion Script
==========================================
Prefix: my-app-
Mode: EXECUTE
==========================================

Searching for SNS topics with prefix 'my-app-'...

Found 3 topic(s) to delete:

  1. my-app-notifications
     ARN: arn:aws:sns:us-east-1:123456789012:my-app-notifications
  2. my-app-alerts
     ARN: arn:aws:sns:us-east-1:123456789012:my-app-alerts
  3. my-app-events
     ARN: arn:aws:sns:us-east-1:123456789012:my-app-events

==========================================

Are you sure you want to delete 3 topic(s)? (yes/no): yes

Starting deletion process...

[1/3] Deleting: my-app-notifications... Success
[2/3] Deleting: my-app-alerts... Success
[3/3] Deleting: my-app-events... Success

==========================================
Deletion Summary:
  Successfully deleted: 3
  Failed: 0
  Total processed: 3
==========================================
```

## Safety Features

1. **Dry Run by Default**: Prevents accidental deletions by requiring explicit `--execute` flag
2. **Preview List**: Shows all matching topics before deletion
3. **Confirmation Prompt**: Requires typing "yes" to proceed with deletion
4. **Progress Reporting**: Shows real-time progress for each deletion
5. **Error Handling**: Continues processing if individual deletions fail

## Exit Codes

- `0`: Success or dry-run completed
- `1`: Error (missing parameters, no topics found, etc.)

## Troubleshooting

### No topics found
```
No SNS topics found in your account.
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
chmod +x delete_sns_topics.sh
```

## Best Practices

1. **Always run dry-run first**: Preview what will be deleted before executing
2. **Use specific prefixes**: Avoid overly broad prefixes to prevent unintended deletions
3. **Backup important topics**: Document or backup topic configurations before deletion
4. **Test in non-production**: Test the script in a development/test environment first
5. **Review AWS region**: Ensure you're targeting the correct AWS region

## Limitations

- Script operates in the currently configured AWS region only
- Does not delete topic subscriptions (automatically removed by AWS when topic is deleted)
- Does not backup topic attributes or policies before deletion

## Script Location

```
/Users/muhammadalfiannurulyaqien/Documents/TSP/repositories/scripts/delete_sns_topics.sh
```

## Related Files

- Script: `delete_sns_topics.sh`
- Documentation: `DELETE_SNS_TOPICS_README.md`