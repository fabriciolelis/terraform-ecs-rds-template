# Terraform ECS RDS template

[![CI](https://github.com/fabriciolelis/terraform-ecs-rds-template/actions/workflows/ci.yml/badge.svg)](https://github.com/fabriciolelis/terraform-ecs-rds-template/actions/workflows/ci.yml)
[![License](https://img.shields.io/badge/license-Apache--2.0-blue.svg)](LICENSE)
![Terraform](https://img.shields.io/badge/terraform-%3E%3D1.10-7B42BC?logo=terraform)
![AWS provider](https://img.shields.io/badge/aws%20provider-~%3E6.0-FF9900?logo=amazonwebservices)

AWS infrastructure for a containerised application: a private S3 frontend and
a Fargate API behind one CloudFront distribution, with a MySQL RDS instance in
private subnets.

One distribution serves both halves of the application. Static files come from
S3; anything under `/api*` is proxied to an Application Load Balancer in front
of the ECS service. The browser sees a single origin, so there is no CORS
configuration and no second certificate on the API path.

To start a new stack, click **Use this template** at the top of this page,
then follow [Usage](#usage).

## Why this template

You could assemble the same stack from community modules, but the parts that
take longest to get right are wired together here already:

- **One origin for the SPA and the API.** CloudFront routes `/api*` to the
  ALB and everything else to S3, with the SPA fallback for client-side routes.
- **The ALB cannot be reached around CloudFront.** It accepts 443 only from
  the CloudFront origin-facing prefix list and forwards only requests that
  carry a secret origin header.
- **Security response headers.** CloudFront enforces HSTS with
  `include_subdomains = true` (preload is disabled), X-Content-Type-Options,
  X-Frame-Options: DENY and Referrer-Policy on SPA and static-file responses.
  A Content-Security-Policy is intentionally excluded as it is
  application-specific and must be managed by the application itself.
- **No database password in Terraform state.** RDS generates and rotates the
  master password in Secrets Manager; the task receives only the secret ARN.
- **Checked on every pull request.** CI runs `terraform fmt`, `validate`
  against the lowest and the current supported Terraform, TFLint and Checkov,
  and every skipped Checkov check is documented with its reason.
- **Upgrades without surprises.** Renames ship with `moved` blocks, and the
  README covers migrating a stack from the 2021 version.

## Architecture

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/architecture-dark.svg">
  <img src="docs/architecture-light.svg" alt="Architecture diagram. The browser resolves the domain through a Route 53 alias record and calls CloudFront over HTTPS. CloudFront, with an SPA fallback function, reads static files from a private S3 bucket using SigV4, and forwards /api* with a shared secret header to an Application Load Balancer that accepts 443 from CloudFront only. The load balancer sits in the public subnets and sends requests to ECS Fargate tasks in the private subnets, which connect to an encrypted RDS MySQL 8.4 database on port 3306. The tasks reach ECR, CloudWatch Logs and Secrets Manager through the NAT gateways. RDS creates and rotates the database secret in Secrets Manager.">
</picture>

### Request path

A viewer resolves the domain to the distribution. Static paths are signed with
SigV4 and fetched from a bucket that allows no public access at all. `/api*`
is forwarded to the load balancer with a shared secret header; the listener
answers `403` to anything arriving without it, so the ALB cannot be used as a
way around CloudFront.

The frontend is a single-page app, so a path without a dot, such as
`/settings`, is a client-side route: a CloudFront Function on the default
behaviour serves `/index.html` for it, and the router resolves it in the
browser. A path with a dot is treated as a file and fetched from the bucket as
is; a missing file returns the bucket's `403`, not the shell. Client-side
routes therefore must not contain a dot. The shell is never cached at the
edge, so a deploy takes effect on the next request.

API responses reach the browser unchanged, errors included: a `404` or `403`
from the application keeps its status and body. The SPA fallback is scoped to
the S3 behaviours rather than done with distribution-wide custom error
responses, which would rewrite the API's errors too.

Tasks run in private subnets with no public IP. They reach ECR, Secrets
Manager and CloudWatch outbound through the NAT gateways, and reach MySQL
through a security group that accepts traffic only from the tasks.

## What it creates

| Module | Resources |
| --- | --- |
| `vpc` | VPC, one public and one private subnet per AZ, route tables, internet gateway, one NAT gateway and EIP per private subnet |
| `security-groups` | ALB group (443 from the CloudFront managed prefix list), task group (container port from the ALB group), RDS group (3306 from a rule-less marker group attached to the tasks) |
| `alb` | Application Load Balancer, target group with health check, HTTP redirect listener, HTTPS listener defaulting to `403`, and a listener rule matching the origin header |
| `ecr` | Repository with a lifecycle policy keeping the last 10 images |
| `ecs` | Cluster, Fargate task definition and service, CloudWatch log group, separate execution and task roles |
| `rds` | MySQL instance with encrypted gp3 storage, subnet group, parameter group, optional enhanced-monitoring role |
| `s3` | Private bucket, public access block, ownership controls, encryption, Origin Access Control, CloudFront distribution, Route 53 alias record |

## Requirements

- Terraform >= 1.10
- AWS provider ~> 6.0, random ~> 3.6

These must exist before the first apply:

- A Route 53 public hosted zone for the frontend domain (`zone_id`)
- An ACM certificate in the stack's region for the ALB (`alb_certificate_arn`)
  that covers `admin_front_domain`. CloudFront forwards the viewer's `Host`
  header to the ALB and validates the origin certificate against it, not
  against the ALB's own DNS name
- An ACM certificate **in `us-east-1`** for CloudFront
  (`cloudfront_certificate_arn`) — CloudFront accepts certificates from no
  other region
- Any application secrets in Secrets Manager (`secrets_arn`, `secrets_values`)
- An S3 bucket for Terraform state

The database credentials are **not** a prerequisite. RDS generates and rotates
the master password into a secret it owns, and the ARN is published as an
output and injected into the container as `DATABASE_SECRET_ARN`.

## Usage

Copy the example variables and fill in your own values:

```bash
cp terraform.tfvars.example terraform.tfvars
```

The backend is a partial configuration, so state settings are supplied at init:

```bash
terraform init \
  -backend-config="bucket=your-terraform-state" \
  -backend-config="key=ecs-rds/prod.tfstate" \
  -backend-config="region=us-west-2"
```

```bash
terraform plan -out=tfplan
terraform apply tfplan
```

To validate without touching the backend:

```bash
terraform init -backend=false && terraform validate
```

## Deploying

[`examples/github-actions`](examples/github-actions) has two workflows to copy
into your repository and the IAM roles they assume through OIDC, with no AWS
keys stored in GitHub: one plans on pull requests and applies on `main`, the
other builds the API image, rolls it out to ECS and uploads the frontend.

<!-- BEGIN_TF_DOCS -->
## Inputs

| Name | Description | Type | Default | Required |
|------|-------------|------|---------|:--------:|
| <a name="input_admin_front_bucket"></a> [admin\_front\_bucket](#input\_admin\_front\_bucket) | Bucket name that stores the admin frontend | `string` | `"bucket-name.com"` | no |
| <a name="input_admin_front_domain"></a> [admin\_front\_domain](#input\_admin\_front\_domain) | Domain name that serves the admin frontend | `string` | `"bucket-name.com"` | no |
| <a name="input_alb_certificate_arn"></a> [alb\_certificate\_arn](#input\_alb\_certificate\_arn) | ARN of the ACM certificate the ALB serves, in the stack's region. It must cover admin\_front\_domain, because CloudFront forwards the viewer's Host header and validates the origin certificate against it | `string` | `"arn:aws:acm:region:account:certificate/certificate_ID"` | no |
| <a name="input_app_bucket"></a> [app\_bucket](#input\_app\_bucket) | Bucket used by the application, created outside this stack. Empty grants the task no bucket access | `string` | `""` | no |
| <a name="input_availability_zones"></a> [availability\_zones](#input\_availability\_zones) | List of availability zones, defaults to us-west-2a, us-west-2b and us-west-2c. If set to something other than the defaults, both private\_subnets and public\_subnets have to be defined as well | `list(string)` | <pre>[<br/>  "us-west-2a",<br/>  "us-west-2b",<br/>  "us-west-2c"<br/>]</pre> | no |
| <a name="input_cidr"></a> [cidr](#input\_cidr) | The CIDR block for the VPC. | `string` | `"10.0.0.0/16"` | no |
| <a name="input_cloudfront_certificate_arn"></a> [cloudfront\_certificate\_arn](#input\_cloudfront\_certificate\_arn) | ARN of the ACM certificate CloudFront serves. It must live in us-east-1 | `string` | `"arn:aws:acm:region:account:certificate/certificate_ID"` | no |
| <a name="input_container_cpu"></a> [container\_cpu](#input\_container\_cpu) | The number of cpu units used by the task | `number` | `512` | no |
| <a name="input_container_insights"></a> [container\_insights](#input\_container\_insights) | Enable ECS Container Insights. Off by default because it adds CloudWatch cost | `bool` | `false` | no |
| <a name="input_container_memory"></a> [container\_memory](#input\_container\_memory) | The amount (in MiB) of memory used by the task | `number` | `2048` | no |
| <a name="input_container_port"></a> [container\_port](#input\_container\_port) | Port the container listens on | `number` | `8080` | no |
| <a name="input_environment"></a> [environment](#input\_environment) | the name of your environment, e.g. "prod" | `string` | `"prod"` | no |
| <a name="input_health_check_path"></a> [health\_check\_path](#input\_health\_check\_path) | Http path for task health check | `string` | `"/"` | no |
| <a name="input_log_retention_days"></a> [log\_retention\_days](#input\_log\_retention\_days) | Days to keep the ECS task logs in CloudWatch. 0 keeps them forever | `number` | `90` | no |
| <a name="input_name"></a> [name](#input\_name) | the name of your stack, e.g. "demo" | `string` | n/a | yes |
| <a name="input_private_subnets"></a> [private\_subnets](#input\_private\_subnets) | a list of CIDRs for private subnets in your VPC, must be set if the cidr variable is defined, needs to have as many elements as there are availability zones | `list(string)` | <pre>[<br/>  "10.0.0.0/20",<br/>  "10.0.32.0/20",<br/>  "10.0.64.0/20"<br/>]</pre> | no |
| <a name="input_public_subnets"></a> [public\_subnets](#input\_public\_subnets) | a list of CIDRs for public subnets in your VPC, must be set if the cidr variable is defined, needs to have as many elements as there are availability zones | `list(string)` | <pre>[<br/>  "10.0.16.0/20",<br/>  "10.0.48.0/20",<br/>  "10.0.80.0/20"<br/>]</pre> | no |
| <a name="input_region"></a> [region](#input\_region) | AWS region | `string` | `"us-west-2"` | no |
| <a name="input_secrets_arn"></a> [secrets\_arn](#input\_secrets\_arn) | Full ARNs of existing Secrets Manager secrets the task is allowed to read, including the six random characters AWS adds to the end | `list(string)` | <pre>[<br/>  "arn:aws:secretsmanager:us-east-2:111122223333:secret:SecretName-AbCdEf"<br/>]</pre> | no |
| <a name="input_secrets_values"></a> [secrets\_values](#input\_secrets\_values) | Secrets injected into the container as environment variables, as {name, valueFrom} pairs. valueFrom starts with the full secret ARN, as in secrets\_arn | <pre>list(object({<br/>    name      = string<br/>    valueFrom = string<br/>  }))</pre> | <pre>[<br/>  {<br/>    "name": "VARIABLE_NAME",<br/>    "valueFrom": "arn:aws:secretsmanager:us-east-2:111122223333:secret:SecretName-AbCdEf:VARIABLE_NAME::"<br/>  }<br/>]</pre> | no |
| <a name="input_service_desired_count"></a> [service\_desired\_count](#input\_service\_desired\_count) | Number of tasks running in parallel | `number` | `1` | no |
| <a name="input_single_nat_gateway"></a> [single\_nat\_gateway](#input\_single\_nat\_gateway) | Run one shared NAT gateway instead of one per AZ. Cheaper, but private subnets lose egress if that AZ fails | `bool` | `false` | no |
| <a name="input_zone_id"></a> [zone\_id](#input\_zone\_id) | ID from hosted zone | `string` | `"Z011112222333D0ZJTJ"` | no |

## Outputs

| Name | Description |
|------|-------------|
| <a name="output_aws_alb_target_group_arn"></a> [aws\_alb\_target\_group\_arn](#output\_aws\_alb\_target\_group\_arn) | Target group the service registers into |
| <a name="output_aws_ecr_repository_url"></a> [aws\_ecr\_repository\_url](#output\_aws\_ecr\_repository\_url) | Repository to push images to |
| <a name="output_cloudfront_distribution_id"></a> [cloudfront\_distribution\_id](#output\_cloudfront\_distribution\_id) | Distribution the frontend deploy invalidates |
| <a name="output_cloudfront_domain_name"></a> [cloudfront\_domain\_name](#output\_cloudfront\_domain\_name) | Distribution domain name |
| <a name="output_container_name"></a> [container\_name](#output\_container\_name) | Container whose image the app deploy replaces |
| <a name="output_database_secret_arn"></a> [database\_secret\_arn](#output\_database\_secret\_arn) | Secret holding the RDS master credentials, created and rotated by RDS |
| <a name="output_ecs_cluster_name"></a> [ecs\_cluster\_name](#output\_ecs\_cluster\_name) | Cluster name, for deploy tooling |
| <a name="output_ecs_service_name"></a> [ecs\_service\_name](#output\_ecs\_service\_name) | Service the app deploy updates |
| <a name="output_execution_role_arn"></a> [execution\_role\_arn](#output\_execution\_role\_arn) | Role ECS uses to pull images and inject secrets |
| <a name="output_frontend_bucket_name"></a> [frontend\_bucket\_name](#output\_frontend\_bucket\_name) | Bucket the frontend deploy syncs the built site into |
| <a name="output_task_definition_family"></a> [task\_definition\_family](#output\_task\_definition\_family) | Task definition family the app deploy registers new revisions into |
| <a name="output_task_role_arn"></a> [task\_role\_arn](#output\_task\_role\_arn) | Role the application itself runs as |
<!-- END_TF_DOCS -->

The `rds` module exposes further variables with safe defaults —
`instance_class`, `backup_retention_period`, `multi_az`, `deletion_protection`,
`storage_encrypted`, `monitoring_interval` and others. Set them on the `rds`
module call to override.

## Cost

The largest fixed costs are the NAT gateways (billed per hour, plus data
processed), the ALB and the RDS instance. By default the VPC runs one NAT
gateway per AZ, three in total. For development and staging, set
`single_nat_gateway = true` to run one; private subnets then lose egress if
that AZ fails. Check current prices on the
[AWS pricing pages](https://aws.amazon.com/pricing/) for your region.

## Upgrading to 2.0.0

The `v1.0.0` tag holds the 2021 template. If your stack comes from that tag,
follow [Upgrading from the 2021 template](#upgrading-from-the-2021-template)
as well as this section.

Before the first apply:

1. Pin MySQL 8.0 if the database was created on it (see below).
2. Replace the removed outputs wherever your pipelines read them:

   | Removed | Use |
   |---------|-----|
   | `executionRoleArn` | `execution_role_arn` |
   | `taskRoleArn` | `task_role_arn` |
   | `cloudfront_s3-admin-front_domain` | `cloudfront_domain_name` |

3. Check that the frontend domain and all its subdomains support HTTPS.
   CloudFront now sends HSTS, and browsers remember it for a year, even if you
   roll back.
4. Set `container_insights = true` if Container Insights is on by default in
   your AWS account and you want to keep it.
5. Use full ARNs in `secrets_arn`, with the six-character suffix.
6. If you still pass `tsl_certificate_arn` or `tsl_certificatecloudfront`,
   rename them to `alb_certificate_arn` and `cloudfront_certificate_arn`.

Then run `terraform plan -out=tfplan` and read it before applying. It should
not replace or destroy the database, the frontend bucket or the distribution.
The renamed module calls move their state through `moved` blocks. See
[CHANGELOG.md](CHANGELOG.md) for every change.

**Keep an existing database on MySQL 8.0.** New stacks now get MySQL 8.4,
because RDS standard support for 8.0 ended on 31 July 2026 and 8.0 is billed
under RDS Extended Support. A stack created on 8.0 must pin its version on the
`rds` module call in `main.tf` until you plan the major upgrade:

```hcl
module "rds" {
  source = "./modules/rds"
  # ...
  engine_version = "8.0"
}
```

With the pin, the plan shows no change to the instance or its parameter group.
Without it, the plan creates a `mysql8.4` parameter group and asks RDS for a
major version upgrade, which it refuses because the module does not set
`allow_major_version_upgrade`; the apply fails at that step. Upgrading to 8.4
is a separate, planned change: test it on a snapshot restore first, and note
that the 8.4 parameter group uses `utf8mb4` where the 8.0 one used `utf8`.

## Upgrading from the 2021 template

A stack applied from the earlier version of this template needs three things
handled before its first apply with this one. Run `terraform plan -out=tfplan`
and read it before applying; it should replace neither the database nor the
frontend bucket.

**Keep the database from being replaced.** Turning on storage encryption
replaces an RDS instance, and Terraform deletes the old one using the settings
already in state: `skip_final_snapshot = true` and no deletion protection. The
database would be deleted with no final snapshot. Set `storage_encrypted =
false` on the `rds` module call; everything else in this version,
including deletion protection, backups and the managed password, applies in
place. Moving to encrypted storage is then a separate, planned migration:
snapshot, copy the snapshot with encryption, restore, and cut over.

**Keep the frontend bucket.** The bucket used to be named after
`admin_front_domain` and is now named by `admin_front_bucket`. If the two
differ, set `admin_front_bucket` to the old domain value, or the plan replaces
the bucket (and fails, because it is not empty).

**Clear the old security group rules.** Rules moved from inline blocks to
`aws_vpc_security_group_*_rule` resources. Terraform stops managing the old
inline rules rather than removing them, so the public `0.0.0.0/0` rules on the
ALB and task groups would stay, and the new rules would collide with the
identical ones and fail as duplicates. Revoke every rule on the `alb`,
`ecs_task` and `rds_sg` groups, then apply straight away; traffic is cut in
between.

```bash
for sg in sg-ALB sg-TASK sg-RDS; do
  aws ec2 revoke-security-group-ingress --group-id "$sg" --ip-permissions "$(aws ec2 describe-security-groups --group-ids "$sg" --query 'SecurityGroups[0].IpPermissions')"
  aws ec2 revoke-security-group-egress --group-id "$sg" --ip-permissions "$(aws ec2 describe-security-groups --group-ids "$sg" --query 'SecurityGroups[0].IpPermissionsEgress')"
done
```

## Security posture

- The frontend bucket blocks all public access and has ACLs disabled. Only the
  distribution can read it, through an Origin Access Control with a bucket
  policy conditioned on the distribution ARN.
- The load balancer accepts 443 from the CloudFront origin-facing prefix list
  only, and forwards only requests carrying the shared `X-Origin-Verify`
  header. Port 80 is closed at the security group.
- The HTTPS listener uses `ELBSecurityPolicy-TLS13-1-2-2021-06`.
- Tasks accept traffic from the ALB security group, not from the internet.
- RDS storage is encrypted, backups run for 7 days, deletion protection is on,
  and the master password never passes through Terraform state.
- The execution role injects secrets at task start; the task role carries the
  application's own permissions. They are separate roles with separate policies.

## Operational notes

**The application must read its database credentials from Secrets Manager.**
The ARN arrives as `DATABASE_SECRET_ARN`, and the task role is allowed to read
it. `DATABASE_URL` and `DATABASE_NAME` are plain environment variables.

**Upload `index.html` with `Cache-Control: no-cache`.** Hashed assets should
get a long `max-age`, but a cached shell points at asset filenames the next
deploy has replaced. There is a `CachingDisabled` behaviour on `/index.html`,
which does not cover a request to `/`.

**A prefix list spends its max-entries count against the security group rule
quota.** The CloudFront list is large, which is why the ALB group has a single
ingress rule. Adding another rule that references it may need a quota increase.

**A deployment pipeline owns the running revision.** The service ignores
changes to `task_definition` and `desired_count`, so task definition edits here
take effect on the pipeline's next deploy, not on `terraform apply`. That
includes `DATABASE_SECRET_ARN`: it reaches running tasks only if the pipeline
builds its revision from the Terraform-managed task definition. The
[example deploy workflow](examples/github-actions/deploy-app.yml) does.

**Rotating the origin header causes a short burst of 403s.** Replacing
`random_password.origin_verify` updates the listener rule in seconds, while the
distribution takes minutes to deploy the new header. To rotate without errors,
add the new value to the listener rule's `values` first, let CloudFront deploy
it, then remove the old one.

**Certificates are regional.** CloudFront reads only from `us-east-1`; the ALB
reads only from the stack's own region. Two certificates, always.

## Known gaps

Not yet configured: CloudFront and ALB access logs, VPC flow logs, a WAF,
ECR tag immutability, VPC endpoints for ECR and Secrets Manager, and service
autoscaling. The matching Checkov checks are listed under "Roadmap" in
`.checkov.yaml`; each is a good first contribution. They are tracked as
issues labelled
[`good first issue`](https://github.com/fabriciolelis/terraform-ecs-rds-template/labels/good%20first%20issue)
and
[`help wanted`](https://github.com/fabriciolelis/terraform-ecs-rds-template/labels/help%20wanted).

The application connects with the RDS **master** credentials. It should have
its own database user with only the privileges it needs, with that user's
secret passed in place of `DATABASE_SECRET_ARN`.

## Contributing

See [CONTRIBUTING.md](CONTRIBUTING.md). CI runs `terraform fmt`,
`terraform validate`, TFLint and Checkov on every pull request.

## License

[Apache-2.0](LICENSE)
