# Read by the project stacks with terraform_remote_state
# (key cert-infra/cluster.tfstate).

output "cluster_name" {
  value = module.eks.cluster_name
}

output "cluster_endpoint" {
  value = module.eks.cluster_endpoint
}

output "cluster_certificate_authority_data" {
  value = module.eks.cluster_certificate_authority_data
}

output "argocd_namespace" {
  value = kubernetes_namespace_v1.argocd.metadata[0].name
}

# Argo CD reaches each project cluster's private API endpoint from these nodes,
# so each project cluster allows 443 from this security group.
output "node_security_group_id" {
  value = module.eks.node_security_group_id
}
