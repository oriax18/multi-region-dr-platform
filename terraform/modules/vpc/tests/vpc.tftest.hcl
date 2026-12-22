mock_provider "aws" {}

run "validates_ha_subnets_and_lb_tags" {
  command = plan

  variables {
    name            = "dr-primary-east"
    vpc_cidr        = "10.0.0.0/16"
    azs             = ["us-east-1a", "us-east-1b"]
    public_subnets  = ["10.0.1.0/24", "10.0.2.0/24"]
    private_subnets = ["10.0.10.0/24", "10.0.11.0/24"]
    tags = {
      Environment = "prod"
      Service     = "orders"
    }
  }

  assert {
    condition     = aws_vpc.this.enable_dns_hostnames == true
    error_message = "DNS hostnames must stay enabled for node registration."
  }

  assert {
    condition     = length(aws_subnet.private) == 2
    error_message = "Expected two private subnets across availability zones."
  }

  assert {
    condition     = aws_subnet.public[0].tags["kubernetes.io/role/elb"] == "1"
    error_message = "Public subnets must carry the external ALB discovery tag."
  }
}