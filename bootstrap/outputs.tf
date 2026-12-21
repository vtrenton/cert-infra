# Read by the other stacks with terraform_remote_state
# (bucket cert-tfstate-<account>, key cert-infra/bootstrap.tfstate).

output "region" {
  value = var.region
}

# ---- DNS ----

# Put these name servers into Google DNS as NS records for "cert".
output "public_zone_name_servers" {
  value = aws_route53_zone.public.name_servers
}

output "domain" {
  value = local.domain
}

output "public_zone_id" {
  value = aws_route53_zone.public.zone_id
}

output "internal_zone_id" {
  value = aws_route53_zone.internal.zone_id
}

# ---- Network ----

output "vpc_id" {
  value = module.vpc.vpc_id
}

output "vpc_cidr" {
  value = module.vpc.vpc_cidr_block
}

output "private_subnet_ids" {
  value = module.vpc.private_subnets
}

output "public_subnet_ids" {
  value = module.vpc.public_subnets
}

# ---- IAM ----

output "eks_cluster_role_arn" {
  value = aws_iam_role.eks_cluster.arn
}

output "eks_node_role_arn" {
  value = aws_iam_role.eks_node.arn
}

# Shared Pod Identity roles, keyed by name: cert-lbc, cert-ebs-csi, cert-eso, cert-dns.
output "pod_role_arns" {
  value = { for k, r in aws_iam_role.pod : k => r.arn }
}

# Cluster stacks create their own roles with this path and boundary.
output "workload_role_path" {
  value = local.workload_role_path
}

output "workload_boundary_arn" {
  value = aws_iam_policy.workload_boundary.arn
}

# Keyed by project; used for the hub's EKS access entries.
output "ci_apply_role_arns" {
  value = { for k, r in aws_iam_role.ci_apply : k => r.arn }
}

output "ci_plan_role_arns" {
  value = { for k, r in aws_iam_role.ci_plan : k => r.arn }
}

# ---- Storage ----
# The data buckets stay in bootstrap so they outlive any cluster.

output "tfstate_bucket" {
  value = aws_s3_bucket.tfstate.bucket
}

output "cnpg_backups_bucket" {
  value = aws_s3_bucket.cnpg_backups.bucket
}

output "teleport_recordings_bucket" {
  value = aws_s3_bucket.teleport_recordings.bucket
}

output "teleport_license_secret_arn" {
  value = aws_secretsmanager_secret.teleport_license.arn
}
