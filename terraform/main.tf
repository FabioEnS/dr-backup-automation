terraform {
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.0"
    }
  }
}

provider "aws" {
  region  = "us-east-1"
  profile = "AdministratorAccess-072942364694"
}

resource "aws_s3_bucket" "data" {
  bucket = "fabio-dr-backup-data"
}

resource "aws_s3_bucket_versioning" "data" {
  bucket = aws_s3_bucket.data.id

  versioning_configuration {
    status = "Enabled"
  }
}
resource "aws_backup_vault" "main" {
  name = "dr-backup-vault"
}

resource "aws_backup_plan" "daily" {
  name = "dr-daily-plan"

  rule {
    rule_name         = "daily-backup"
    target_vault_name = aws_backup_vault.main.name
    schedule          = "cron(0 5 * * ? *)"

    lifecycle {
      delete_after = 7
    }
    copy_action {
  destination_vault_arn = aws_backup_vault.dr_copy.arn

  lifecycle {
    delete_after = 7
  }
}
  }
}
resource "aws_iam_role" "backup" {
  name = "dr-backup-role"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Action    = "sts:AssumeRole"
      Effect    = "Allow"
      Principal = { Service = "backup.amazonaws.com" }
    }]
  })
}

resource "aws_iam_role_policy_attachment" "backup" {
  role       = aws_iam_role.backup.name
  policy_arn = "arn:aws:iam::aws:policy/AWSBackupServiceRolePolicyForS3Backup"
}

resource "aws_iam_role_policy_attachment" "restore" {
  role       = aws_iam_role.backup.name
  policy_arn = "arn:aws:iam::aws:policy/AWSBackupServiceRolePolicyForS3Restore"
}

resource "aws_backup_selection" "data" {
  name         = "dr-bucket-selection"
  iam_role_arn = aws_iam_role.backup.arn
  plan_id      = aws_backup_plan.daily.id

  resources = [aws_s3_bucket.data.arn]
}
provider "aws" {
  alias   = "east2"
  region  = "us-east-2"
  profile = "AdministratorAccess-072942364694"
}

resource "aws_backup_vault" "dr_copy" {
  provider = aws.east2
  name     = "dr-backup-vault-east2"
}
resource "aws_iam_role_policy_attachment" "backup_copy" {
  role       = aws_iam_role.backup.name
  policy_arn = "arn:aws:iam::aws:policy/service-role/AWSBackupServiceRolePolicyForBackup"
}