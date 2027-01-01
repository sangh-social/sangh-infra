output "name_servers" {
  description = "Add these as NS records for the subdomain, where the parent domain is managed."
  value       = aws_route53_zone.main.name_servers
}
