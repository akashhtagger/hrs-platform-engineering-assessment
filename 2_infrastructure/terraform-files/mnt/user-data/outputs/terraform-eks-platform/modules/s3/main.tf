locals {
  bucket_configs = {
    for name, config in var.buckets : name => merge(
      {
        versioning      = false
        lifecycle_rules = []
      },
      config
    )
  }
}

# S3 Buckets
resource "aws_s3_bucket" "main" {
  for_each = local.bucket_configs

  bucket = "${var.project_name}-${var.environment}-${each.value.name_suffix}"

  tags = merge(
    var.tags,
    {
      Name = "${var.project_name}-${var.environment}-${each.value.name_suffix}"
    }
  )
}

# Bucket Versioning
resource "aws_s3_bucket_versioning" "main" {
  for_each = local.bucket_configs

  bucket = aws_s3_bucket.main[each.key].id

  versioning_configuration {
    status = each.value.versioning ? "Enabled" : "Disabled"
  }
}

# Bucket Encryption
resource "aws_s3_bucket_server_side_encryption_configuration" "main" {
  for_each = local.bucket_configs

  bucket = aws_s3_bucket.main[each.key].id

  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm     = var.kms_key_id != null ? "aws:kms" : "AES256"
      kms_master_key_id = var.kms_key_id
    }
    bucket_key_enabled = var.kms_key_id != null ? true : false
  }
}

# Block Public Access
resource "aws_s3_bucket_public_access_block" "main" {
  for_each = local.bucket_configs

  bucket = aws_s3_bucket.main[each.key].id

  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

# Lifecycle Rules
resource "aws_s3_bucket_lifecycle_configuration" "main" {
  for_each = {
    for name, config in local.bucket_configs : name => config
    if length(config.lifecycle_rules) > 0
  }

  bucket = aws_s3_bucket.main[each.key].id

  dynamic "rule" {
    for_each = each.value.lifecycle_rules

    content {
      id     = rule.value.id
      status = rule.value.enabled ? "Enabled" : "Disabled"

      dynamic "expiration" {
        for_each = lookup(rule.value, "expiration_days", null) != null ? [1] : []

        content {
          days = rule.value.expiration_days
        }
      }

      dynamic "noncurrent_version_expiration" {
        for_each = lookup(rule.value, "noncurrent_version_expiration_days", null) != null ? [1] : []

        content {
          noncurrent_days = rule.value.noncurrent_version_expiration_days
        }
      }

      dynamic "transition" {
        for_each = lookup(rule.value, "transition_days", null) != null ? [1] : []

        content {
          days          = rule.value.transition_days
          storage_class = rule.value.storage_class
        }
      }
    }
  }
}

# Bucket Logging
resource "aws_s3_bucket_logging" "main" {
  for_each = var.enable_logging ? local.bucket_configs : {}

  bucket = aws_s3_bucket.main[each.key].id

  target_bucket = aws_s3_bucket.logging[0].id
  target_prefix = "${each.key}/"
}

# Logging Bucket
resource "aws_s3_bucket" "logging" {
  count = var.enable_logging ? 1 : 0

  bucket = "${var.project_name}-${var.environment}-s3-access-logs"

  tags = merge(
    var.tags,
    {
      Name = "${var.project_name}-${var.environment}-s3-access-logs"
    }
  )
}

resource "aws_s3_bucket_public_access_block" "logging" {
  count = var.enable_logging ? 1 : 0

  bucket = aws_s3_bucket.logging[0].id

  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

resource "aws_s3_bucket_server_side_encryption_configuration" "logging" {
  count = var.enable_logging ? 1 : 0

  bucket = aws_s3_bucket.logging[0].id

  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm = "AES256"
    }
  }
}

resource "aws_s3_bucket_lifecycle_configuration" "logging" {
  count = var.enable_logging ? 1 : 0

  bucket = aws_s3_bucket.logging[0].id

  rule {
    id     = "expire-logs"
    status = "Enabled"

    expiration {
      days = 90
    }
  }
}

# Bucket Policy for logging
resource "aws_s3_bucket_policy" "logging" {
  count = var.enable_logging ? 1 : 0

  bucket = aws_s3_bucket.logging[0].id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid    = "S3ServerAccessLogsPolicy"
        Effect = "Allow"
        Principal = {
          Service = "logging.s3.amazonaws.com"
        }
        Action   = "s3:PutObject"
        Resource = "${aws_s3_bucket.logging[0].arn}/*"
      }
    ]
  })
}
