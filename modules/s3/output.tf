
output "cloudfront_domain" {
  value = aws_cloudfront_distribution.root_s3_distribution.domain_name
}

output "bucket_name" {
  value = aws_s3_bucket.root_bucket.id
}

output "distribution_id" {
  value = aws_cloudfront_distribution.root_s3_distribution.id
}
