output "namespaces" {
  description = "List of created namespace names"
  value       = [for ns in kubernetes_namespace.teams : ns.metadata[0].name]
}

output "team_service_account_names" {
  description = "Map of team names to their service account names"
  value       = { for k, v in kubernetes_service_account.teams : k => v.metadata[0].name }
}

output "team_irsa_role_arns" {
  description = "Map of team names to their IRSA role ARNs"
  value       = { for k, v in aws_iam_role.team_irsa : k => v.arn }
}

output "otel_role_arn" {
  description = "ARN of the OpenTelemetry collector IAM role"
  value       = var.create_otel_role ? aws_iam_role.otel_collector[0].arn : null
}

output "otel_service_account_name" {
  description = "Name of the OpenTelemetry collector service account"
  value       = var.create_otel_role ? kubernetes_service_account.otel_collector[0].metadata[0].name : null
}
