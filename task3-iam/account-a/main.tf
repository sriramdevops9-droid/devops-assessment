locals {
  # Built from names, not resource references: roleC lives in Account B and
  # must be applied after this stack (its trust policy needs roleB to exist).
  role_c_arn = "arn:aws:iam::${var.account_b_id}:role/roleC"
}

# ---------------------------------------------------------------- group1
resource "aws_iam_group" "group1" {
  name = "group1"
}

resource "aws_iam_user" "engine" {
  name = "engine"
}

resource "aws_iam_user" "ci" {
  name = "ci"
}

resource "aws_iam_group_membership" "group1" {
  name  = "group1-members"
  group = aws_iam_group.group1.name
  users = [aws_iam_user.engine.name, aws_iam_user.ci.name]
}

# No aws_iam_user_login_profile for group1 members: no console password exists.
# This policy stops them from creating one for themselves.
data "aws_iam_policy_document" "group1_no_console" {
  statement {
    sid    = "DenyConsolePasswordManagement"
    effect = "Deny"
    actions = [
      "iam:CreateLoginProfile",
      "iam:UpdateLoginProfile",
      "iam:ChangePassword",
    ]
    resources = ["*"]
  }
}

resource "aws_iam_group_policy" "group1_no_console" {
  name   = "programmatic-only"
  group  = aws_iam_group.group1.name
  policy = data.aws_iam_policy_document.group1_no_console.json
}

# ---------------------------------------------------------------- group2
resource "aws_iam_group" "group2" {
  name = "group2"
}

resource "aws_iam_user" "group2" {
  for_each = toset(var.group2_users)
  name     = each.value
}

resource "aws_iam_user_login_profile" "group2" {
  for_each                = aws_iam_user.group2
  user                    = each.value.name
  password_reset_required = true
}

resource "aws_iam_group_membership" "group2" {
  name  = "group2-members"
  group = aws_iam_group.group2.name
  users = [for u in aws_iam_user.group2 : u.name]
}

data "aws_iam_policy_document" "group2" {
  statement {
    sid       = "ViewAccountInfo"
    actions   = ["iam:GetAccountPasswordPolicy", "iam:ListVirtualMFADevices"]
    resources = ["*"]
  }

  statement {
    sid = "ManageOwnPasswordAndAccessKeys"
    actions = [
      "iam:ChangePassword",
      "iam:GetUser",
      "iam:CreateAccessKey",
      "iam:DeleteAccessKey",
      "iam:ListAccessKeys",
      "iam:UpdateAccessKey",
      "iam:GetAccessKeyLastUsed",
    ]
    resources = ["arn:aws:iam::${var.account_a_id}:user/$${aws:username}"]
  }

  statement {
    sid = "ManageOwnMfa"
    actions = [
      "iam:CreateVirtualMFADevice",
      "iam:DeleteVirtualMFADevice",
      "iam:EnableMFADevice",
      "iam:DeactivateMFADevice",
      "iam:ResyncMFADevice",
      "iam:ListMFADevices",
    ]
    resources = [
      "arn:aws:iam::${var.account_a_id}:mfa/$${aws:username}",
      "arn:aws:iam::${var.account_a_id}:user/$${aws:username}",
    ]
  }

  statement {
    sid       = "AssumeRoleA"
    actions   = ["sts:AssumeRole"]
    resources = [aws_iam_role.role_a.arn]
  }
}

resource "aws_iam_group_policy" "group2" {
  name   = "self-service-and-assume-roleA"
  group  = aws_iam_group.group2.name
  policy = data.aws_iam_policy_document.group2.json
}

# ---------------------------------------------------------------- roleA
data "aws_iam_policy_document" "role_a_trust" {
  statement {
    actions = ["sts:AssumeRole"]

    principals {
      type        = "AWS"
      identifiers = [for u in aws_iam_user.group2 : u.arn]
    }

    condition {
      test     = "Bool"
      variable = "aws:MultiFactorAuthPresent"
      values   = ["true"]
    }
  }
}

resource "aws_iam_role" "role_a" {
  name               = "roleA"
  description        = "Admin on all services except IAM"
  assume_role_policy = data.aws_iam_policy_document.role_a_trust.json
}

resource "aws_iam_role_policy_attachment" "role_a_admin" {
  role       = aws_iam_role.role_a.name
  policy_arn = "arn:aws:iam::aws:policy/AdministratorAccess"
}

# An explicit Deny wins over the Allow in AdministratorAccess.
data "aws_iam_policy_document" "role_a_deny_iam" {
  statement {
    sid       = "DenyIam"
    effect    = "Deny"
    actions   = ["iam:*"]
    resources = ["*"]
  }
}

resource "aws_iam_role_policy" "role_a_deny_iam" {
  name   = "deny-iam"
  role   = aws_iam_role.role_a.id
  policy = data.aws_iam_policy_document.role_a_deny_iam.json
}

# ---------------------------------------------------------------- roleB
# Only `engine` may assume roleB; `ci` deliberately cannot reach Account B.
data "aws_iam_policy_document" "role_b_trust" {
  statement {
    actions = ["sts:AssumeRole"]

    principals {
      type        = "AWS"
      identifiers = [aws_iam_user.engine.arn]
    }
  }
}

resource "aws_iam_role" "role_b" {
  name               = "roleB"
  description        = "Can only assume roleC in Account B"
  assume_role_policy = data.aws_iam_policy_document.role_b_trust.json
}

data "aws_iam_policy_document" "role_b_assume_c" {
  statement {
    sid       = "AssumeRoleCInAccountB"
    actions   = ["sts:AssumeRole"]
    resources = [local.role_c_arn]
  }
}

resource "aws_iam_role_policy" "role_b_assume_c" {
  name   = "assume-roleC"
  role   = aws_iam_role.role_b.id
  policy = data.aws_iam_policy_document.role_b_assume_c.json
}

# engine needs permission on its own side to call sts:AssumeRole on roleB.
data "aws_iam_policy_document" "engine_assume_b" {
  statement {
    sid       = "AssumeRoleB"
    actions   = ["sts:AssumeRole"]
    resources = [aws_iam_role.role_b.arn]
  }
}

resource "aws_iam_user_policy" "engine_assume_b" {
  name   = "assume-roleB"
  user   = aws_iam_user.engine.name
  policy = data.aws_iam_policy_document.engine_assume_b.json
}
