# CloudWatch Logs Exporter

Use this script to simplify querying and exporting logs from AWS CloudWatch. Supports log stream and message filtering using substring, and exports results in CSV format.

## Requirements
- AWS CLI installed. AWS credential with logs permissions is set
- Bash shell (can use Git Bash)

## Input Parameters
The script accepts the following command-line arguments:
- --start – Start time ("YYYY-MM-DD HH:MM") of the query range
- --end – End time ("YYYY-MM-DD HH:MM") of the query range
- --log-group – Name of the CloudWatch log group to search
- --stream-substring – (Optional) Substring to filter log streams
- --filter-pattern – (Optional) Pattern to filter log messages
- --output – Output filename where logs are saved (default: exported_logs.csv)
- --timezone – Timezone offset (default: +0800 for Singapore time)

Either --stream-substring or --filter-pattern parameter must be provided.

## Output Format
The script exports logs in CSV format with a single column `@message` containing the log messages. Each row represents one log entry, sorted by timestamp.

Example output:
```csv
@message
[00:00:00 INF] Application started
[00:00:01 INF] Processing request
```

## Sample usages
1. Export all logs of files-api service on July 21st 2025 between 13.00 and 13.05 SGT.
```bash
./export-logs.sh --start "2025-07-21 13:00" --end "2025-07-21 13:05" --stream-substring files-api --output logs_files-api.csv
```

2. Export all logs (on July 21st 2025 between 15.30 and 15.40 SGT) containing "ERR" substring from all services.
```bash
./export-logs.sh --start "2025-07-21 15:30" --end "2025-07-21 15:40" --filter-pattern ERR --output logs_error.csv
```

3. Export all logs on July 21st 2025 containing "e060b76f-a683-4ea4-aafa-8ed8d59e0df4" from applications-api.
```bash
./export-logs.sh --start "2025-07-21 00:00" --end "2025-07-21 23:59" --stream-substring "applications-api" --filter-pattern "e060b76f-a683-4ea4-aafa-8ed8d59e0df4" --output logs_applications-api_filtered.csv
```

# SHARE
## Stream List
1. applications-api
2. auth-api
3. cams-api
4. companies-api
5. users-api
6. api-gateway
7. appointments-api
8. appointments-consumer-service
9. appointments-worker
10. common-web-internet
11. common-web-intranet
12. documents-pdf-api
13. files-api
14. files-consumer-service
15. finance-api
16. finance-service
17. notifications-emails-api
18. stripe-api
19. uat-web
20. workflow-api
21. applications-service
22. insights-api
23. insights-service
24. smdr-api
25. smdr-service
26. web-internet
27. web-intranet
28. workflow-service

## Template
```bash
./export-logs.sh --start "2025-11-10 13:00" --end "2025-11-10 13:05" --stream-substring applications-api --output logs_applications-api.csv
./export-logs.sh --start "2025-11-10 13:00" --end "2025-11-10 13:05" --stream-substring auth-api --output logs_auth-api.csv
./export-logs.sh --start "2025-11-10 13:00" --end "2025-11-10 13:05" --stream-substring cams-api --output logs_cams-api.csv
./export-logs.sh --start "2025-11-10 13:00" --end "2025-11-10 13:05" --stream-substring companies-api --output logs_companies-api.csv
./export-logs.sh --start "2025-11-10 13:00" --end "2025-11-10 13:05" --stream-substring users-api --output logs_users-api.csv
./export-logs.sh --start "2025-11-10 13:00" --end "2025-11-10 13:05" --stream-substring api-gateway --output logs_api-gateway.csv
./export-logs.sh --start "2025-11-10 13:00" --end "2025-11-10 13:05" --stream-substring appointments-api --output logs_appointments-api.csv
./export-logs.sh --start "2025-11-10 13:00" --end "2025-11-10 13:05" --stream-substring appointments-consumer-service --output logs_appointments-consumer-service.csv
./export-logs.sh --start "2025-11-10 13:00" --end "2025-11-10 13:05" --stream-substring appointments-worker --output logs_appointments-worker.csv
./export-logs.sh --start "2025-11-10 13:00" --end "2025-11-10 13:05" --stream-substring common-web-internet --output logs_common-web-internet.csv
./export-logs.sh --start "2025-11-10 13:00" --end "2025-11-10 13:05" --stream-substring common-web-intranet --output logs_common-web-intranet.csv
./export-logs.sh --start "2025-11-10 13:00" --end "2025-11-10 13:05" --stream-substring documents-pdf-api --output logs_documents-pdf-api.csv
./export-logs.sh --start "2025-11-10 13:00" --end "2025-11-10 13:05" --stream-substring files-api --output logs_files-api.csv
./export-logs.sh --start "2025-11-10 13:00" --end "2025-11-10 13:05" --stream-substring files-consumer-service --output logs_files-consumer-service.csv
./export-logs.sh --start "2025-11-10 13:00" --end "2025-11-10 13:05" --stream-substring finance-api --output logs_finance-api.csv
./export-logs.sh --start "2025-11-10 13:00" --end "2025-11-10 13:05" --stream-substring finance-servicei --output logs_finance-servicei.csv
./export-logs.sh --start "2025-11-10 13:00" --end "2025-11-10 13:05" --stream-substring notifications-emails-api --output logs_notifications-emails-api.csv
./export-logs.sh --start "2025-11-10 13:00" --end "2025-11-10 13:05" --stream-substring stripe-api --output logs_stripe-api.csv
./export-logs.sh --start "2025-11-10 13:00" --end "2025-11-10 13:05" --stream-substring uat-web --output logs_uat-web.csv
./export-logs.sh --start "2025-11-10 13:00" --end "2025-11-10 13:05" --stream-substring workflow-api --output logs_workflow-api.csv
./export-logs.sh --start "2025-11-10 13:00" --end "2025-11-10 13:05" --stream-substring applications-service --output logs_applications-service.csv
./export-logs.sh --start "2025-11-10 13:00" --end "2025-11-10 13:05" --stream-substring insights-api --output logs_insights-api.csv
./export-logs.sh --start "2025-11-10 13:00" --end "2025-11-10 13:05" --stream-substring insights-service --output logs_insights-service.csv
./export-logs.sh --start "2025-11-10 13:00" --end "2025-11-10 13:05" --stream-substring smdr-api --output logs_smdr-api.csv
./export-logs.sh --start "2025-11-10 13:00" --end "2025-11-10 13:05" --stream-substring smdr-service --output logs_smdr-service.csv
./export-logs.sh --start "2025-11-10 13:00" --end "2025-11-10 13:05" --stream-substring web-internet --output logs_web-internet.csv
./export-logs.sh --start "2025-11-10 13:00" --end "2025-11-10 13:05" --stream-substring web-intranet --output logs_web-intranet.csv
./export-logs.sh --start "2025-11-10 13:00" --end "2025-11-10 13:05" --stream-substring workflow-service --output logs_workflow-service.csv
```

# DASH
