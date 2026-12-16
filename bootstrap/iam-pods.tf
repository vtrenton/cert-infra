# EKS Pod Identity roles. Each project's cluster stack creates the associations
# (role ↔ namespace/service account). The trust policy limits which clusters
# can use each role.

locals {
  pod_roles = {
    # Shared: any of the four clusters.
    "cert-lbc"     = keys(local.clusters)
    "cert-ebs-csi" = keys(local.clusters)
    "cert-eso"     = keys(local.clusters)
    # One cluster only.
    "cert-cnpg-backup" = ["cnpg"]
    "cert-teleport"    = ["teleport"]
  }
  # Per-project DNS role used by both cert-manager and external-dns: cert-<p>-dns.
  dns_roles = { for p in local.projects : "cert-${p}-dns" => p }

  # Every pod role → the clusters allowed to use it.
  all_pod_roles = merge(local.pod_roles, { for r, p in local.dns_roles : r => [p] })
}

data "aws_iam_policy_document" "pod_trust" {
  for_each = local.all_pod_roles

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
      test     = "ArnEquals"
      variable = "aws:SourceArn"
      values   = [for p in each.value : local.clusters[p]]
    }
  }
}

resource "aws_iam_role" "pod" {
  for_each           = local.all_pod_roles
  name               = each.key
  assume_role_policy = data.aws_iam_policy_document.pod_trust[each.key].json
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
# cert-cnpg may also write into cert-keycloak/ and cert-teleport/ (PushSecret of DB credentials).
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
}

resource "aws_iam_role_policy" "eso" {
  name   = "eso"
  role   = aws_iam_role.pod["cert-eso"].id
  policy = data.aws_iam_policy_document.eso.json
}

# ---- CNPG backups (barman-cloud plugin) ----
data "aws_iam_policy_document" "cnpg_backup" {
  statement {
    actions   = ["s3:ListBucket", "s3:GetBucketLocation"]
    resources = ["arn:aws:s3:::${local.cnpg_backups_bucket}"]
  }
  statement {
    actions   = ["s3:GetObject", "s3:PutObject", "s3:DeleteObject"]
    resources = ["arn:aws:s3:::${local.cnpg_backups_bucket}/*"]
  }
}

resource "aws_iam_role_policy" "cnpg_backup" {
  name   = "cnpg-backup"
  role   = aws_iam_role.pod["cert-cnpg-backup"].id
  policy = data.aws_iam_policy_document.cnpg_backup.json
}

# ---- Teleport session recordings ----
data "aws_iam_policy_document" "teleport" {
  statement {
    actions = [
      "s3:ListBucket",
      "s3:ListBucketVersions",
      "s3:ListBucketMultipartUploads",
      "s3:GetBucketVersioning",
      "s3:GetEncryptionConfiguration",
      "s3:GetBucketLocation",
    ]
    resources = ["arn:aws:s3:::${local.teleport_records_bucket}"]
  }
  statement {
    actions = [
      "s3:GetObject",
      "s3:GetObjectVersion",
      "s3:PutObject",
      "s3:AbortMultipartUpload",
      "s3:ListMultipartUploadParts",
    ]
    resources = ["arn:aws:s3:::${local.teleport_records_bucket}/*"]
  }
}

resource "aws_iam_role_policy" "teleport" {
  name   = "teleport"
  role   = aws_iam_role.pod["cert-teleport"].id
  policy = data.aws_iam_policy_document.teleport.json
}

# ---- DNS: cert-manager (DNS-01 TXT records) + external-dns, own child zone only ----
# cert-cnpg also writes the private zone (pg.cnpg.cert.internal).
data "aws_iam_policy_document" "dns" {
  for_each = local.dns_roles

  statement {
    actions = ["route53:ChangeResourceRecordSets", "route53:ListResourceRecordSets"]
    resources = concat(
      [aws_route53_zone.project[each.value].arn],
      each.value == "cnpg" ? [aws_route53_zone.internal.arn] : [],
    )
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
  for_each = local.dns_roles
  name     = "dns"
  role     = aws_iam_role.pod[each.key].id
  policy   = data.aws_iam_policy_document.dns[each.key].json
}
