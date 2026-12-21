# Permissions boundary for every role a cluster stack creates. CI may create
# roles only under /workload/, only named for its own project, and only with
# this boundary attached (see iam-ci.tf). The boundary caps those roles at
# "anything but IAM", which is no more than the apply role itself can do,
# so creating a role never gains CI anything.
data "aws_iam_policy_document" "workload_boundary" {
  statement {
    sid         = "NoIam"
    not_actions = ["iam:*", "organizations:*", "account:*"]
    resources   = ["*"]
  }
}

resource "aws_iam_policy" "workload_boundary" {
  name   = "cert-workload-boundary"
  policy = data.aws_iam_policy_document.workload_boundary.json
}
