# Costs $0.50 a month. The parent domain stays where it is: it only needs the NS
# records from the `name_servers` output (docs/runbooks/setup/3-global-and-dns.md).
resource "aws_route53_zone" "main" {
  name    = var.domain
  comment = "Sangh. Managed by Terraform."

  # Lets a change of domain delete the old zone while staging's records are still in it.
  # A plan that replaces the zone takes the API offline, so never approve one by accident.
  force_destroy = true
}

# Says that only Amazon may issue certificates here. Without this record, the rules of the
# parent domain count, and those often name only the company that runs it.
resource "aws_route53_record" "caa" {
  zone_id = aws_route53_zone.main.zone_id
  name    = var.domain
  type    = "CAA"
  ttl     = 300
  records = ["0 issue \"amazon.com\""]
}
