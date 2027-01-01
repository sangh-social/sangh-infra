# One role per function, each with only what its code calls.

locals {
  lambda_assume_role = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Principal = { Service = "lambda.amazonaws.com" }
      Action    = "sts:AssumeRole"
    }]
  })

  read_secrets = [
    {
      Sid    = "ReadSecrets"
      Effect = "Allow"
      Action = "ssm:GetParametersByPath"
      # AWS checks the path itself, with or without its last slash.
      Resource = [local.secrets_arn, "${local.secrets_arn}/*"]
    },
    {
      Sid      = "DecryptSecrets"
      Effect   = "Allow"
      Action   = "kms:Decrypt"
      Resource = "arn:aws:kms:${local.region}:${local.account}:key/*"
      # AWS creates the key itself, so its id is not known here. These conditions allow
      # only our own parameters, read through SSM.
      Condition = {
        StringEquals = { "kms:ViaService" = "ssm.${local.region}.amazonaws.com" }
        StringLike   = { "kms:EncryptionContext:PARAMETER_ARN" = "${local.secrets_arn}/*" }
      }
    },
  ]
}

resource "aws_iam_role" "api" {
  name               = "${local.name}-api"
  assume_role_policy = local.lambda_assume_role
}

resource "aws_iam_role_policy" "api" {
  name = "api"
  role = aws_iam_role.api.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = concat(local.read_secrets, [
      {
        Sid      = "WriteLogs"
        Effect   = "Allow"
        Action   = ["logs:CreateLogStream", "logs:PutLogEvents"]
        Resource = "${aws_cloudwatch_log_group.api.arn}:*"
      },
      {
        Sid      = "QueueJobs"
        Effect   = "Allow"
        Action   = "sqs:SendMessage"
        Resource = aws_sqs_queue.jobs.arn
      },
      {
        Sid    = "SendLoginCodes"
        Effect = "Allow"
        Action = "ses:SendEmail"
        # Every identity, not only our domain: in the sandbox AWS may also check the
        # recipient's. The condition still fixes the sender.
        Resource  = "arn:aws:ses:${local.region}:${local.account}:identity/*"
        Condition = { StringEquals = { "ses:FromAddress" = local.mail_address } }
      },
    ])
  })
}

resource "aws_iam_role" "worker" {
  name               = "${local.name}-worker"
  assume_role_policy = local.lambda_assume_role
}

resource "aws_iam_role_policy" "worker" {
  name = "worker"
  role = aws_iam_role.worker.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = concat(local.read_secrets, [
      {
        Sid      = "WriteLogs"
        Effect   = "Allow"
        Action   = ["logs:CreateLogStream", "logs:PutLogEvents"]
        Resource = "${aws_cloudwatch_log_group.worker.arn}:*"
      },
      {
        Sid    = "RunJobs"
        Effect = "Allow"
        Action = [
          "sqs:ReceiveMessage", "sqs:DeleteMessage", "sqs:GetQueueAttributes", # the trigger
          "sqs:ChangeMessageVisibility",                                       # the growing retry delays
          "sqs:SendMessage",                                                   # the daily sweep resends lost jobs
        ]
        Resource = aws_sqs_queue.jobs.arn
      },
    ])
  })
}
