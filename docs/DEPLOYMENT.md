# Deployment Guide

## Terraform Deployment

terraform init
terraform plan
terraform apply

## Kubernetes Bootstrap

kubectl apply -f namespaces/
kubectl apply -f observability/

## CI/CD Deployment

GitHub Actions builds images → Push to ECR → ArgoCD deploys to EKS.
