# The only way in. CloudFront adds a secret header, and the API refuses anyone without it.

# Holds that secret. A header set on the origin itself would be simpler, but its value
# would end up in Terraform's state. `make secrets` writes the value here, so Terraform
# knows only the empty store.
resource "aws_cloudfront_key_value_store" "edge" {
  name    = local.name
  comment = "ORIGIN_SECRET for the API. Written by make secrets."
}

resource "aws_cloudfront_function" "viewer_request" {
  name                         = "${local.name}-viewer-request"
  comment                      = "Adds the origin secret and hides /internal/"
  runtime                      = "cloudfront-js-2.0"
  code                         = file("${path.module}/edge/viewer_request.js")
  key_value_store_associations = [aws_cloudfront_key_value_store.edge.arn]
}

# AWS's own policy that turns caching off. Answers differ per person, so none may be kept.
data "aws_cloudfront_cache_policy" "disabled" {
  name = "Managed-CachingDisabled"
}

# CloudFront drops most headers unless they are listed. Host must not be: Lambda needs
# its own. Content-Type is always forwarded. X-Internal-Secret is left out on purpose.
resource "aws_cloudfront_origin_request_policy" "api" {
  name    = "${local.name}-api"
  comment = "What the API reads from a request"

  headers_config {
    header_behavior = "whitelist"
    headers {
      items = [
        "Authorization",
        "CloudFront-Viewer-Address", # the caller's real address, for rate limits
        "Idempotency-Key",           # from Phase 2: safe repeats of create calls
        "X-App-Version",
        "X-Origin-Secret", # set by the function above
        "X-Platform",
      ]
    }
  }

  query_strings_config {
    query_string_behavior = "all"
  }

  cookies_config {
    cookie_behavior = "none" # the API uses none
  }
}

resource "aws_cloudfront_distribution" "api" {
  comment         = "${local.name} API"
  enabled         = true
  is_ipv6_enabled = true
  http_version    = "http2and3"
  aliases         = [local.api_host]
  price_class     = "PriceClass_200" # the cheapest one with locations in India

  origin {
    origin_id   = "api"
    domain_name = trimsuffix(trimprefix(aws_lambda_function_url.api.function_url, "https://"), "/")

    custom_origin_config {
      http_port              = 80 # required, but never used
      https_port             = 443
      origin_protocol_policy = "https-only"
      origin_ssl_protocols   = ["TLSv1.2"]
    }
  }

  default_cache_behavior {
    target_origin_id         = "api"
    viewer_protocol_policy   = "https-only" # a redirect would hide a token sent in the clear
    allowed_methods          = ["GET", "HEAD", "OPTIONS", "PUT", "POST", "PATCH", "DELETE"]
    cached_methods           = ["GET", "HEAD"]
    cache_policy_id          = data.aws_cloudfront_cache_policy.disabled.id
    origin_request_policy_id = aws_cloudfront_origin_request_policy.api.id

    function_association {
      event_type   = "viewer-request"
      function_arn = aws_cloudfront_function.viewer_request.arn
    }
  }

  # CloudFront keeps errors for 10 seconds unless told otherwise, so one person's 404
  # could be shown to another.
  dynamic "custom_error_response" {
    for_each = [400, 403, 404, 405, 414, 416, 500, 501, 502, 503, 504]

    content {
      error_code            = custom_error_response.value
      error_caching_min_ttl = 0
    }
  }

  restrictions {
    geo_restriction {
      restriction_type = "none"
    }
  }

  viewer_certificate {
    acm_certificate_arn      = aws_acm_certificate_validation.api.certificate_arn
    minimum_protocol_version = "TLSv1.2_2021"
    ssl_support_method       = "sni-only" # the other method costs $600 a month
  }
}
