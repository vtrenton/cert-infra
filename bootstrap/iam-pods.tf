# Pod Identity roles shared by every cert-* cluster. Each cluster stack creates
# the associations (role ↔ namespace/service account) and any roles that only
# its own cluster uses.

locals {
  pod_roles = toset(["cert-lbc", "cert-ebs-csi", "cert-eso", "cert-dns"])
}

data "aws_iam_policy_document" "pod_trust" {
  statement {
    actions = ["sts:AssumeRole", "sts:TagSession"]
    principals {
      type        = "Service"
      identifiers = ["pods.eks.amazonaws.com"]
    }
    condition {
      test     = "StringEquals"
      variable = "aws:SourceAccount"
      values   = [local.account_id]
    }
    condition {
      test     = "ArnLike"
      variable = "aws:SourceArn"
      values   = [local.cert_clusters_arn]
    }
  }
}

resource "aws_iam_role" "pod" {
  for_each           = local.pod_roles
  name               = each.key
  assume_role_policy = data.aws_iam_policy_document.pod_trust.json
}

# ---- AWS Load Balancer Controller: upstream policy, v3.8.0 ----
resource "aws_iam_policy" "lbc" {
  name   = "cert-lbc"
  policy = file("${path.module}/policies/aws-load-balancer-controller.json")
}

resource "aws_iam_role_policy_attachment" "lbc" {
  role       = aws_iam_role.pod["cert-lbc"].name
  policy_arn = aws_iam_policy.lbc.arn
}

# ---- EBS CSI driver: AWS managed policy ----
resource "aws_iam_role_policy_attachment" "ebs_csi" {
  role       = aws_iam_role.pod["cert-ebs-csi"].name
  policy_arn = "arn:aws:iam::aws:policy/service-role/AmazonEBSCSIDriverPolicy"
}

# ---- External Secrets Operator ----
# Secrets are named <cluster>/<name>, e.g. cert-teleport/license.
# Each cluster reads only its own prefix (eks-cluster-name is a Pod Identity session tag).
# cert-cnpg may also write into cert-keycloak/ and cert-teleport/ (PushSecret of DB credentials),
# and cert-keycloak into cert-teleport/oidc.
data "aws_iam_policy_document" "eso" {
  statement {
    sid       = "ReadOwnPrefix"
    actions   = ["secretsmanager:GetSecretValue", "secretsmanager:DescribeSecret"]
    resources = ["arn:aws:secretsmanager:${var.region}:${local.account_id}:secret:$${aws:PrincipalTag/eks-cluster-name}/*"]
  }
  statement {
    sid = "CnpgPushesDbCredentials"
    actions = [
      "secretsmanager:CreateSecret",
      "secretsmanager:PutSecretValue",
      "secretsmanager:DescribeSecret",
      "secretsmanager:GetSecretValue",
      "secretsmanager:TagResource",
      "secretsmanager:DeleteSecret",
      # ESO calls this on every update, even though we set no resource policies.
      "secretsmanager:DeleteResourcePolicy",
    ]
    resources = [
      "arn:aws:secretsmanager:${var.region}:${local.account_id}:secret:cert-keycloak/*",
      "arn:aws:secretsmanager:${var.region}:${local.account_id}:secret:cert-teleport/*",
    ]
    condition {
      test     = "StringEquals"
      variable = "aws:PrincipalTag/eks-cluster-name"
      values   = ["cert-cnpg"]
    }
  }
  # The OIDC client secret that Keycloak and Teleport share. cert-keycloak
  # generates it once and reads it back; cert-teleport reads it as its own.
  statement {
    sid = "KeycloakOidcSecret"
    actions = [
      "secretsmanager:CreateSecret",
      "secretsmanager:PutSecretValue",
      "secretsmanager:DescribeSecret",
      "secretsmanager:GetSecretValue",
      "secretsmanager:TagResource",
      "secretsmanager:DeleteResourcePolicy",
    ]
    resources = ["arn:aws:secretsmanager:${var.region}:${local.account_id}:secret:cert-teleport/oidc*"]
    condition {
      test     = "StringEquals"
      variable = "aws:PrincipalTag/eks-cluster-name"
      values   = ["cert-keycloak"]
    }
  }
}

resource "aws_iam_role_policy" "eso" {
  name   = "eso"
  role   = aws_iam_role.pod["cert-eso"].id
  policy = data.aws_iam_policy_document.eso.json
}

# ---- DNS: external-dns + cert-manager (DNS-01) on every cluster ----
# One parent zone for everyone; external-dns's txtOwnerId keeps clusters off
# each other's records. Also the private zone (e.g. pg.cnpg.cert.internal).
data "aws_iam_policy_document" "dns" {
  statement {
    actions   = ["route53:ChangeResourceRecordSets", "route53:ListResourceRecordSets"]
    resources = [aws_route53_zone.public.arn, aws_route53_zone.internal.arn]
  }
  statement {
    actions   = ["route53:GetChange"]
    resources = ["arn:aws:route53:::change/*"]
  }
  statement {
    actions   = ["route53:ListHostedZones", "route53:ListHostedZonesByName", "route53:ListTagsForResource", "route53:ListTagsForResources"]
    resources = ["*"]
  }
}

resource "aws_iam_role_policy" "dns" {
  name   = "dns"
  role   = aws_iam_role.pod["cert-dns"].id
  policy = data.aws_iam_policy_document.dns.json
}
