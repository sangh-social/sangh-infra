data "aws_caller_identity" "current" {}

# One repository for every environment: production runs the image that passed on staging.
# Storage costs $0.10 per GB a month.
resource "aws_ecr_repository" "sangh" {
  name = "sangh"
  # A tag can never point at a different image later.
  image_tag_mutability = "IMMUTABLE"

  image_scanning_configuration {
    scan_on_push = true # basic scanning, which is free
  }
}

# Lambda reads the image when a function is created or changed.
resource "aws_ecr_repository_policy" "lambda" {
  repository = aws_ecr_repository.sangh.name

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Sid       = "LambdaReadsImages"
      Effect    = "Allow"
      Principal = { Service = "lambda.amazonaws.com" }
      Action    = ["ecr:BatchGetImage", "ecr:GetDownloadUrlForLayer"]
      Condition = {
        StringEquals = { "aws:SourceAccount" = data.aws_caller_identity.current.account_id }
      }
    }]
  })
}

# Before production exists, protect its images here: this rule counts pushes, so many
# staging deploys could delete the image that production still runs.
resource "aws_ecr_lifecycle_policy" "sangh" {
  repository = aws_ecr_repository.sangh.name

  policy = jsonencode({
    rules = [{
      rulePriority = 1
      description  = "Keep the newest 20 images, enough to roll back"
      selection = {
        tagStatus   = "any"
        countType   = "imageCountMoreThan"
        countNumber = 20
      }
      action = { type = "expire" }
    }]
  })
}
