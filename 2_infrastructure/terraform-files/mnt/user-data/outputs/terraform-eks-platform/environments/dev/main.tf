locals {
  cluster_name = "${var.project_name}-${var.environment}-eks"
  
  common_tags = {
    Environment = var.environment
    Project     = var.project_name
    ManagedBy   = "Terraform"
  }

  # Team namespaces for multi-tenancy
  team_namespaces = [
    "team-a",
    "team-b",
    "team-c",
    "team-d",
    "team-e",
    "platform-tools"
  ]
}

# Data source for availability zones
data "aws_availability_zones" "available" {
  state = "available"
  filter {
    name   = "zone-type"
    values = ["availability-zone"]
  }
}

# KMS Key for encryption
resource "aws_kms_key" "platform" {
  description             = "KMS key for ${local.cluster_name} platform encryption"
  deletion_window_in_days = 10
  enable_key_rotation     = true

  tags = merge(
    local.common_tags,
    {
      Name = "${local.cluster_name}-encryption-key"
    }
  )
}

resource "aws_kms_alias" "platform" {
  name          = "alias/${local.cluster_name}-encryption"
  target_key_id = aws_kms_key.platform.key_id
}

# VPC Module
module "vpc" {
  source = "../../modules/vpc"

  project_name        = var.project_name
  environment         = var.environment
  vpc_cidr            = var.vpc_cidr
  availability_zones  = slice(data.aws_availability_zones.available.names, 0, 2)
  enable_nat_gateway  = true
  single_nat_gateway  = false
  enable_dns_hostnames = true
  enable_dns_support   = true

  tags = local.common_tags
}

# IAM Module
module "iam" {
  source = "../../modules/iam"

  project_name   = var.project_name
  environment    = var.environment
  cluster_name   = local.cluster_name
  oidc_provider_arn = module.eks.oidc_provider_arn
  
  tags = local.common_tags
}

# EKS Cluster Module
module "eks" {
  source = "../../modules/eks"

  cluster_name    = local.cluster_name
  cluster_version = var.cluster_version
  
  vpc_id          = module.vpc.vpc_id
  subnet_ids      = module.vpc.private_subnet_ids
  
  cluster_role_arn = module.iam.cluster_role_arn
  
  cluster_endpoint_private_access = true
  cluster_endpoint_public_access  = var.cluster_endpoint_public_access
  
  cluster_encryption_config = {
    provider_key_arn = aws_kms_key.platform.arn
    resources        = ["secrets"]
  }

  tags = local.common_tags
}

# EKS Node Groups Module
module "node_groups" {
  source = "../../modules/node-groups"

  cluster_name    = module.eks.cluster_name
  node_role_arn   = module.iam.node_role_arn
  subnet_ids      = module.vpc.private_subnet_ids
  
  node_groups = {
    general = {
      name           = "general-purpose"
      instance_types = [var.node_instance_type]
      capacity_type  = "ON_DEMAND"
      
      scaling_config = {
        desired_size = var.node_desired_capacity
        max_size     = var.node_max_capacity
        min_size     = var.node_min_capacity
      }
      
      disk_size = 50
      
      labels = {
        role = "general"
      }
      
      taints = []
    }
    
    spot = {
      name           = "spot-workers"
      instance_types = ["t3.medium", "t3a.medium"]
      capacity_type  = "SPOT"
      
      scaling_config = {
        desired_size = 2
        max_size     = 10
        min_size     = 0
      }
      
      disk_size = 50
      
      labels = {
        role = "spot"
      }
      
      taints = [{
        key    = "spot"
        value  = "true"
        effect = "NoSchedule"
      }]
    }
  }

  tags = local.common_tags

  depends_on = [module.eks]
}

# ECR Repositories Module
module "ecr" {
  source = "../../modules/ecr"

  project_name = var.project_name
  environment  = var.environment
  
  repositories = concat(
    local.team_namespaces,
    ["platform-shared", "monitoring", "ingress"]
  )
  
  enable_image_scanning = true
  image_tag_mutability  = "MUTABLE"
  
