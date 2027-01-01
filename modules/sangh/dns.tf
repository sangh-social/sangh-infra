resource "aws_acm_certificate" "api" {
  provider = aws.us_east_1

  domain_name       = local.api_host
  validation_method = "DNS"

  lifecycle {
    create_before_destroy = true # a certificate in use cannot be deleted
  }
}

# Proves to AWS that the domain is ours. One name needs one record; for_each would put
# the domain in the resource address, which CI prints in public.
resource "aws_route53_record" "certificate" {
  zone_id         = data.aws_route53_zone.main.zone_id
  name            = one(aws_acm_certificate.api.domain_validation_options).resource_record_name
  type            = one(aws_acm_certificate.api.domain_validation_options).resource_record_type
  records         = [one(aws_acm_certificate.api.domain_validation_options).resource_record_value]
  ttl             = 300
  allow_overwrite = true
}

# Waits until AWS has seen the record. It never does if the parent domain lacks the NS
# records, so check those before the first apply.
resource "aws_acm_certificate_validation" "api" {
  provider = aws.us_east_1

  certificate_arn         = aws_acm_certificate.api.arn
  validation_record_fqdns = [aws_route53_record.certificate.fqdn]

  timeouts {
    create = "20m"
  }
}

# A for IPv4 and AAAA for IPv6. Alias records to CloudFront are free to look up.
resource "aws_route53_record" "api" {
  for_each = toset(["A", "AAAA"])

  zone_id = data.aws_route53_zone.main.zone_id
  name    = local.api_host
  type    = each.key

  alias {
    name                   = aws_cloudfront_distribution.api.domain_name
    zone_id                = aws_cloudfront_distribution.api.hosted_zone_id
    evaluate_target_health = false
  }
}
