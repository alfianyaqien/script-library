#!/bin/bash

# Exit immediately if a command exits with a non-zero status
set -e
AWS_DEFAULT_REGION=ap-southeast-1
# Check if AWS CLI is installed
if ! command -v aws &> /dev/null; then
    echo "Error: AWS CLI is not installed. Please install it to proceed."
    exit 1
fi

# Check if the AWS CLI is configured
if ! aws sts get-caller-identity &> /dev/null; then
    echo "Error: AWS CLI is not configured. Please configure it with 'aws configure'."
    exit 1
fi

# Loop through all files in the current directory
for FILE in *; do
    # Check if it's a regular file
    if [[ -f "$FILE" ]]; then
        # Remove the .txt extension (if present) to create the secret name
        SECRET_NAME="${FILE%.txt}"
        # Read the file content
        SECRET_VALUE=$(<"$FILE")
        echo "Processing file: $FILE -> Secret: $SECRET_NAME"
        # Check if the secret already exists
        if aws secretsmanager describe-secret --secret-id "$SECRET_NAME" --region $AWS_DEFAULT_REGION &> /dev/null; then
            echo "Secret '$SECRET_NAME' already exists. Updating the secret value..."
            aws secretsmanager update-secret --secret-id "$SECRET_NAME" --secret-string "$SECRET_VALUE" --region $AWS_DEFAULT_REGION
        else
            ERROR_MESSAGE=$(aws secretsmanager describe-secret --secret-id "$SECRET_NAME" --region $AWS_DEFAULT_REGION 2>&1 || true)
            echo "Error describing secret '$SECRET_NAME': $ERROR_MESSAGE"
            echo "Failed to import secret '$SECRET_NAME'..."
        fi

        echo "Processed file: $FILE -> Secret: $SECRET_NAME"
    else
        echo "Skipping non-regular file: $FILE"
    fi
done

echo "All files have been processed successfully."