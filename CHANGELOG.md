# Changelog

All notable changes to this template are listed here. The format follows
[Keep a Changelog](https://keepachangelog.com/en/1.1.0/), and versions follow
[Semantic Versioning](https://semver.org/).


## [Unreleased]

### Fixed

- `examples/github-actions`: include `environment` in the `plan` and `deploy`
  IAM role names (`<name>-github-plan-<environment>`,
  `<name>-github-deploy-<environment>`) and document an environment-scoped
  state key so multiple environments of one stack can share an AWS account
  without role-name collisions (#57).
  **Existing roles:** both resources set `lifecycle { ignore_changes = [name] }`,
  so a plan on roles that already exist replaces nothing and keeps
  `AWS_PLAN_ROLE_ARN` and `AWS_DEPLOY_ROLE_ARN` unchanged.

## [2.0.1] - 2027-01-02

### Fixed

- Two environments of one stack can share an AWS account, and two stacks with
  the same environment can share a region (#26). The names of the two task
  roles and of the secrets policy now include `environment`, and the name of
  the RDS subnet group includes `name`.
  **Existing stacks:** these four resources keep their names, so nothing is
  replaced. Only the `Name` tag of the subnet group changes. If you copied
  `examples/github-actions` and take its new version, keep the old role names
  in the `PassTaskRoles` statement of `oidc-role.tf`.

### Deprecated

- The container environment variable `AWS_CLOUD_WATCH_STREAM` and the
  `WriteOwnLogs` statement of the task role will be removed in 3.0.0 (#28).
  The variable has always held the value of `app_bucket`, not a log stream.
  Both still work in this version. Logs written to stdout and stderr still
  reach CloudWatch after the removal, because the `awslogs` driver uses the
  execution role. An application that calls the CloudWatch Logs API itself
  will need its own permission.

## [2.0.0] - 2027-01-01

The `v1.0.0` tag holds the 2021 template, so this is the first tag that
includes the changes listed under 1.0.0 as well. Read "Upgrading to 2.0.0" in
the README before you upgrade an existing stack.

### Breaking

- Outputs `executionRoleArn`, `taskRoleArn` and
  `cloudfront_s3-admin-front_domain` are removed. Use `execution_role_arn`,
  `task_role_arn` and `cloudfront_domain_name`.
- The default MySQL version is 8.4. A stack created on 8.0 must set
  `engine_version = "8.0"` on the `rds` module call (details under "Changed").
- `terraform plan` rejects inputs that used to fail later: a subnet count that
  does not match the availability zones, a secret ARN without its suffix, and
  a `name` that RDS would refuse (details under "Fixed").

### Added

- `examples/github-actions`: OIDC roles, a plan/apply workflow and an app
  deploy workflow (ECR and ECS for the API, S3 and CloudFront for the
  frontend), with a setup guide.
- Outputs for deploy tooling: `ecs_service_name`, `task_definition_family`,
  `container_name`, `frontend_bucket_name` and `cloudfront_distribution_id`.
- Generate the Inputs and Outputs tables in the README with terraform-docs, and check in CI that they stay up to date.
- `ci-ok` CI job that passes only when every other job succeeds, so the branch
  ruleset requires one check name that doesn't change when the Terraform
  version in the matrix is bumped.
- CloudFront response headers policy
  ([#9](https://github.com/fabriciolelis/terraform-ecs-rds-template/issues/9); CKV2_AWS_32).
  **Existing stacks:** browsers will require HTTPS for the frontend domain and
  all its subdomains for a year after a visit, so check that every subdomain
  supports HTTPS before upgrading. Other sites, and your own pages, can no
  longer show the frontend in an iframe.
- `container_insights` input to enable ECS Container Insights, off by default
  because it adds CloudWatch cost (#12). The cluster now always sets
  `containerInsights` instead of inheriting the account default.
  **Existing stacks:** if Container Insights is on by default in your account,
  set `container_insights = true` before upgrading, or the plan turns it off.
- Add native Terraform regression tests for subnet count validation against availability zones using a mocked AWS provider.
- CI runs `terraform test` on both Terraform versions in the matrix.

### Changed

- The README architecture diagram is now a light and dark SVG generated from
  `docs/architecture.json`. It adds the browser and the SPA fallback function,
  and shows image pulls, logs and secret reads going through the NAT gateways.
- New stacks run MySQL 8.4 instead of 8.0. RDS standard support for 8.0 ended
  on 31 July 2026, so 8.0 is billed under RDS Extended Support (#25). The
  8.4 parameter group sets `character_set_server` and `character_set_client`
  to `utf8mb4`. **Existing stacks:** set `engine_version = "8.0"` on the `rds`
  module call before upgrading, or the plan attempts a major version upgrade
  that RDS refuses. See "Upgrading to 2.0.0" in the README.
- ALB health check thresholds and interval use numbers instead of strings
  (#34). Health check behavior remains unchanged.

### Fixed

- API errors reach the browser with the application's own status and body.
  CloudFront used to answer every `403` and `404`, the API's included, with
  `index.html` and a `200` (#21). A CloudFront Function now serves the app
  shell only for paths without a dot. Two visible changes: a missing static
  file returns the bucket's `403` instead of the shell, and a client-side
  route that contains a dot (such as `/users/jane.doe`) is no longer served
  the shell.
- `engine_version = "8.4"` works: the parameter group family follows the
  engine version instead of being fixed to `mysql8.0` (#25). Unsupported
  values fail at plan time.
- A stack `name` with a hyphen no longer produces an invalid MySQL database
  name: the hyphens are dropped, so `my-app` gets `myappdb` (#23). A name
  without hyphens keeps its database name, so existing instances are not
  replaced. A `name` that RDS would refuse (uppercase, underscores, or not
  starting with a letter) now fails at plan time instead of late in the
  first apply.
- `terraform plan` now fails when the number of `private_subnets` or
  `public_subnets` does not match the number of `availability_zones`
  (#33).
- `terraform plan` now fails when an ARN in `secrets_arn` lacks the six random
  characters Secrets Manager adds to the end (#22). IAM never matched such an
  ARN, so the task stopped with `AccessDeniedException`. The defaults and
  `terraform.tfvars.example` now show full ARNs. ARNs that end in an IAM
  wildcard, such as `demo-app-??????`, are still accepted.

## [1.0.0] - 2026-12-18

First versioned release. Changes are listed against the unversioned 2021
template. The `v1.0.0` tag points at that 2021 template, not at these changes;
the first tag that includes them is `v2.0.0`.


### Breaking

- Certificate inputs renamed: `tsl_certificate_arn` is now
  `alb_certificate_arn`, and `tsl_certificatecloudfront` is now
  `cloudfront_certificate_arn`. Update any `-var` flags, `.tfvars` files and
  pipeline variables.
- Every root input now has a type. `container_port`, `container_cpu`,
  `container_memory` and `service_desired_count` are numbers, so values passed
  with `-var` are converted instead of being sent to ECS as strings.

### Added

- `single_nat_gateway` input: run one shared NAT gateway instead of one per
  AZ. Defaults to `false`, which keeps the current layout.
- `log_retention_days` input for the ECS log group, 90 days by default.
  Existing log groups that kept logs forever start expiring old events.
- ECR scan on push.
- The ALB drops requests with invalid HTTP header fields.
- Descriptions on every security group rule.
- Outputs `execution_role_arn`, `task_role_arn`, `cloudfront_domain_name` and
  `database_secret_arn`.
- `terraform.tfvars.example`.
- TFLint and Checkov jobs in CI, with each skipped Checkov check documented
  in `.checkov.yaml`.
- Apache-2.0 license, contributing guide and issue templates.

### Changed

- Module calls renamed: `mySQL-rds` is now `rds`, and `s3-admin-front` is now
  `frontend`. `moved` blocks carry existing state across, so the rename
  replaces nothing.
- Each module declares its own Terraform and provider version constraints.

### Deprecated

- Outputs `executionRoleArn`, `taskRoleArn` and
  `cloudfront_s3-admin-front_domain`. They still work and will be removed in
  the next major release.

[Unreleased]: https://github.com/fabriciolelis/terraform-ecs-rds-template/compare/v2.0.1...HEAD
[2.0.1]: https://github.com/fabriciolelis/terraform-ecs-rds-template/compare/v2.0.0...v2.0.1
[2.0.0]: https://github.com/fabriciolelis/terraform-ecs-rds-template/compare/v1.0.0...v2.0.0
[1.0.0]: https://github.com/fabriciolelis/terraform-ecs-rds-template/releases/tag/v1.0.0
