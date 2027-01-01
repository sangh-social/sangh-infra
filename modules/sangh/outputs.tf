output "api_url" {
  description = "Where the app finds the API."
  value       = "https://${local.api_host}"
}

output "function_url" {
  description = "The API's own address, for the smoke test."
  value       = aws_lambda_function_url.api.function_url
}

output "deploy_role_arn" {
  description = "The role for the deploy workflow in monolith-backend."
  value       = aws_iam_role.deploy.arn
}
