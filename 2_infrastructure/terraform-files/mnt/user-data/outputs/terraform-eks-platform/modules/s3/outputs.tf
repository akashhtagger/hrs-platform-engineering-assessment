output "bucket_names" {
  description = "Map of bucket identifiers to their names"
  value       = { for k, v in aws_s3_bucket.main : k => v.id }
}

output "bucket_arns" {
  description = "Map of bucket identifiers to their ARNs"
  value       = { for k, v in aws_s3_bucket.main : k => v.arn }
}

output "bucket_domain_names" {
  description = "Map of bucket identifiers to their domain names"
  value       = { for k, v in aws_s3_bucket.main : k => v.bucket_domain_name }
}

output "bucket_regional_domain_names" {
  description = "Map of bucket identifiers to their regional domain names"
  value       = { for k, v in aws_s3_bucket.main : k => v.bucket_regional_domain_name }
}

output "logging_bucket_name" {
  description = "Name of the S3 access logging bucket"
  value       = var.enable_logging ? aws_s3_bucket.logging[0].id : null
}

output "logging_bucket_arn" {
  description = "ARN of the S3 access logging bucket"
  value       = var.enable_logging ? aws_s3_bucket.logging[0].arn : null
}
