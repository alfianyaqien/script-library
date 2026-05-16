@echo off

set TASK_NAME=Sync-Repo-Shiphats-Medics-PROD
set COMMAND_TO_RUN="D:\Scripts\HSA-SHARE\sync-repo-shiphats-medics-prod.sh"
set INTERVAL=130
set FREQUENCY=MINUTE

schtasks /CREATE /TN "%TASK_NAME%" /TR "%COMMAND_TO_RUN%" /SC "%FREQUENCY%" /MO "%INTERVAL%" /F

echo Task "%TASK_NAME%" created successfully.
