variable "create_jenkins_iam_user" {
  type        = bool
  default     = true
  description = "Create an IAM user for local/self-hosted Jenkins ECR push; set false when using an EC2/EKS instance or pod role."
}

variable "kms_signing_key_arn" {
  type        = string
  default     = ""
  description = "Optional AWS KMS key ARN for Cosign digest signing; leave empty to omit KMS permissions."
}

data "aws_caller_identity" "current" {}

data "aws_iam_policy_document" "jenkins_ecr_push" {
  statement {
    sid       = "EcrAuthToken"
    effect    = "Allow"
    actions   = ["ecr:GetAuthorizationToken"]
    resources = ["*"]
  }

  statement {
    sid    = "OrdersApiPushPullDualRegion"
    effect = "Allow"
    actions = [
      "ecr:BatchCheckLayerAvailability",
      "ecr:BatchGetImage",
      "ecr:CompleteLayerUpload",
      "ecr:DescribeImages",
      "ecr:DescribeRepositories",
      "ecr:GetDownloadUrlForLayer",
      "ecr:InitiateLayerUpload",
      "ecr:ListImages",
      "ecr:PutImage",
      "ecr:UploadLayerPart"
    ]
    resources = [
      "arn:aws:ecr:us-east-1:${data.aws_caller_identity.current.account_id}:repository/orders-api",
      "arn:aws:ecr:us-west-2:${data.aws_caller_identity.current.account_id}:repository/orders-api"
    ]
  }

  dynamic "statement" {
    for_each = var.kms_signing_key_arn != "" ? [1] : []
    content {
      sid       = "CosignKmsSign"
      effect    = "Allow"
      actions   = ["kms:Sign", "kms:GetPublicKey", "kms:DescribeKey"]
      resources = [var.kms_signing_key_arn]
    }
  }
}

resource "aws_iam_policy" "jenkins_ecr_push" {
  name        = "dr-platform-jenkins-ecr-push"
  description = "Least-privilege ECR push/pull (and optional Cosign KMS signing) for Jenkins."
  policy      = data.aws_iam_policy_document.jenkins_ecr_push.json
}

resource "aws_iam_user" "jenkins_ci" {
  count = var.create_jenkins_iam_user ? 1 : 0
  name  = "dr-platform-jenkins-ci"
}

resource "aws_iam_user_policy_attachment" "jenkins_ci_ecr" {
  count      = var.create_jenkins_iam_user ? 1 : 0
  user       = aws_iam_user.jenkins_ci[0].name
  policy_arn = aws_iam_policy.jenkins_ecr_push.arn
}