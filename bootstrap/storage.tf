# Data that must outlive any cluster. prevent_destroy on both buckets.

# ---- CNPG backups: base backups + WAL from the barman-cloud plugin ----
# Barman applies its own retention policy. Versioning is a safety net against
# accidental deletes; deleted/overwritten objects are kept 30 days.
resource "aws_s3_bucket" "cnpg_backups" {
  bucket = local.cnpg_backups_bucket

  lifecycle {
    prevent_destroy = true
  }
}

resource "aws_s3_bucket_versioning" "cnpg_backups" {
  bucket = aws_s3_bucket.cnpg_backups.id
  versioning_configuration {
    status = "Enabled"
  }
}

resource "aws_s3_bucket_lifecycle_configuration" "cnpg_backups" {
  bucket = aws_s3_bucket.cnpg_backups.id

  rule {
    id     = "expire-old-versions"
    status = "Enabled"
    filter {}
    noncurrent_version_expiration {
      noncurrent_days = 30
    }
  }
}

resource "aws_s3_bucket_public_access_block" "cnpg_backups" {
  bucket                  = aws_s3_bucket.cnpg_backups.id
  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

# ---- Teleport session recordings: kept indefinitely ----
resource "aws_s3_bucket" "teleport_recordings" {
  bucket = local.teleport_records_bucket

  lifecycle {
    prevent_destroy = true
  }
}

resource "aws_s3_bucket_versioning" "teleport_recordings" {
  bucket = aws_s3_bucket.teleport_recordings.id
  versioning_configuration {
    status = "Enabled"
  }
}

resource "aws_s3_bucket_public_access_block" "teleport_recordings" {
  bucket                  = aws_s3_bucket.teleport_recordings.id
  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

# ---- Teleport license ----
# Only the container. The value is uploaded by hand (see README) and never
# passes through OpenTofu, its state, or CI.
resource "aws_secretsmanager_secret" "teleport_license" {
  name = "cert-teleport/license"
}
