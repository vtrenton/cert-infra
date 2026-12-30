# What each project's CI may do on the hub: manage its own Argo cluster secret
# (cluster-cert-<p>) and its own Application (cert-<p>) in the argocd namespace.
# Plus reading CRDs, below. Nothing else. The access entries in eks.tf put the CI roles in these groups.
#
# "create" can't be limited by name in Kubernetes RBAC; the rest can.

resource "kubernetes_role_v1" "spoke_apply" {
  for_each = local.spokes
  metadata {
    name      = "cert-${each.key}-apply"
    namespace = kubernetes_namespace_v1.argocd.metadata[0].name
  }
  rule {
    api_groups = [""]
    resources  = ["secrets"]
    verbs      = ["create"]
  }
  rule {
    api_groups     = [""]
    resources      = ["secrets"]
    resource_names = ["cluster-cert-${each.key}"]
    verbs          = ["get", "update", "patch", "delete"]
  }
  rule {
    api_groups = ["argoproj.io"]
    resources  = ["applications"]
    verbs      = ["create"]
  }
  rule {
    api_groups     = ["argoproj.io"]
    resources      = ["applications"]
    resource_names = ["cert-${each.key}"]
    verbs          = ["get", "update", "patch", "delete"]
  }
}

resource "kubernetes_role_v1" "spoke_plan" {
  for_each = local.spokes
  metadata {
    name      = "cert-${each.key}-plan"
    namespace = kubernetes_namespace_v1.argocd.metadata[0].name
  }
  rule {
    api_groups     = [""]
    resources      = ["secrets"]
    resource_names = ["cluster-cert-${each.key}"]
    verbs          = ["get"]
  }
  rule {
    api_groups     = ["argoproj.io"]
    resources      = ["applications"]
    resource_names = ["cert-${each.key}"]
    verbs          = ["get"]
  }
}

resource "kubernetes_role_binding_v1" "spoke" {
  for_each = {
    for pair in setproduct(tolist(local.spokes), ["apply", "plan"]) :
    "${pair[0]}-${pair[1]}" => { project = pair[0], kind = pair[1] }
  }
  metadata {
    name      = "cert-${each.value.project}-${each.value.kind}"
    namespace = kubernetes_namespace_v1.argocd.metadata[0].name
  }
  role_ref {
    api_group = "rbac.authorization.k8s.io"
    kind      = "Role"
    name      = "cert-${each.value.project}-${each.value.kind}"
  }
  subject {
    kind      = "Group"
    name      = "cert-${each.value.project}-${each.value.kind}"
    api_group = "rbac.authorization.k8s.io"
  }
}

# OpenTofu looks up the Application CRD before it manages an Application.
# Read-only, and CRDs hold no data.
resource "kubernetes_cluster_role_v1" "spoke_crds" {
  metadata {
    name = "cert-spoke-crds"
  }
  rule {
    api_groups = ["apiextensions.k8s.io"]
    resources  = ["customresourcedefinitions"]
    verbs      = ["get", "list"]
  }
}

resource "kubernetes_cluster_role_binding_v1" "spoke_crds" {
  metadata {
    name = "cert-spoke-crds"
  }
  role_ref {
    api_group = "rbac.authorization.k8s.io"
    kind      = "ClusterRole"
    name      = kubernetes_cluster_role_v1.spoke_crds.metadata[0].name
  }
  dynamic "subject" {
    for_each = setproduct(tolist(local.spokes), ["apply", "plan"])
    content {
      kind      = "Group"
      name      = "cert-${subject.value[0]}-${subject.value[1]}"
      api_group = "rbac.authorization.k8s.io"
    }
  }
}
