# Contributing

Issues and pull requests are welcome. Good places to start are the items
under "Known gaps" in the README, and the "Roadmap" checks skipped in
`.checkov.yaml`: each one is a self-contained change.

Each of those gaps has an issue. Issues labelled
[`good first issue`](https://github.com/fabriciolelis/terraform-ecs-rds-template/labels/good%20first%20issue)
are small and touch one module; issues labelled
[`help wanted`](https://github.com/fabriciolelis/terraform-ecs-rds-template/labels/help%20wanted)
are larger or need a design decision first. Comment on an issue before you
start, so two people do not work on the same one.

You do not need an AWS account to contribute: every check in CI runs without
credentials.

## Before opening a pull request

Run the same checks as CI:

```bash
terraform fmt -recursive
terraform init -backend=false && terraform validate
terraform test
tflint --init && tflint --recursive --config "$PWD/.tflint.hcl"
checkov --directory . --config-file .checkov.yaml --compact --quiet
terraform-docs -c .terraform-docs.yml .
```

## Updating the architecture diagram

The diagram in the README is generated with
[Archify](https://github.com/tt-a1i/archify) 3.5.0 from
`docs/architecture.json`. Edit that file, not the SVGs. Then, with `ARCHIFY`
pointing at the `archify` folder of the release and Chrome or Chromium
installed (needs Node 18 or later):

```bash
node "$ARCHIFY/bin/archify.mjs" deliver architecture docs/architecture.json /tmp/architecture.html
rm -f docs/architecture-light.svg docs/architecture-dark.svg
node "$ARCHIFY/bin/export-svg.mjs" /tmp/architecture.html docs/architecture-light.svg light
node "$ARCHIFY/bin/export-svg.mjs" /tmp/architecture.html docs/architecture-dark.svg dark
```

Commit the JSON and both SVGs together.

## Guidelines

- Keep defaults safe and cheap. A feature that costs money, such as a WAF or
  Multi-AZ, goes behind a variable that is off by default, unless it closes a
  security gap.
- Do not replace existing resources on upgrade. If a change would, add a
  `moved` block or explain the migration in the README.
- When you fix a gap that Checkov reports, remove its check from
  `.checkov.yaml` in the same pull request.
- Add a line to `CHANGELOG.md` under "Unreleased".
- Never commit `.tfvars`, state files or real ARNs.
