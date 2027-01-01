output "state_bucket" {
  description = "Bucket that holds the Terraform state. `make bootstrap` writes it to backend.hcl."
  value       = aws_s3_bucket.state.bucket
}
