variable "project_name" {
  description = "Project name for resource naming"
  type        = string
}

variable "environment" {
  description = "Environment name"
  type        = string
}

variable "buckets" {
  description = "Map of S3 bucket configurations"
  type = map(object({
    name_suffix = string
    versioning  = bool
    lifecycle_rules = list(object({
      id                                  = string
      enabled                             = bool
      expiration_days                     = optional(number)
      noncurrent_version_expiration_days = optional(number)
      transition_days                     = optional(number)
      storage_class                       = optional(string)
    }))
  }))
}

variable "kms_key_id" {
  description = "KMS key ID for bucket encryption"
  type        = string
  default     = null
}

variable "enable_logging" {
  description = "Enable S3 access logging"
  type        = bool
  default     = true
}

variable "tags" {
  description = "Tags to apply to all resources"
  type        = map(string)
  default     = {}
}
