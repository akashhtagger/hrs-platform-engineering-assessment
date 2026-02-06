variable "cluster_name" {
  description = "Name of the EKS cluster"
  type        = string
}

variable "node_role_arn" {
  description = "ARN of the IAM role for EKS nodes"
  type        = string
}

variable "subnet_ids" {
  description = "List of subnet IDs for node groups"
  type        = list(string)
}

variable "node_group_version" {
  description = "Kubernetes version for node groups"
  type        = string
  default     = null
}

variable "node_groups" {
  description = "Map of node group configurations"
  type = map(object({
    name           = string
    instance_types = list(string)
    capacity_type  = string
    scaling_config = object({
      desired_size = number
      max_size     = number
      min_size     = number
    })
    disk_size = number
    labels    = map(string)
    taints = list(object({
      key    = string
      value  = string
      effect = string
    }))
  }))
}

variable "max_unavailable_percentage" {
  description = "Maximum percentage of nodes unavailable during updates"
  type        = number
  default     = 33
}

variable "use_custom_launch_template" {
  description = "Use custom launch template for node groups"
  type        = bool
  default     = false
}

variable "ebs_volume_type" {
  description = "EBS volume type for node groups"
  type        = string
  default     = "gp3"
}

variable "enable_monitoring" {
  description = "Enable detailed monitoring for instances"
  type        = bool
  default     = true
}

variable "additional_security_group_ids" {
  description = "Additional security group IDs to attach to nodes"
  type        = list(string)
  default     = []
}

variable "cluster_endpoint" {
  description = "EKS cluster endpoint (required for custom launch template)"
  type        = string
  default     = ""
}

variable "cluster_ca_certificate" {
  description = "EKS cluster CA certificate (required for custom launch template)"
  type        = string
  default     = ""
  sensitive   = true
}

variable "tags" {
  description = "Tags to apply to all resources"
  type        = map(string)
  default     = {}
}
