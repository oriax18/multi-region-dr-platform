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