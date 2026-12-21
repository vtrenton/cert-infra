module "eks" {
  source  = "terraform-aws-modules/eks/aws"
  version = "21.30.2"

  name               = local.cluster_name
  kubernetes_version = var.kubernetes_version

  vpc_id     = local.bs.vpc_id
  subnet_ids = local.bs.private_subnet_ids

  # Public endpoint for GitHub runners and your laptop (IAM still decides who
  # gets in); private endpoint for traffic from inside the VPC.
  endpoint_public_access  = true
  endpoint_private_access = true

  # IAM roles come from bootstrap, so CI never creates IAM.
  create_iam_role = false
  iam_role_arn    = local.bs.eks_cluster_role_arn

  # Frugal defaults: EKS already encrypts secrets with an AWS-owned key,
  # Pod Identity replaces IRSA, and control plane logs cost money.
  create_kms_key              = false
  encryption_config           = null
  enable_irsa                 = false
  enabled_log_types           = []
  create_cloudwatch_log_group = false

  authentication_mode                      = "API"
  enable_cluster_creator_admin_permissions = false

  addons = {
    vpc-cni = {
      addon_version  = "v1.23.4-eksbuild.3"
      before_compute = true
    }
    eks-pod-identity-agent = {
      addon_version  = "v1.5.0-eksbuild.3"
      before_compute = true
    }
    kube-proxy = {
      addon_version = "v1.37.0-eksbuild.49"
    }
    coredns = {
      addon_version = "v1.14.7-eksbuild.48"
    }
  }

  eks_managed_node_groups = {
    default = {
      ami_type        = "AL2023_ARM_64_STANDARD"
      instance_types  = [var.node_instance_type]
      min_size        = var.node_count
      max_size        = var.node_count
      desired_size    = var.node_count
      create_iam_role = false
      iam_role_arn    = local.bs.eks_node_role_arn
    }
  }

  access_entries = merge(
    {
      # You. Root for now (see BUILD-PLAN §5: does root work here?).
      admin = {
        principal_arn = "arn:aws:iam::${local.account_id}:root"
        policy_associations = {
          admin = {
            policy_arn   = "arn:aws:eks::aws:cluster-access-policy/AmazonEKSClusterAdminPolicy"
            access_scope = { type = "cluster" }
          }
        }
      }
      # This repo's CI: apply manages the cluster; plan reads it (including
      # secrets, which the Helm provider needs to read its releases).
      infra-apply = {
        principal_arn = local.bs.ci_apply_role_arns["infra"]
        policy_associations = {
          admin = {
            policy_arn   = "arn:aws:eks::aws:cluster-access-policy/AmazonEKSClusterAdminPolicy"
            access_scope = { type = "cluster" }
          }
        }
      }
      infra-plan = {
        principal_arn = local.bs.ci_plan_role_arns["infra"]
        policy_associations = {
          view = {
            policy_arn   = "arn:aws:eks::aws:cluster-access-policy/AmazonEKSAdminViewPolicy"
            access_scope = { type = "cluster" }
          }
        }
      }
    },
    # Other projects' CI: only the Kubernetes groups bound in rbac.tf.
    { for p in local.spokes : "${p}-apply" => {
      principal_arn     = local.bs.ci_apply_role_arns[p]
      kubernetes_groups = ["cert-${p}-apply"]
    } },
    { for p in local.spokes : "${p}-plan" => {
      principal_arn     = local.bs.ci_plan_role_arns[p]
      kubernetes_groups = ["cert-${p}-plan"]
    } },
  )
}
