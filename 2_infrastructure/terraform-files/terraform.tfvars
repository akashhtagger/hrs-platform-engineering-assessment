# AWS Configuration
aws_region  = "eu-central-1"
environment = "dev"
project_name = "platform-eng"
cost_center = "engineering"

# VPC Configuration
vpc_cidr = "10.0.0.0/16"

# EKS Cluster Configuration
cluster_version                = "1.31"
cluster_endpoint_public_access = true

# Node Group Configuration
node_instance_type    = "t3.medium"
node_desired_capacity = 3
node_min_capacity     = 2
node_max_capacity     = 10

# RDS Configuration
rds_engine_version          = "16.1"
rds_instance_class          = "db.t3.medium"
rds_allocated_storage       = 100
rds_max_allocated_storage   = 500
rds_database_name           = "platformdb"
rds_master_username         = "dbadmin"
rds_multi_az                = true
rds_backup_retention_period = 7
rds_deletion_protection     = true

# Feature Flags
enable_monitoring    = true
enable_auto_scaling  = true
