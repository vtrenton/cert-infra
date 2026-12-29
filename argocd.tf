# Argo CD is installed once by OpenTofu. After that the root app syncs
# argocd/root/, including argocd.yaml, and Argo CD manages itself.
# ignore_changes = all keeps OpenTofu from fighting Argo over the release.

resource "kubernetes_namespace_v1" "argocd" {
  metadata {
    name = "argocd"
  }
  depends_on = [module.eks]
}

resource "helm_release" "argocd" {
  name       = "argocd"
  namespace  = kubernetes_namespace_v1.argocd.metadata[0].name
  repository = "https://argoproj.github.io/argo-helm"
  chart      = "argo-cd"
  version    = "10.20.12"
  values     = [file("${path.module}/argocd/values/argo-cd.yaml")]

  # Pods pick up Pod Identity credentials only if the association exists when they start.
  depends_on = [aws_eks_pod_identity_association.this]

  lifecycle {
    ignore_changes = all
  }
}

# The root app: everything under argocd/root/ in this repo.
resource "helm_release" "argocd_root" {
  name       = "argocd-root"
  namespace  = kubernetes_namespace_v1.argocd.metadata[0].name
  repository = "https://argoproj.github.io/argo-helm"
  chart      = "argocd-apps"
  version    = "2.0.10"

  values = [yamlencode({
    applications = {
      root = {
        namespace = "argocd"
        project   = "default"
        source = {
          repoURL        = "https://github.com/vtrenton/cert-infra.git"
          targetRevision = "master"
          path           = "argocd/root"
        }
        destination = {
          server    = "https://kubernetes.default.svc"
          namespace = "argocd"
        }
        syncPolicy = {
          automated = { prune = true, selfHeal = true }
        }
      }
    }
  })]

  depends_on = [helm_release.argocd]
}
