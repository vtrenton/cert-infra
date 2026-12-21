# Pod Identity associations on the hub: service account → role (shared roles
# from bootstrap, plus this cluster's own roles from iam.tf).
# They can exist before the service accounts do. The namespaces and service
# account names are the same on every cluster.

locals {
  pod_identity = {
    argocd-controller = { ns = "argocd", sa = "argocd-application-controller", role = aws_iam_role.argocd.arn }
    argocd-server     = { ns = "argocd", sa = "argocd-server", role = aws_iam_role.argocd.arn }
    lbc               = { ns = "kube-system", sa = "aws-load-balancer-controller", role = local.bs.pod_role_arns["cert-lbc"] }
    ebs-csi           = { ns = "kube-system", sa = "ebs-csi-controller-sa", role = local.bs.pod_role_arns["cert-ebs-csi"] }
    cert-manager      = { ns = "cert-manager", sa = "cert-manager", role = local.bs.pod_role_arns["cert-dns"] }
    external-dns      = { ns = "external-dns", sa = "external-dns", role = local.bs.pod_role_arns["cert-dns"] }
    eso               = { ns = "external-secrets", sa = "external-secrets", role = local.bs.pod_role_arns["cert-eso"] }
  }
}

resource "aws_eks_pod_identity_association" "this" {
  for_each        = local.pod_identity
  cluster_name    = module.eks.cluster_name
  namespace       = each.value.ns
  service_account = each.value.sa
  role_arn        = each.value.role
}
