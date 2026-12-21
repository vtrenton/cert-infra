data "aws_caller_identity" "current" {}

locals {
  account_id   = data.aws_caller_identity.current.account_id
  domain       = "cert.trentonvanderwert.com"
  github_owner = "vtrenton"

  # One entry per cert-* repo. Bootstrap only creates their CI roles; each repo's
  # own stack creates its cluster and anything that belongs to it alone.
  projects = toset(["infra", "cnpg", "keycloak", "teleport"])
  repos    = { for p in local.projects : p => "cert-${p}" }

  # Any cert-* EKS cluster in this account (for the shared Pod Identity roles).
  cert_clusters_arn = "arn:aws:eks:${var.region}:${local.account_id}:cluster/cert-*"

  # Roles the cluster stacks create live under this IAM path, so CI can manage
  # them without being able to touch the CI roles themselves.
  workload_role_path = "/workload/"

  # Bucket names, used here for IAM and created in storage.tf.
  tfstate_bucket          = "cert-tfstate-${local.account_id}"
  cnpg_backups_bucket     = "cert-cnpg-backups-${local.account_id}"
  teleport_records_bucket = "cert-teleport-recordings-${local.account_id}"
}
