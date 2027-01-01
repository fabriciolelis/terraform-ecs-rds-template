mock_provider "aws" {
  mock_data "aws_iam_policy_document" { defaults = { json = "{}" } }
}

variables {
  name                       = "test"
  alb_certificate_arn        = "arn:aws:acm:us-west-2:123456789012:certificate/00000000-0000-0000-0000-000000000001"
  cloudfront_certificate_arn = "arn:aws:acm:us-east-1:123456789012:certificate/00000000-0000-0000-0000-000000000002"
}

run "defaults_pass" {
  command = plan
}

# The mismatch runs set all three lists, so a local terraform.tfvars cannot
# change the counts they compare.
run "private_mismatch_fails" {
  command = plan
  variables {
    availability_zones = ["us-west-2a", "us-west-2b", "us-west-2c"]
    private_subnets    = ["10.0.0.0/20", "10.0.32.0/20", "10.0.64.0/20", "10.0.96.0/20"]
    public_subnets     = ["10.0.16.0/20", "10.0.48.0/20", "10.0.80.0/20"]
  }
  expect_failures = [var.private_subnets]
}

run "public_mismatch_fails" {
  command = plan
  variables {
    availability_zones = ["us-west-2a", "us-west-2b", "us-west-2c"]
    private_subnets    = ["10.0.0.0/20", "10.0.32.0/20", "10.0.64.0/20"]
    public_subnets     = ["10.0.16.0/20", "10.0.48.0/20"]
  }
  expect_failures = [var.public_subnets]
}

run "two_az_matching_pass" {
  command = plan
  variables {
    availability_zones = ["us-west-2a", "us-west-2b"]
    private_subnets    = ["10.0.0.0/20", "10.0.32.0/20"]
    public_subnets     = ["10.0.16.0/20", "10.0.48.0/20"]
  }
}
