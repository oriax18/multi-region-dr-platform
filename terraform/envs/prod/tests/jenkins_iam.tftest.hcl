mock_provider "aws" {}

run "jenkins_user_disabled" {
  command = plan

  override_data {
    target = data.aws_iam_policy_document.jenkins_ecr_push
    values = {
      json = jsonencode({
        Version = "2012-10-17"
        Statement = [
          {
            Effect   = "Allow"
            Action   = "ecr:GetAuthorizationToken"
            Resource = "*"
          }
        ]
      })
    }
  }

  variables {
    create_jenkins_iam_user = false
    kms_signing_key_arn     = ""
  }

  assert {
    condition     = output.jenkins_ci_user_name == null
    error_message = "Expected jenkins_ci_user_name to be null when create_jenkins_iam_user is false"
  }
}