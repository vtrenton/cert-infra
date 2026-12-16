# Public parent zone. Delegated by hand from Google DNS (NS records for
# cert.trentonvanderwert.com), so recreating it means redoing that step.
resource "aws_route53_zone" "public" {
  name = local.domain

  lifecycle {
    prevent_destroy = true
  }
}

# One child zone per project, e.g. teleport.cert.trentonvanderwert.com.
# Each cluster's cert-manager and external-dns may touch only its own child zone.
# Created here (not in the project stacks) so the zones and their delegation
# survive a project being switched off.
resource "aws_route53_zone" "project" {
  for_each = local.projects
  name     = "${each.key}.${local.domain}"
}

resource "aws_route53_record" "project_ns" {
  for_each = local.projects
  zone_id  = aws_route53_zone.public.zone_id
  name     = aws_route53_zone.project[each.key].name
  type     = "NS"
  ttl      = 300
  records  = aws_route53_zone.project[each.key].name_servers
}

# Private zone, visible only inside the VPC (e.g. pg.cnpg.cert.internal).
resource "aws_route53_zone" "internal" {
  name = "cert.internal"

  vpc {
    vpc_id = module.vpc.vpc_id
  }
}