  lifecycle_policy = {
    untagged_image_retention_days = 7
    tagged_image_count_limit      = 30
  }

  tags = local.common_tags
}

# RDS PostgreSQL Module
module "rds" {
  source = "../../modules/rds"

  identifier     = "${var.project_name}-${var.environment}-postgres"
  engine_version = var.rds_engine_version
  instance_class = var.rds_instance_class
  
  allocated_storage     = var.rds_allocated_storage
  max_allocated_storage = var.rds_max_allocated_storage
  storage_encrypted     = true
  kms_key_id           = aws_kms_key.platform.arn
  
  database_name = var.rds_database_name
  username      = var.rds_master_username
  
  vpc_id             = module.vpc.vpc_id
  subnet_ids         = module.vpc.private_subnet_ids
  allowed_cidr_blocks = [var.vpc_cidr]
  
  multi_az               = var.rds_multi_az
  backup_retention_period = var.rds_backup_retention_period
  backup_window          = "03:00-04:00"
  maintenance_window     = "mon:04:00-mon:05:00"
  
  enabled_cloudwatch_logs_exports = ["postgresql", "upgrade"]
  
  deletion_protection = var.rds_deletion_protection

  tags = local.common_tags
}

# S3 Buckets Module
module "s3" {
  source = "../../modules/s3"

  project_name = var.project_name
  environment  = var.environment
  
  buckets = {
    artifacts = {
      name_suffix = "artifacts"
      versioning  = true
      lifecycle_rules = [
        {
          id      = "delete-old-versions"
          enabled = true
          noncurrent_version_expiration_days = 90
        }
      ]
    }
    
    logs = {
      name_suffix = "logs"
      versioning  = false
      lifecycle_rules = [
        {
          id      = "expire-logs"
          enabled = true
          expiration_days = 90
        }
      ]
    }
    
    backups = {
      name_suffix = "backups"
      versioning  = true
      lifecycle_rules = [
        {
          id      = "transition-to-glacier"
          enabled = true
          transition_days = 30
          storage_class   = "GLACIER"
        }
      ]
    }
  }
  
  kms_key_id = aws_kms_key.platform.arn

  tags = local.common_tags
}

# Kubernetes Bootstrap Module
module "kubernetes_bootstrap" {
  source = "../../modules/kubernetes-bootstrap"

  cluster_name     = module.eks.cluster_name
  team_namespaces  = local.team_namespaces
  
  # Resource quotas per namespace
  resource_quota = {
    requests_cpu    = "4"
    requests_memory = "8Gi"
    limits_cpu      = "8"
    limits_memory   = "16Gi"
    pods            = "20"
  }
  
  # Limit ranges per namespace
  limit_range = {
    default_request_cpu    = "100m"
    default_request_memory = "128Mi"
    default_limit_cpu      = "500m"
    default_limit_memory   = "512Mi"
  }
  
  # IRSA roles
  oidc_provider_arn = module.eks.oidc_provider_arn
  
  # OpenTelemetry IAM permissions
  create_otel_role = true
  
  tags = local.common_tags

  depends_on = [module.node_groups]
}

# Secrets Manager for sensitive data
resource "aws_secretsmanager_secret" "rds_password" {
  name_prefix = "${local.cluster_name}-rds-master-"
  description = "Master password for RDS PostgreSQL"
  kms_key_id  = aws_kms_key.platform.arn

  tags = local.common_tags
}

resource "aws_secretsmanager_secret_version" "rds_password" {
  secret_id     = aws_secretsmanager_secret.rds_password.id
  secret_string = module.rds.master_password
}

# Secrets for application configs
resource "aws_secretsmanager_secret" "app_configs" {
  for_each = toset(local.team_namespaces)
  
  name_prefix = "${local.cluster_name}-${each.key}-config-"
  description = "Application configuration for ${each.key}"
  kms_key_id  = aws_kms_key.platform.arn

  tags = merge(
    local.common_tags,
    {
      Team = each.key
    }
  )
}
