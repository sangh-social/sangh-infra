output "api_url" {
  description = "Where the app finds the API."
  value       = module.sangh.api_url
}

output "function_url" {
  description = "The API's own address, for the smoke test."
  value       = module.sangh.function_url
}

output "deploy_role_arn" {
  description = "The role for the deploy workflow in monolith-backend."
  value       = module.sangh.deploy_role_arn
}
