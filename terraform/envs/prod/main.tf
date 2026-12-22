locals {
  common_tags = {
    Project     = "multi-region-dr-platform"
    Environment = "prod"
  }
}

module "vpc_primary" {
  source = "../../modules/vpc"

  name            = "dr-primary"
  vpc_cidr        = "10.0.0.0/16"
  azs             = ["us-east-1a", "us-east-1b"]
  public_subnets  = ["10.0.1.0/24", "10.0.2.0/24"]
  private_subnets = ["10.0.10.0/24", "10.0.11.0/24"]
  tags            = local.common_tags
}

module "vpc_secondary" {
  source = "../../modules/vpc"
  providers = {
    aws = aws.secondary
  }

  name            = "dr-standby"
  vpc_cidr        = "10.1.0.0/16"
  azs             = ["us-west-2a", "us-west-2b"]
  public_subnets  = ["10.1.1.0/24", "10.1.2.0/24"]
  private_subnets = ["10.1.10.0/24", "10.1.11.0/24"]
  tags            = local.common_tags
}

resource "aws_route53_zone" "orders" {
  name = "orders.dr.internal"
}

resource "aws_route53_health_check" "primary_api" {
  fqdn              = "primary.orders.dr.internal"
  port              = 8080
  type              = "HTTP"
  resource_path     = "/health"
  failure_threshold = 3
  request_interval  = 30

  tags = merge(local.common_tags, {
    Name = "orders-primary-health"
  })
}

resource "aws_route53_record" "primary" {
  zone_id         = aws_route53_zone.orders.zone_id
  name            = "api.orders.dr.internal"
  type            = "A"
  ttl             = 60
  set_identifier  = "primary-us-east-1"
  health_check_id = aws_route53_health_check.primary_api.id
  records         = ["10.0.1.10"]

  failover_routing_policy {
    type = "PRIMARY"
  }
}

resource "aws_route53_record" "secondary" {
  zone_id        = aws_route53_zone.orders.zone_id
  name           = "api.orders.dr.internal"
  type           = "A"
  ttl            = 60
  set_identifier = "standby-us-west-2"
  records        = ["10.1.1.10"]

  failover_routing_policy {
    type = "SECONDARY"
  }
}