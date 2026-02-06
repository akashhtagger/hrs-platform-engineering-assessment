variable "cluster_name" {
  description = "Name of the EKS cluster"
  type        = string
}

variable "team_namespaces" {
  description = "List of team namespace names to create"
  type        = list(string)
}

variable "resource_quota" {
  description = "Resource quota configuration for each namespace"
  type = object({
    requests_cpu    = string
    requests_memory = string
    limits_cpu      = string
    limits_memory   = string
    pods            = string
  })
  default = {
    requests_cpu    = "4"
    requests_memory = "8Gi"
    limits_cpu      = "8"
    limits_memory   = "16Gi"
    pods            = "20"
  }
}

variable "limit_range" {
  description = "Limit range configuration for each namespace"
  type = object({
    default_request_cpu    = string
    default_request_memory = string
    default_limit_cpu      = string
    default_limit_memory   = string
  })
  default = {
    default_request_cpu    = "100m"
    default_request_memory = "128Mi"
    default_limit_cpu      = "500m"
    default_limit_memory   = "512Mi"
  }
}

variable "oidc_provider_arn" {
  description = "ARN of the OIDC provider for IRSA"
  type        = string
}

variable "create_otel_role" {
  description = "Create IAM role for OpenTelemetry collector"
  type        = bool
  default     = true
}

variable "tags" {
  description = "Tags to apply to all resources"
  type        = map(string)
  default     = {}
}
