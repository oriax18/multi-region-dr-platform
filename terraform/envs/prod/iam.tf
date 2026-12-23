resource "aws_iam_openid_connect_provider" "github" {
  url             = "https://token.actions.githubusercontent.com"
  client_id_list  = ["sts.amazonaws.com"]
  thumbprint_list = ["6938fd4d98bab03faadb97b34396831e3780aea1"]

  tags = local.common_tags
}

data "aws_iam_policy_document" "github_assume_role" {
  statement {
    effect  = "Allow"
    actions = ["sts:AssumeRoleWithWebIdentity"]

    principals {
      type        = "Federated"
      identifiers = [aws_iam_openid_connect_provider.github.arn]
    }

    condition {
      test     = "StringEquals"
      variable = "token.actions.githubusercontent.com:aud"
      values   = ["sts.amazonaws.com"]
    }

    condition {
      test     = "StringLike"
      variable = "token.actions.githubusercontent.com:sub"
      values   = ["repo:oriax18/multi-region-dr-platform:ref:refs/heads/main"]
    }
  }
}

resource "aws_iam_role" "ci_ecr_deployer" {
  name               = "dr-platform-ci-ecr-deployer"
  assume_role_policy = data.aws_iam_policy_document.github_assume_role.json

  tags = local.common_tags
}

data "aws_iam_policy_document" "ci_ecr_push" {
  statement {
    effect    = "Allow"
    actions   = ["ecr:GetAuthorizationToken"]
    resources = ["*"]
  }

  statement {
    effect = "Allow"
    actions = [
      "ecr:BatchCheckLayerAvailability",
      "ecr:CompleteLayerUpload",
      "ecr:InitiateLayerUpload",
      "ecr:PutImage",
      "ecr:UploadLayerPart",
      "ecr:BatchGetImage",
      "ecr:GetDownloadUrlForLayer"
    ]
    resources = [
      aws_ecr_repository.orders_primary.arn,
      aws_ecr_repository.orders_secondary.arn
    ]
  }
}

resource "aws_iam_role_policy" "ci_ecr_push" {
  name   = "ecr-push-dual-region"
  role   = aws_iam_role.ci_ecr_deployer.id
  policy = data.aws_iam_policy_document.ci_ecr_push.json
}