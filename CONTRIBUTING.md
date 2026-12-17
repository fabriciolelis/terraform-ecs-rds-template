# Contributing

Issues and pull requests are welcome. Good places to start are the items
under "Known gaps" in the README, and the "Roadmap" checks skipped in
`.checkov.yaml`: each one is a self-contained change.

## Before opening a pull request

Run the same checks as CI:

```bash
terraform fmt -recursive
terraform init -backend=false && terraform validate
tflint --init && tflint --recursive --config "$PWD/.tflint.hcl"
checkov --directory . --config-file .checkov.yaml --compact --quiet
```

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
