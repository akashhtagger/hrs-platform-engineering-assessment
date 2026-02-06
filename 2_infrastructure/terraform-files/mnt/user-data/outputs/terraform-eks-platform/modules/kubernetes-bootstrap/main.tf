# Namespaces
resource "kubernetes_namespace" "teams" {
  for_each = toset(var.team_namespaces)

  metadata {
    name = each.key

    labels = {
      name                   = each.key
      "team"                 = each.key
      "pod-security.kubernetes.io/enforce" = "restricted"
      "pod-security.kubernetes.io/audit"   = "restricted"
      "pod-security.kubernetes.io/warn"    = "restricted"
    }

    annotations = {
      "managed-by" = "terraform"
    }
  }
}

# Resource Quotas
resource "kubernetes_resource_quota" "teams" {
  for_each = toset(var.team_namespaces)

  metadata {
    name      = "team-quota"
    namespace = kubernetes_namespace.teams[each.key].metadata[0].name
  }

  spec {
    hard = {
      "requests.cpu"    = var.resource_quota.requests_cpu
      "requests.memory" = var.resource_quota.requests_memory
      "limits.cpu"      = var.resource_quota.limits_cpu
      "limits.memory"   = var.resource_quota.limits_memory
      "pods"            = var.resource_quota.pods
      "services"        = "10"
      "configmaps"      = "20"
      "secrets"         = "20"
      "persistentvolumeclaims" = "10"
    }
  }
}

# Limit Ranges
resource "kubernetes_limit_range" "teams" {
  for_each = toset(var.team_namespaces)

  metadata {
    name      = "team-limit-range"
    namespace = kubernetes_namespace.teams[each.key].metadata[0].name
  }

  spec {
    limit {
      type = "Pod"
      max = {
        cpu    = var.limit_range.default_limit_cpu
        memory = var.limit_range.default_limit_memory
      }
    }

    limit {
      type = "Container"
      default = {
        cpu    = var.limit_range.default_limit_cpu
        memory = var.limit_range.default_limit_memory
      }
      default_request = {
        cpu    = var.limit_range.default_request_cpu
        memory = var.limit_range.default_request_memory
      }
    }
  }
}

# Network Policies - Deny all ingress by default
resource "kubernetes_network_policy" "deny_all_ingress" {
  for_each = toset(var.team_namespaces)

  metadata {
    name      = "deny-all-ingress"
    namespace = kubernetes_namespace.teams[each.key].metadata[0].name
  }

  spec {
    pod_selector {}
    policy_types = ["Ingress"]
  }
}

# Network Policies - Allow DNS
resource "kubernetes_network_policy" "allow_dns" {
  for_each = toset(var.team_namespaces)

  metadata {
    name      = "allow-dns"
    namespace = kubernetes_namespace.teams[each.key].metadata[0].name
  }

  spec {
    pod_selector {}
    policy_types = ["Egress"]

    egress {
      to {
        namespace_selector {
          match_labels = {
            "kubernetes.io/metadata.name" = "kube-system"
          }
        }
      }

      ports {
        protocol = "UDP"
        port     = "53"
      }
    }
  }
}

# Network Policies - Allow within namespace
resource "kubernetes_network_policy" "allow_within_namespace" {
  for_each = toset(var.team_namespaces)

  metadata {
    name      = "allow-within-namespace"
    namespace = kubernetes_namespace.teams[each.key].metadata[0].name
  }

  spec {
    pod_selector {}
    policy_types = ["Ingress"]

    ingress {
      from {
        pod_selector {}
      }
    }
  }
}

# Service Accounts for each team
resource "kubernetes_service_account" "teams" {
  for_each = toset(var.team_namespaces)

  metadata {
    name      = "team-service-account"
    namespace = kubernetes_namespace.teams[each.key].metadata[0].name
    
    annotations = {
      "eks.amazonaws.com/role-arn" = aws_iam_role.team_irsa[each.key].arn
    }
  }
}

# RBAC - Roles for team members
resource "kubernetes_role" "team_developer" {
  for_each = toset(var.team_namespaces)

  metadata {
    name      = "team-developer"
    namespace = kubernetes_namespace.teams[each.key].metadata[0].name
  }

  rule {
    api_groups = ["", "apps", "batch", "extensions"]
    resources  = ["*"]
    verbs      = ["*"]
  }

  rule {
    api_groups = ["networking.k8s.io"]
    resources  = ["networkpolicies", "ingresses"]
    verbs      = ["*"]
  }
}

