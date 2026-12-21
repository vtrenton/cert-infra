# Roles only this cluster uses. Created under /workload/ with the bootstrap
# permissions boundary; CI may create nothing else.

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
      test     = "ArnEquals"
      variable = "aws:SourceArn"
      values   = [module.eks.cluster_arn]
    }
  }
}

# Argo CD. No AWS permissions: it only signs EKS tokens to reach the project
# clusters, and each project cluster gives this role an access entry.
resource "aws_iam_role" "argocd" {
  name                 = "cert-infra-argocd"
  path                 = local.bs.workload_role_path
  permissions_boundary = local.bs.workload_boundary_arn
  assume_role_policy   = data.aws_iam_policy_document.pod_trust.json
}
