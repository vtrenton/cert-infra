variable "region" {
  type    = string
  default = "us-east-1"
}

# Set in terraform.tfvars (gitignored), so the address stays out of the public repo.
variable "budget_email" {
  type        = string
  description = "Where budget alerts go."
}
