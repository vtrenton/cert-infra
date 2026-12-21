terraform {
  backend "s3" {
    bucket       = "cert-tfstate-321051512565"
    key          = "cert-infra/bootstrap.tfstate"
    region       = "us-east-1"
    use_lockfile = true
  }
}
