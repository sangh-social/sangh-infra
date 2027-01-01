# Roles for this repository's own workflows. The backend's deploy role is separate and
# belongs to each environment (modules/sangh/deploy_role.tf).

locals {
  # Our repositories were created after July 15, 2026, so GitHub puts the owner and
  # repository ids in the subject. They are public. To see them:
  #   gh api repos/sangh-social/sangh-infra/actions/oidc/customization/sub
  this_repo = "repo:sangh-social@374981384/sangh-infra@1520603439"
}

# Reads what exists, to plan a pull request. GitHub gives no sign-in token to pull
# requests from forks, so only people who can push here can use it.
resource "aws_iam_role" "plan" {
  name        = "sangh-infra-plan"
  description = "Plans pull requests in sangh-infra. Read only."

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Principal = { Federated = aws_iam_openid_connect_provider.github.arn }
      Action    = "sts:AssumeRoleWithWebIdentity"
      Condition = {
        StringEquals = {
          "token.actions.githubusercontent.com:aud" = "sts.amazonaws.com"
          "token.actions.githubusercontent.com:sub" = "${local.this_repo}:pull_request"
        }
      }
    }]
  })
}

# A list of our own services instead of AWS's ReadOnlyAccess, which could also read the
# secrets in SSM, every log line and any other bucket in this account.
resource "aws_iam_role_policy" "plan" {
  name = "read"
  role = aws_iam_role.plan.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid    = "ReadSettings"
        Effect = "Allow"
        Action = [
          "acm:Describe*", "acm:List*",
          "budgets:ListTagsForResource", "budgets:ViewBudget",
          "cloudfront:Describe*", "cloudfront:Get*", "cloudfront:List*",
          "cloudwatch:Describe*", "cloudwatch:GetDashboard", "cloudwatch:List*",
          "ecr:Describe*", "ecr:GetLifecyclePolicy", "ecr:GetRepositoryPolicy", "ecr:List*",
          "iam:Get*", "iam:List*",
          "lambda:Get*", "lambda:List*",
          "logs:Describe*", "logs:ListTagsForResource",
          "route53:Get*", "route53:List*",
          "scheduler:Get*", "scheduler:List*",
          "ses:Get*", "ses:List*",
          "sns:Get*", "sns:List*",
          "sqs:GetQueueAttributes", "sqs:GetQueueUrl", "sqs:ListQueueTags",
        ]
        Resource = "*"
      },
      {
        Sid      = "ReadState"
        Effect   = "Allow"
        Action   = "s3:GetObject"
        Resource = ["${aws_s3_bucket.state.arn}/global/*", "${aws_s3_bucket.state.arn}/staging/*"]
      },
      {
        Sid      = "FindState"
        Effect   = "Allow"
        Action   = "s3:ListBucket"
        Resource = aws_s3_bucket.state.arn
      },
    ]
  })
}

# Applies merges to main. Not created until ci_apply_enabled is true: see
# docs/runbooks/switch-on-ci.md.
resource "aws_iam_role" "apply" {
  count = var.ci_apply_enabled ? 1 : 0

  name        = "sangh-infra-apply"
  description = "Applies merges to main in sangh-infra, after approval on GitHub."

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Principal = { Federated = aws_iam_openid_connect_provider.github.arn }
      Action    = "sts:AssumeRoleWithWebIdentity"
      Condition = {
        StringEquals = {
          "token.actions.githubusercontent.com:aud" = "sts.amazonaws.com"
          # Only a job in the GitHub environment `staging`, which must be limited to
          # main and need an approval.
          "token.actions.githubusercontent.com:sub" = "${local.this_repo}:environment:staging"
        }
      }
    }]
  })
}

# Terraform creates IAM roles, and whoever can do that can give themselves anything. So
# a shorter list would look safer without being safer; the approval is the protection.
resource "aws_iam_role_policy_attachment" "apply" {
  count = var.ci_apply_enabled ? 1 : 0

  role       = aws_iam_role.apply[0].name
  policy_arn = "arn:aws:iam::aws:policy/AdministratorAccess"
}
