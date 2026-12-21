# Public zone. Delegated by hand from Google DNS (NS records for
# cert.trentonvanderwert.com), so recreating it means redoing that step.
# Every cluster's external-dns writes here, each with its own txtOwnerId
# (its cluster name), so it only changes records it created.
resource "aws_route53_zone" "public" {
  name = local.domain

  lifecycle {
    prevent_destroy = true
  }
}

# Private zone, visible only inside the VPC (e.g. pg.cnpg.cert.internal).
resource "aws_route53_zone" "internal" {
  name = "cert.internal"

  vpc {
    vpc_id = module.vpc.vpc_id
  }
}
