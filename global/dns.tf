# Costs $0.50 a month. The parent domain stays where it is: it only needs the NS
# records from the `name_servers` output (docs/runbooks/setup/3-global-and-dns.md).
resource "aws_route53_zone" "main" {
  name    = var.domain
  comment = "Sangh. Managed by Terraform."

  # Lets a change of domain delete the old zone while staging's records are still in it.
  # A plan that replaces the zone takes the API offline, so never approve one by accident.
  force_destroy = true
}
