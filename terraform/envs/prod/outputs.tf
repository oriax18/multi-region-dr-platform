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

output "jenkins_ecr_policy_arn" {
  description = "IAM policy ARN granting Jenkins dual-region ECR push and optional Cosign KMS sign permissions."
  value       = aws_iam_policy.jenkins_ecr_push.arn
}

output "jenkins_ci_user_name" {
  description = "IAM user name for Jenkins CI credentials when create_jenkins_iam_user is true."
  value       = try(aws_iam_user.jenkins_ci[0].name, null)
}