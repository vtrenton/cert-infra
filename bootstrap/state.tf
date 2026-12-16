# Holds state for every cert-* stack, one key per stack.
# Locking uses S3-native lockfiles (use_lockfile = true), so no DynamoDB table.
# Non-prod: no versioning, no state history.
resource "aws_s3_bucket" "tfstate" {
  bucket = local.tfstate_bucket

  lifecycle {
    prevent_destroy = true
  }
}

resource "aws_s3_bucket_public_access_block" "tfstate" {
  bucket                  = aws_s3_bucket.tfstate.id
  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}
