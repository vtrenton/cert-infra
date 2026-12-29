# Registers the hub with its own Argo CD, so the add-on ApplicationSets in
# argocd/root/ cover it the same way as the project clusters. Project stacks
# create the same kind of secret (cluster-cert-<p>) for theirs.
#
# addons = "true" opts a cluster in to the shared add-ons. To switch a cluster
# off, remove the label first and let Argo prune, then delete the secret: Argo
# can't clean up a cluster it no longer has a secret for.
#
# Nothing sensitive in here: Argo uses its own service account on the hub.
resource "kubernetes_secret_v1" "argocd_cluster" {
  metadata {
    name      = "cluster-${local.cluster_name}"
    namespace = kubernetes_namespace_v1.argocd.metadata[0].name
    labels = {
      "argocd.argoproj.io/secret-type" = "cluster"
      addons                           = "true"
    }
  }

  data = {
    name   = local.cluster_name
    server = "https://kubernetes.default.svc"
    config = jsonencode({ tlsClientConfig = { insecure = false } })
  }
}
