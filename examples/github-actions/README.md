# Deploying with GitHub Actions

Two workflows and the IAM roles they assume, for a repository made from this
template. Nothing here runs in the template repository itself: copy the files
into your own repository and follow the steps below.

| File | What it does |
| --- | --- |
| `oidc-role.tf` (+ `variables.tf`, `outputs.tf`, `versions.tf`) | GitHub OIDC provider and two IAM roles. No AWS keys are stored in GitHub |
| `infra.yml` | On a pull request: `fmt`, `plan`, and the plan posted as a comment. On `main`, or run by hand: plan and apply, behind the `production` environment |
| `deploy-app.yml` | Builds the API image, pushes it to ECR tagged with the commit SHA and rolls it out to ECS; uploads the frontend to S3 and invalidates CloudFront |

## Who can assume what

| Role | Trusted subject | Permissions |
| --- | --- | --- |
| `<name>-github-plan-<environment>` | `repo:<owner>/<repo>:pull_request` | `ReadOnlyAccess`, plus the state object and its lock |
| `<name>-github-deploy-<environment>` | `repo:<owner>/<repo>:environment:production` | `infra_policy_arns` (default `AdministratorAccess`), plus a scoped policy for the app deploy and the state |

Pull requests from forks receive no OIDC token, so they cannot assume either
role. Pull requests from branches of the repository can, and they run the
workflow file as changed in the pull request. Anyone who can push a branch can
therefore run their own code as the plan role. `ReadOnlyAccess` reads every
bucket in the account, including the stack's state, which holds the
CloudFront origin header in plain text. In an account that holds anything
else, replace it with a narrower policy, such as `ViewOnlyAccess` plus reads
on the services the stack uses. Only jobs running in the `production` environment can assume the deploy
role, so the environment's protection rules (required reviewers, allowed
branches) decide who can apply and deploy.

**Narrow the deploy role.** Applying the stack creates VPCs, IAM roles, RDS
and CloudFront, which is why `infra_policy_arns` defaults to
`AdministratorAccess`. Replace it with a policy scoped to your stack when you
can. The app deploy permissions are a separate inline policy, so narrowing
the infra policy does not break deploys.

## Setup

1. **Apply the stack** once from your machine, as in the main
   [README](../../README.md#usage). Keep its outputs at hand:

   ```bash
   terraform output
   ```

2. **Create the roles.** Copy this folder somewhere outside the stack's root
   (for example `ci/`), fill in a `terraform.tfvars` and apply it with its own
   state key:

   ```hcl
   region                     = "us-west-2"
   github_repository          = "octo-org/my-app"
   name                       = "demo"        # the stack's name
   environment                = "prod"        # the stack's environment
   tf_state_bucket            = "your-terraform-state"
   tf_state_key               = "ecs-rds/prod.tfstate"
   frontend_bucket            = "<frontend_bucket_name output>"
   cloudfront_distribution_id = "<cloudfront_distribution_id output>"
   # create_oidc_provider = false   # if the account already has the GitHub provider
   ```

   ```bash
   terraform init \
     -backend-config="bucket=your-terraform-state" \
     -backend-config="key=ecs-rds/github-roles-prod.tfstate" \
     -backend-config="region=us-west-2"
   terraform apply
   ```

   Include the environment in the state key (such as `ecs-rds/github-roles-prod.tfstate`)
   so each environment keeps its own state. If you already applied this example
   earlier, keep your current state key so Terraform keeps managing your existing
   roles in place.

3. **Create the `production` environment** in the repository settings. If you
   name it differently, set `deploy_environment` in step 2 and change
   `environment:` in both workflows to match, or the deploy role refuses them. The
   deploy role is only as protected as this environment: any job that names
   it gets credentials, so a collaborator could otherwise add it to a job on
   their own branch.
   - Deployment branches and tags: **Selected branches and tags**, `main` only.
   - Required reviewers, with **Prevent self-review**, if every apply and
     deploy should wait for a second person.

4. **Set the repository variables** (Settings → Secrets and variables →
   Actions → Variables). None of them is a secret.

   | Variable | Value |
   | --- | --- |
   | `AWS_REGION` | The stack's region |
   | `AWS_PLAN_ROLE_ARN` | `plan_role_arn` output of step 2 |
   | `AWS_DEPLOY_ROLE_ARN` | `deploy_role_arn` output of step 2 |
   | `TF_STATE_BUCKET` | State bucket |
   | `TF_STATE_KEY` | The stack's state key |
   | `TFVARS` | The full contents of the stack's `terraform.tfvars`. `*.tfvars` is ignored by git, so the workflow writes it from this variable. Keep secrets in Secrets Manager, as the stack already expects |
   | `ECR_REPOSITORY_URL` | `aws_ecr_repository_url` output |
   | `ECS_CLUSTER` | `ecs_cluster_name` output |
   | `ECS_SERVICE` | `ecs_service_name` output |
   | `TASK_DEFINITION_FAMILY` | `task_definition_family` output |
   | `CONTAINER_NAME` | `container_name` output |
   | `FRONTEND_BUCKET` | `frontend_bucket_name` output |
   | `CLOUDFRONT_DISTRIBUTION_ID` | `cloudfront_distribution_id` output |

5. **Copy the workflows** into `.github/workflows/`. In `deploy-app.yml`,
   replace the API build context (`api`), the frontend build step, `DIST`,
   `ASSETS` and the `paths` filter with your own layout. Until the frontend build is in
   place, that job fails on purpose instead of syncing an empty folder with
   `--delete`.

## How a deploy works

**Infra.** The pull request comment shows the plan against the state at the
moment it was posted. It is informational: it is not what gets applied. On
merge, an approver of the `production` environment approves the merged commit,
not a plan; the `apply` job then plans again and applies that plan straight
away, with no further pause. Its log shows exactly what was applied. If you
need to approve the plan itself, split the job in two: a plan job that uploads
`tfplan` as an artifact and an apply job that downloads it. The artifact holds
values from the state, so treat it as sensitive.

Plans for the same pull request replace each other. Applies queue on their
own: if several merges queue while one waits for approval, GitHub keeps only
the newest, which plans from the latest `main`.

**API.** The image is tagged with the commit SHA. The new task definition
revision starts from the family's latest registered revision, which carries
the environment variables, secrets and roles Terraform set (including
`DATABASE_SECRET_ARN`); only the image changes. The job waits for the service
to become stable, and the service's circuit breaker rolls back a deployment
whose tasks never become healthy, failing the job.

**Frontend.** Content-hashed files (the `ASSETS` folder) are uploaded first
with a one-year `immutable` cache, other files with a five-minute cache, and
`index.html` last with `no-cache`, so it never points at files that are not
there yet. Nothing is deleted until the CloudFront invalidation has finished;
then files the new build no longer has are removed. A tab opened before the
deploy that lazy-loads an old chunk after that point receives the SPA shell
instead of the chunk. Delete the last step to keep earlier releases' files.

**Running at the same time.** The infra apply and the app deploy use
different concurrency groups, so they can overlap. If an apply registers a
new task definition revision while a deploy is running, the next deploy picks
it up; nothing is lost, but avoid merging infra and app changes at the same
moment. Sharing one group would be worse: GitHub keeps one pending run per
group, so a deploy could cancel a queued apply.
