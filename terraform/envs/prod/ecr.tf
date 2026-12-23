resource "aws_ecr_repository" "orders_primary" {
  name                 = "orders-api"
  image_tag_mutability = "IMMUTABLE"
  force_delete         = true

  image_scanning_configuration {
    scan_on_push = true
  }
  tags = merge(local.common_tags, {
    Name = "orders-api-primary"
  })
}

resource "aws_ecr_lifecycle_policy" "orders_primary" {
  repository = aws_ecr_repository.orders_primary.name

  policy = jsonencode({
    rules = [
      {
        rulePriority = 1
        description  = "Expire untagged images older than 7 days"
        selection = {
          tagStatus   = "untagged"
          countType   = "sinceImagePushed"
          countUnit   = "days"
          countNumber = 7
        }
        action = {
          type = "expire"
        }
      }
    ]
  })
}


resource "aws_ecr_repository" "orders_secondary" {
  provider             = aws.secondary
  name                 = "orders-api"
  image_tag_mutability = "IMMUTABLE"
  force_delete         = true

  image_scanning_configuration {
    scan_on_push = true
  }
  tags = merge(local.common_tags, {
    Name = "orders-api-standby"
  })
}

resource "aws_ecr_lifecycle_policy" "orders_secondary" {
  repository = aws_ecr_repository.orders_secondary.name

  policy = jsonencode({
    rules = [
      {
        rulePriority = 1
        description  = "Expire untagged images older than 7 days"
        selection = {
          tagStatus   = "untagged"
          countType   = "sinceImagePushed"
          countUnit   = "days"
          countNumber = 7
        }
        action = {
          type = "expire"
        }
      }
    ]
  })
}