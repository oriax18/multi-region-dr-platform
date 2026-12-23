output "primary_vpc_id" {
  description = "VPC ID in the primary region (us-east-1)."
  value       = module.vpc_primary.vpc_id
}

output "secondary_vpc_id" {
  description = "VPC ID in the standby region (us-west-2)."
  value       = module.vpc_secondary.vpc_id
}

output "route53_zone_id" {
  description = "Hosted zone ID for DR failover records."
  value       = aws_route53_zone.orders.zone_id
}
output "primary_ecr_url" {
  description = "ECR repository URL in us-east-1."
  value       = aws_ecr_repository.orders_primary.repository_url
}

output "secondary_ecr_url" {
  description = "ECR repository URL in us-west-2."
  value       = aws_ecr_repository.orders_secondary.repository_url
}

output "ci_deployer_role_arn" {
  description = "IAM role ARN assumed by GitHub Actions via OIDC."
  value       = aws_iam_role.ci_ecr_deployer.arn
}