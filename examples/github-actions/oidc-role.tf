# Two roles for GitHub Actions, assumed through OIDC so no AWS keys are stored
# in the repository:
#
#   plan   - read-only, for pull requests from this repository. Fork pull
#            requests receive no OIDC token, so they cannot assume it.
#   deploy - applies the stack and deploys the app, only from jobs that run in
#            the protected GitHub environment (production by default).

locals {
  oidc_url = "token.actions.githubusercontent.com"
  provider_arn = var.create_oidc_provider ? aws_iam_openid_connect_provider.github[0].arn : (
    "arn:aws:iam::${data.aws_caller_identity.current.account_id}:oidc-provider/${local.oidc_url}"
  )
  state_object = "arn:aws:s3:::${var.tf_state_bucket}/${var.tf_state_key}"
}

data "aws_caller_identity" "current" {}

resource "aws_iam_openid_connect_provider" "github" {
  count = var.create_oidc_provider ? 1 : 0

  url            = "https://${local.oidc_url}"
  client_id_list = ["sts.amazonaws.com"]
}

data "aws_iam_policy_document" "trust_plan" {
  statement {
    actions = ["sts:AssumeRoleWithWebIdentity"]

    principals {
      type        = "Federated"
      identifiers = [local.provider_arn]
    }

    condition {
      test     = "StringEquals"
      variable = "${local.oidc_url}:aud"
      values   = ["sts.amazonaws.com"]
    }

    condition {
      test     = "StringEquals"
      variable = "${local.oidc_url}:sub"
      values   = ["repo:${var.github_repository}:pull_request"]
    }
  }
}

data "aws_iam_policy_document" "trust_deploy" {
  statement {
    actions = ["sts:AssumeRoleWithWebIdentity"]

    principals {
      type        = "Federated"
      identifiers = [local.provider_arn]
    }

    condition {
      test     = "StringEquals"
      variable = "${local.oidc_url}:aud"
      values   = ["sts.amazonaws.com"]
    }

    condition {
      test     = "StringEquals"
      variable = "${local.oidc_url}:sub"
      values   = ["repo:${var.github_repository}:environment:${var.deploy_environment}"]
    }
  }
}

resource "aws_iam_role" "plan" {
  name                 = "${var.name}-github-plan-${var.environment}"
  assume_role_policy   = data.aws_iam_policy_document.trust_plan.json
  max_session_duration = 3600

  # A new name would replace the role and change AWS_PLAN_ROLE_ARN. Existing
  # roles keep the name they were created with.
  lifecycle {
    ignore_changes = [name]
  }
}

resource "aws_iam_role_policy_attachment" "plan_read_only" {
  role       = aws_iam_role.plan.name
  policy_arn = "arn:aws:iam::aws:policy/ReadOnlyAccess"
}

# plan reads the state and takes the S3 lock, which writes and deletes a
# .tflock object next to it.
data "aws_iam_policy_document" "state" {
  statement {
    sid       = "ListStateBucket"
    actions   = ["s3:ListBucket"]
    resources = ["arn:aws:s3:::${var.tf_state_bucket}"]
  }

  statement {
    sid       = "ReadState"
    actions   = ["s3:GetObject"]
    resources = [local.state_object]
  }

  statement {
    sid       = "Lock"
    actions   = ["s3:GetObject", "s3:PutObject", "s3:DeleteObject"]
    resources = ["${local.state_object}.tflock"]
  }
}

resource "aws_iam_role_policy" "plan_state" {
  name   = "terraform-state"
  role   = aws_iam_role.plan.id
  policy = data.aws_iam_policy_document.state.json
}

resource "aws_iam_role" "deploy" {
  name                 = "${var.name}-github-deploy-${var.environment}"
  assume_role_policy   = data.aws_iam_policy_document.trust_deploy.json
  max_session_duration = 3600

  # A new name would replace the role and change AWS_DEPLOY_ROLE_ARN. Existing
  # roles keep the name they were created with.
  lifecycle {
    ignore_changes = [name]
  }
}

