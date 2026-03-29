################################################################################
# Route53 - Hosted Zone (data source, must already exist in your account)
################################################################################

data "aws_route53_zone" "main" {
  name         = "chinmayto.com"
  private_zone = false
}

################################################################################
# ACM Certificate
################################################################################

resource "aws_acm_certificate" "nexus" {
  domain_name       = "nexus.chinmayto.com"
  validation_method = "DNS"

  lifecycle {
    create_before_destroy = true
  }

  tags = { Name = "nexus-acm-cert" }
}

################################################################################
# ACM DNS Validation Record
################################################################################

resource "aws_route53_record" "nexus_cert_validation" {
  for_each = {
    for dvo in aws_acm_certificate.nexus.domain_validation_options : dvo.domain_name => {
      name   = dvo.resource_record_name
      type   = dvo.resource_record_type
      record = dvo.resource_record_value
    }
  }

  zone_id = data.aws_route53_zone.main.zone_id
  name    = each.value.name
  type    = each.value.type
  ttl     = 60
  records = [each.value.record]

  allow_overwrite = true
}

################################################################################
# ACM Certificate Validation (waits until cert is issued)
################################################################################

resource "aws_acm_certificate_validation" "nexus" {
  certificate_arn         = aws_acm_certificate.nexus.arn
  validation_record_fqdns = [for r in aws_route53_record.nexus_cert_validation : r.fqdn]
}

################################################################################
# Route53 - Alias A Record pointing to ALB
################################################################################

resource "aws_route53_record" "nexus" {
  zone_id = data.aws_route53_zone.main.zone_id
  name    = "nexus.chinmayto.com"
  type    = "A"

  alias {
    name                   = aws_lb.nexus.dns_name
    zone_id                = aws_lb.nexus.zone_id
    evaluate_target_health = true
  }
}
