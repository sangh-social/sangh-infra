# What the deploy pipeline in monolith-backend may do. It can change code, never
# settings, permissions or any other infrastructure.

resource "aws_iam_role" "deploy" {
  name        = "${local.name}-deploy"
  description = "Deploys monolith-backend to ${var.env} from GitHub Actions."

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Principal = { Federated = data.aws_iam_openid_connect_provider.github.arn }
      Action    = "sts:AssumeRoleWithWebIdentity"
      Condition = {
        StringEquals = {
          "token.actions.githubusercontent.com:aud" = "sts.amazonaws.com"
          "token.actions.githubusercontent.com:sub" = var.deploy_subject
        }
      }
    }]
  })
}

locals {
  deploy_secret_arns = [
    "${local.deploy_secrets_arn}/MIGRATOR_DATABASE_URL", # sangh migrate up
    "${local.secrets_arn}/INTERNAL_SECRET",              # the deep health check
    "${local.secrets_arn}/REVIEW_ACCOUNT_CODE",          # the signed-in check
  ]
}

resource "aws_iam_role_policy" "deploy" {
  name = "deploy"
  role = aws_iam_role.deploy.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid      = "SignInToRegistry"
        Effect   = "Allow"
        Action   = "ecr:GetAuthorizationToken"
        Resource = "*" # AWS allows no narrower one
      },
      {
        Sid    = "PushAndPullImages"
        Effect = "Allow"
        Action = [
          "ecr:BatchCheckLayerAvailability", "ecr:BatchGetImage", "ecr:CompleteLayerUpload", "ecr:DescribeImages",
          "ecr:GetDownloadUrlForLayer", "ecr:InitiateLayerUpload", "ecr:PutImage", "ecr:UploadLayerPart",
        ]
        Resource = data.aws_ecr_repository.sangh.arn
      },
      {
        Sid    = "DeployCode"
        Effect = "Allow"
        Action = [
          "lambda:UpdateFunctionCode", "lambda:PublishVersion", "lambda:UpdateAlias",
          "lambda:GetAlias", "lambda:GetFunction", "lambda:GetFunctionConfiguration",
          "lambda:GetFunctionUrlConfig", "lambda:ListVersionsByFunction",
        ]
        Resource = flatten([
          for arn in [aws_lambda_function.api.arn, aws_lambda_function.worker.arn] : [arn, "${arn}:*"]
        ])
      },
      {
        Sid      = "ReadDeploySecrets"
        Effect   = "Allow"
        Action   = "ssm:GetParameter"
        Resource = local.deploy_secret_arns
      },
      {
        Sid      = "DecryptDeploySecrets"
        Effect   = "Allow"
        Action   = "kms:Decrypt"
        Resource = "arn:aws:kms:${local.region}:${local.account}:key/*"
        Condition = {
          StringEquals = {
            "kms:ViaService"                      = "ssm.${local.region}.amazonaws.com"
            "kms:EncryptionContext:PARAMETER_ARN" = local.deploy_secret_arns
          }
        }
      },
      {
        Sid      = "WatchAlarms"
        Effect   = "Allow"
        Action   = "cloudwatch:DescribeAlarms"
        Resource = "arn:aws:cloudwatch:${local.region}:${local.account}:alarm:*"
      },
    ]
  })
}