resource "aws_iam_role_policy_attachment" "deploy_infra" {
  #checkov:skip=CKV_AWS_274:Applying the stack creates IAM roles, VPCs and RDS; the trust limits the role to the protected environment and infra_policy_arns lets users narrow it
  for_each = toset(var.infra_policy_arns)

  role       = aws_iam_role.deploy.name
  policy_arn = each.value
}

# The app deploy's own permissions, kept apart from infra_policy_arns so that
# narrowing the infra policy never breaks image and frontend deploys.
locals {
  account_id = data.aws_caller_identity.current.account_id
  arn_prefix = "arn:aws:%s:${var.region}:${data.aws_caller_identity.current.account_id}"
}

data "aws_iam_policy_document" "app_deploy" {
  statement {
    sid       = "EcrLogin"
    actions   = ["ecr:GetAuthorizationToken"]
    resources = ["*"]
  }

  statement {
    sid = "EcrPush"
    actions = [
      "ecr:BatchCheckLayerAvailability",
      "ecr:CompleteLayerUpload",
      "ecr:InitiateLayerUpload",
      "ecr:PutImage",
      "ecr:UploadLayerPart",
      "ecr:BatchGetImage",
    ]
    resources = ["${format(local.arn_prefix, "ecr")}:repository/${var.name}-${var.environment}"]
  }

  # Describe and Register take no resource-level permissions.
  statement {
    sid       = "TaskDefinitions"
    actions   = ["ecs:DescribeTaskDefinition", "ecs:RegisterTaskDefinition"]
    resources = ["*"]
  }

  statement {
    sid     = "UpdateService"
    actions = ["ecs:UpdateService", "ecs:DescribeServices"]
    resources = [
      "${format(local.arn_prefix, "ecs")}:service/${var.name}-cluster-${var.environment}/${var.name}-service-${var.environment}",
    ]
  }

  statement {
    sid     = "PassTaskRoles"
    actions = ["iam:PassRole"]
    # A stack created with 2.0.0 or earlier keeps its role names without the
    # environment. Drop "-${var.environment}" from both lines for it.
    resources = [
      "arn:aws:iam::${local.account_id}:role/${var.name}-ecsTaskExecutionRole-${var.environment}",
      "arn:aws:iam::${local.account_id}:role/${var.name}-ecsTaskRole-${var.environment}",
    ]

    condition {
      test     = "StringEquals"
      variable = "iam:PassedToService"
      values   = ["ecs-tasks.amazonaws.com"]
    }
  }

  statement {
    sid       = "ListFrontendBucket"
    actions   = ["s3:ListBucket"]
    resources = ["arn:aws:s3:::${var.frontend_bucket}"]
  }

  statement {
    sid       = "SyncFrontend"
    actions   = ["s3:GetObject", "s3:PutObject", "s3:DeleteObject"]
    resources = ["arn:aws:s3:::${var.frontend_bucket}/*"]
  }

  statement {
    sid       = "InvalidateCache"
    actions   = ["cloudfront:CreateInvalidation", "cloudfront:GetInvalidation"]
    resources = ["arn:aws:cloudfront::${local.account_id}:distribution/${var.cloudfront_distribution_id}"]
  }
}

resource "aws_iam_role_policy" "deploy_app" {
  name   = "app-deploy"
  role   = aws_iam_role.deploy.id
  policy = data.aws_iam_policy_document.app_deploy.json
}

resource "aws_iam_role_policy" "deploy_state" {
  name   = "terraform-state"
  role   = aws_iam_role.deploy.id
  policy = data.aws_iam_policy_document.state_write.json
}

data "aws_iam_policy_document" "state_write" {
  source_policy_documents = [data.aws_iam_policy_document.state.json]

  statement {
    sid       = "WriteState"
    actions   = ["s3:PutObject"]
    resources = [local.state_object]
  }
}
