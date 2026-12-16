data "aws_caller_identity" "current" {}

locals {
  account_id   = data.aws_caller_identity.current.account_id
  domain       = "cert.trentonvanderwert.com"
  github_owner = "vtrenton"

  # One entry per cert-* project. Each has a repo, a cluster and a child zone of the same name.
  projects = toset(["infra", "cnpg", "keycloak", "teleport"])
  repos    = { for p in local.projects : p => "cert-${p}" }
  clusters = { for p in local.projects : p => "arn:aws:eks:${var.region}:${local.account_id}:cluster/cert-${p}" }

  # Bucket names, used here for IAM and created in storage.tf.
  tfstate_bucket          = "cert-tfstate-${local.account_id}"
  cnpg_backups_bucket     = "cert-cnpg-backups-${local.account_id}"
  teleport_records_bucket = "cert-teleport-recordings-${local.account_id}"
}
