mock_provider "aws" {
  mock_data "aws_iam_policy_document" { defaults = { json = "{}" } }
}

variables {
  name                       = "test"
  alb_certificate_arn        = "arn:aws:acm:us-west-2:123456789012:certificate/00000000-0000-0000-0000-000000000001"
  cloudfront_certificate_arn = "arn:aws:acm:us-east-1:123456789012:certificate/00000000-0000-0000-0000-000000000002"
}

run "full_arn_passes" {
  command = plan
  variables {
    secrets_arn = ["arn:aws:secretsmanager:us-west-2:111122223333:secret:demo-app-AbCdEf"]
  }
}

run "no_secrets_passes" {
  command = plan
  variables {
    secrets_arn    = []
    secrets_values = []
  }
}

# IAM matches these against the real ARN, so stacks that use them already work.
run "wildcard_arn_passes" {
  command = plan
  variables {
    secrets_arn = [
      "arn:aws:secretsmanager:us-west-2:111122223333:secret:demo-app-??????",
      "arn:aws:secretsmanager:us-west-2:111122223333:secret:demo-app-*",
    ]
  }
}

run "arn_without_suffix_fails" {
  command = plan
  variables {
    secrets_arn = [
      "arn:aws:secretsmanager:us-west-2:111122223333:secret:demo-app-AbCdEf",
      "arn:aws:secretsmanager:us-west-2:111122223333:secret:demo-app",
    ]
  }
  expect_failures = [var.secrets_arn]
}

# The JSON key belongs in secrets_values, not in the IAM resource.
run "arn_with_json_key_fails" {
  command = plan
  variables {
    secrets_arn = ["arn:aws:secretsmanager:us-west-2:111122223333:secret:demo-app-AbCdEf:API_KEY::"]
  }
  expect_failures = [var.secrets_arn]
}