# RBAC - Role for read-only access
resource "kubernetes_role" "team_viewer" {
  for_each = toset(var.team_namespaces)

  metadata {
    name      = "team-viewer"
    namespace = kubernetes_namespace.teams[each.key].metadata[0].name
  }

  rule {
    api_groups = ["", "apps", "batch", "extensions"]
    resources  = ["*"]
    verbs      = ["get", "list", "watch"]
  }
}

# IAM Roles for Service Accounts (IRSA)
resource "aws_iam_role" "team_irsa" {
  for_each = toset(var.team_namespaces)

  name = "${var.cluster_name}-${each.key}-irsa"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Action = "sts:AssumeRoleWithWebIdentity"
        Effect = "Allow"
        Principal = {
          Federated = var.oidc_provider_arn
        }
        Condition = {
          StringEquals = {
            "${replace(var.oidc_provider_arn, "/^(.*provider/)/", "")}:sub" = "system:serviceaccount:${each.key}:team-service-account"
            "${replace(var.oidc_provider_arn, "/^(.*provider/)/", "")}:aud" = "sts.amazonaws.com"
          }
        }
      }
    ]
  })

  tags = merge(
    var.tags,
    {
      Team = each.key
    }
  )
}

# Basic IAM policy for teams (S3, ECR access)
resource "aws_iam_role_policy" "team_basic" {
  for_each = toset(var.team_namespaces)

  name = "${var.cluster_name}-${each.key}-basic-policy"
  role = aws_iam_role.team_irsa[each.key].id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect = "Allow"
        Action = [
          "s3:GetObject",
          "s3:PutObject",
          "s3:ListBucket"
        ]
        Resource = [
          "arn:aws:s3:::*-${each.key}-*",
          "arn:aws:s3:::*-${each.key}-*/*"
        ]
      },
      {
        Effect = "Allow"
        Action = [
          "ecr:GetDownloadUrlForLayer",
          "ecr:BatchGetImage",
          "ecr:BatchCheckLayerAvailability",
          "ecr:PutImage",
          "ecr:InitiateLayerUpload",
          "ecr:UploadLayerPart",
          "ecr:CompleteLayerUpload"
        ]
        Resource = "arn:aws:ecr:*:*:repository/*${each.key}*"
      },
      {
        Effect = "Allow"
        Action = [
          "ecr:GetAuthorizationToken"
        ]
        Resource = "*"
      }
    ]
  })
}

# OpenTelemetry Collector IAM Role
resource "aws_iam_role" "otel_collector" {
  count = var.create_otel_role ? 1 : 0

  name = "${var.cluster_name}-otel-collector"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Action = "sts:AssumeRoleWithWebIdentity"
        Effect = "Allow"
        Principal = {
          Federated = var.oidc_provider_arn
        }
        Condition = {
          StringEquals = {
            "${replace(var.oidc_provider_arn, "/^(.*provider/)/", "")}:sub" = "system:serviceaccount:platform-tools:otel-collector"
            "${replace(var.oidc_provider_arn, "/^(.*provider/)/", "")}:aud" = "sts.amazonaws.com"
          }
        }
      }
    ]
  })

  tags = var.tags
}

resource "aws_iam_role_policy" "otel_collector" {
  count = var.create_otel_role ? 1 : 0

  name = "${var.cluster_name}-otel-collector-policy"
  role = aws_iam_role.otel_collector[0].id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect = "Allow"
        Action = [
          "logs:CreateLogGroup",
          "logs:CreateLogStream",
          "logs:PutLogEvents",
          "logs:DescribeLogStreams"
        ]
        Resource = "arn:aws:logs:*:*:*"
      },
      {
        Effect = "Allow"
        Action = [
          "cloudwatch:PutMetricData"
        ]
        Resource = "*"
      },
      {
        Effect = "Allow"
        Action = [
          "xray:PutTraceSegments",
          "xray:PutTelemetryRecords"
        ]
        Resource = "*"
      }
    ]
  })
}

# Service Account for OpenTelemetry
resource "kubernetes_service_account" "otel_collector" {
  count = var.create_otel_role ? 1 : 0

  metadata {
    name      = "otel-collector"
    namespace = "platform-tools"
    
    annotations = {
      "eks.amazonaws.com/role-arn" = aws_iam_role.otel_collector[0].arn
    }
  }

  depends_on = [kubernetes_namespace.teams]
}
