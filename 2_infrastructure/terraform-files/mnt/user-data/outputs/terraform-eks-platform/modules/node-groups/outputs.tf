output "node_groups" {
  description = "Map of node group attributes"
  value = {
    for k, v in aws_eks_node_group.main : k => {
      id         = v.id
      arn        = v.arn
      status     = v.status
      capacity_type = v.capacity_type
      scaling_config = v.scaling_config
    }
  }
}

output "node_group_ids" {
  description = "List of node group IDs"
  value       = [for ng in aws_eks_node_group.main : ng.id]
}

output "node_group_arns" {
  description = "List of node group ARNs"
  value       = [for ng in aws_eks_node_group.main : ng.arn]
}

output "node_group_statuses" {
  description = "Map of node group statuses"
  value       = { for k, v in aws_eks_node_group.main : k => v.status }
}
