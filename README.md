## DR and Backup Automation on AWS
A small disaster recovery project: data in an S3 bucket is backed up automatically every day, copied to a second AWS region, and protected against accidental deletes. I ran a real restore test, deleted a file on purpose, brought it back from the backup, and timed it.
Status: built and tested. Restore test passed. No running costs beyond a few cents of storage.
What I built
Everything is created with Terraform (see terraform/main.tf).
• Versioned S3 bucket (fabio-dr-backup-data, us-east-1). Versioning keeps old copies of a file, so an accidental delete or overwrite can be undone.
• AWS Backup vault (dr-backup-vault, us-east-1). The safe place where backups are stored.
• Backup plan (dr-daily-plan). Runs every day at 5 AM UTC. Each backup is deleted after 7 days.
• Backup selection (dr-bucket-selection). Tells the plan which resource to back up: the S3 bucket.
• IAM role (dr-backup-role). The permissions AWS Backup uses to read the bucket, make copies, and restore. It has three AWS managed policies: S3 backup, S3 restore, and backup copy.
• Second-region vault (dr-backup-vault-east2, us-east-2). The plan has a copy action, so every backup is automatically copied to a second region and kept for 7 days. If all of us-east-1 were unavailable, the data would still exist.
How it fits together
1.  A file lands in the bucket.
2.  Every day at 5 AM UTC, AWS Backup takes a recovery point (a saved snapshot) of the bucket into the vault in us-east-1.
3.  The same plan copies that recovery point to the vault in us-east-2.
4.  If something is lost, a restore job turns a recovery point back into real files.
Restore test
I uploaded a 62-byte test file, waited for the scheduled backup, then simulated a disaster.
Time (UTC-4)
What happened
01:00
Scheduled backup ran and completed (recovery point for Dec 10)
08:01
Deleted test-file.txt from the bucket on purpose; bucket listing came back empty
08:13
Restore attempt 1 started into the original bucket and failed (see issues below)
08:16:57
Restore attempt 2 started, into a new bucket
08:21:08
Restore attempt 2 completed
08:21 or later
test-file.txt (62 bytes) confirmed in the restored bucket
Measured results
• The successful restore job itself took about 4 minutes.
• From the delete to a confirmed restored file took about 20 minutes, including the failed first attempt and working out the fix.
![Terminal output showing the failed and completed restore jobs and the completed copy jobs](screenshots/restore-test-output.png)
Recovery objectives
• Recovery Point Objective (RPO): up to 24 hours. Backups run once a day, so in the worst case I would lose everything changed since the last backup. Versioning on the bucket narrows this for accidental deletes, since older versions are kept. Running backups more often would lower the RPO.
• Recovery Time Objective (RTO): about 5 minutes for the restore job, about 20 minutes in practice. The 20 minutes is the honest number: it includes noticing the problem, finding the right recovery point, and fixing a configuration issue. With a written runbook and the fix already known, I would expect closer to 10 minutes for a small bucket. This was measured on a tiny file, so a large bucket would take longer.
Cost and trade-offs
This project costs only a few cents because the bucket holds one tiny file. Real costs would come from three places:
• Extra storage. The second-region copy is a full second set of backups, so storage roughly doubles.
• Cross-region transfer. Copying data from us-east-1 to us-east-2 is billed per gigabyte moved.
• Backup retention. Keeping backups for 7 days means up to a week of recovery points are stored at once. Longer retention costs more.
The bigger trade-off is how fast recovery needs to be. A cheap backup copy, which is what I built, stores data safely but needs a restore job before anyone can use it, so recovery takes minutes to hours. A full standby environment keeps a second copy of the whole system running in another region, so failover takes seconds to minutes, but it costs close to double because everything runs all the time. For a small project, a backup copy is the right balance. A business that cannot afford downtime would pay for standby.
Issues I hit and how I fixed them
1.  Backup role had the wrong policy path. The first apply failed with a 404 on two policy attachments. The ARN used a wrong service-role path. Fix: use arn:aws:iam::aws:policy/AWSBackupServiceRolePolicyForS3Backup and ...ForS3Restore.
2.  Copy to us-east-2 failed with Access denied. The first scheduled backup worked, but the copy failed with "Access denied trying to call AWS Backup service". The role only had the S3 backup and restore policies. Fix: attach AWSBackupServiceRolePolicyForBackup, then run a manual backup to retest. The copy then completed. Lesson: copying between vaults needs its own permission, separate from backing up.
3.  AWS login expired mid-session. Commands failed with an expired token error. Fix: run aws sso login on its own, wait for the browser approval, then set AWS_PROFILE again in the same terminal.
4.  Terminal froze on command output. AWS opened a pager that waits for a key press. Fix: set $env:AWS_PAGER = "" to turn the pager off, or press Ctrl+C to cancel.
5.  PowerShell broke the restore settings. Passing the JSON inline stripped its double quotes, and the command failed with "Metadata invalid JSON". Fix: write the JSON to restore-metadata.json and pass it with file://restore-metadata.json.
6.  Restore into the original bucket failed. The job failed with "bucket ownership controls do not allow the use of object ACLs". AWS Backup uses ACLs when restoring into an existing bucket, but modern buckets switch ACLs off by default. Fix: restore into a new bucket (NewBucket set to true) instead of weakening the original bucket's security settings. This is also a safer recovery pattern, since the restored data does not overwrite anything.
What I would add next
• Back up more often to lower the recovery point objective.
• Add a Terraform-managed alarm that fires when a backup or copy job fails, since the copy failure sat unnoticed until I checked by hand.
• Write a short restore runbook so recovery takes closer to 10 minutes.
• Try a restore from the us-east-2 copy to prove recovery works if the first region is gone.
How to run it
1.  aws sso login, then set AWS_PROFILE.
2.  From the terraform folder: terraform init, terraform plan, terraform apply.
3.  To tear down, empty the buckets and recovery points first, then terraform destroy. Run a stray-resource check afterwards.