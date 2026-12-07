# DR and Backup Automation

Project five of my cloud/DevOps portfolio. Disaster recovery means: if something important is deleted or breaks, can I get it back, and how fast? This project automates backups on AWS and proves the restore works.

## Goal

Back up data automatically, copy it to a second region, protect against accidental deletes, and run a real restore test with written recovery objectives and measured timings.

## Planned Pieces

1. An S3 bucket with versioning, so accidental deletes can be undone.
2. Automatic backups on a schedule.
3. A copy of the data in a second region (us-east-2).
4. A restore test: delete something on purpose, restore it, and time it.
5. A write-up of the recovery point objective and recovery time objective.

## Status

Planning. Nothing is built yet, and no cloud resources are running.