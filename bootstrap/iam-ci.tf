# GitHub Actions → AWS through OIDC. No long-lived keys anywhere.
# Each repo gets two roles:
#   cert-<p>-ci-plan   assumed only by pull_request runs of that repo (fork PRs get no OIDC token)
#   cert-<p>-ci-apply  assumed only by jobs in that repo's "production" environment (master only, you approve)
resource "aws_iam_openid_connect_provider" "github" {
  url            = "https://token.actions.githubusercontent.com"
  client_id_list = ["sts.amazonaws.com"]
}

data "aws_iam_policy_document" "ci_trust" {
  for_each = {
    for pair in setproduct(tolist(local.projects), ["plan", "apply"]) :
    "${pair[0]}-${pair[1]}" => {
      repo = local.repos[pair[0]]
      sub  = pair[1] == "plan" ? "pull_request" : "environment:production"
    }
  }

  statement {
    actions = ["sts:AssumeRoleWithWebIdentity"]
    principals {
      type        = "Federated"
      identifiers = [aws_iam_openid_connect_provider.github.arn]
    }
    condition {
      test     = "StringEquals"
      variable = "token.actions.githubusercontent.com:aud"
      values   = ["sts.amazonaws.com"]
    }
    condition {
      test     = "StringEquals"
      variable = "token.actions.githubusercontent.com:sub"
      values   = ["repo:${local.github_owner}/${each.value.repo}:${each.value.sub}"]
    }
  }
}

# Guardrails for every CI role: CI never reads secrets and never touches
# backup or recording data, whatever its other permissions say.
data "aws_iam_policy_document" "ci_guardrails" {
  statement {
    sid       = "NoSecretValues"
    effect    = "Deny"
    actions   = ["secretsmanager:GetSecretValue", "secretsmanager:BatchGetSecretValue"]
    resources = ["*"]
  }
  statement {
    sid     = "NoDataObjects"
    effect  = "Deny"
    actions = ["s3:GetObject*", "s3:PutObject*", "s3:DeleteObject*"]
    resources = [
      "arn:aws:s3:::${local.cnpg_backups_bucket}/*",
      "arn:aws:s3:::${local.teleport_records_bucket}/*",
    ]
  }
}

# ---- plan: read-only, plus its own state lockfiles ----

resource "aws_iam_role" "ci_plan" {
  for_each           = local.repos
  name               = "${each.value}-ci-plan"
  assume_role_policy = data.aws_iam_policy_document.ci_trust["${each.key}-plan"].json
}

resource "aws_iam_role_policy_attachment" "ci_plan_readonly" {
  for_each   = local.repos
  role       = aws_iam_role.ci_plan[each.key].name
  policy_arn = "arn:aws:iam::aws:policy/ReadOnlyAccess"
}

data "aws_iam_policy_document" "ci_plan" {
  for_each                = local.repos
  source_policy_documents = [data.aws_iam_policy_document.ci_guardrails.json]

  statement {
    sid       = "StateLock"
    actions   = ["s3:PutObject", "s3:DeleteObject"]
    resources = ["arn:aws:s3:::${local.tfstate_bucket}/${each.value}/*.tflock"]
  }
}

resource "aws_iam_role_policy" "ci_plan" {
  for_each = local.repos
  name     = "ci-plan"
  role     = aws_iam_role.ci_plan[each.key].id
  policy   = data.aws_iam_policy_document.ci_plan[each.key].json
}

# ---- apply: PowerUser (everything but IAM), plus its own workload roles ----
# A repo's stack may create roles only at /workload/cert-<p>-*, and only with
# the cert-workload-boundary attached. CI roles live at / and are out of reach.

resource "aws_iam_role" "ci_apply" {
  for_each           = local.repos
  name               = "${each.value}-ci-apply"
  assume_role_policy = data.aws_iam_policy_document.ci_trust["${each.key}-apply"].json
}

resource "aws_iam_role_policy_attachment" "ci_apply_poweruser" {
  for_each   = local.repos
  role       = aws_iam_role.ci_apply[each.key].name
  policy_arn = "arn:aws:iam::aws:policy/PowerUserAccess"
}

data "aws_iam_policy_document" "ci_apply" {
  for_each                = local.repos
  source_policy_documents = [data.aws_iam_policy_document.ci_guardrails.json]

  statement {
    sid       = "IamRead"
    actions   = ["iam:Get*", "iam:List*"]
    resources = ["*"]
  }
  statement {
    sid     = "PassCertRoles"
    actions = ["iam:PassRole"]
    resources = [
      "arn:aws:iam::${local.account_id}:role/cert-*",
      "arn:aws:iam::${local.account_id}:role${local.workload_role_path}${each.value}-*",
    ]
  }
  # Create and change own workload roles, only with the boundary attached.
  statement {
    sid = "WorkloadRolesWithBoundary"
    actions = [
      "iam:CreateRole",
      "iam:PutRolePermissionsBoundary",
      "iam:PutRolePolicy",
      "iam:DeleteRolePolicy",
      "iam:AttachRolePolicy",
      "iam:DetachRolePolicy",
    ]
    resources = ["arn:aws:iam::${local.account_id}:role${local.workload_role_path}${each.value}-*"]
    condition {
      test     = "StringEquals"
      variable = "iam:PermissionsBoundary"
      values   = [aws_iam_policy.workload_boundary.arn]
    }
  }
  statement {
    sid = "WorkloadRolesManage"
    actions = [
      "iam:DeleteRole",
      "iam:UpdateRole",
      "iam:UpdateRoleDescription",
      "iam:UpdateAssumeRolePolicy",
      "iam:TagRole",
      "iam:UntagRole",
    ]
    resources = ["arn:aws:iam::${local.account_id}:role${local.workload_role_path}${each.value}-*"]
  }
  # A repo writes only its own state keys; nobody in CI writes bootstrap state.
  statement {
    sid     = "OnlyOwnState"
    effect  = "Deny"
    actions = ["s3:PutObject", "s3:DeleteObject"]
    resources = concat(
      [for p, r in local.repos : "arn:aws:s3:::${local.tfstate_bucket}/${r}/*" if p != each.key],
      ["arn:aws:s3:::${local.tfstate_bucket}/cert-infra/bootstrap.tfstate*"],
    )
  }
}

resource "aws_iam_role_policy" "ci_apply" {
  for_each = local.repos
  name     = "ci-apply"
  role     = aws_iam_role.ci_apply[each.key].id
  policy   = data.aws_iam_policy_document.ci_apply[each.key].json
}
