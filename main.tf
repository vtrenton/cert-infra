data "aws_caller_identity" "current" {}

data "terraform_remote_state" "bootstrap" {
  backend = "s3"
  config = {
    bucket = "cert-tfstate-321051512565"
    key    = "cert-infra/bootstrap.tfstate"
    region = "us-east-1"
  }
}

locals {
  bs           = data.terraform_remote_state.bootstrap.outputs
  account_id   = data.aws_caller_identity.current.account_id
  cluster_name = "cert-infra"

  # The other projects, which register their clusters with Argo on this hub.
  spokes = toset([for p in keys(local.bs.ci_apply_role_arns) : p if p != "infra"])
}
