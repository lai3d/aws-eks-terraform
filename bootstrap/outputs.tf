output "bucket_name" {
  value = aws_s3_bucket.state.id
}

output "backend_hcl" {
  description = "Contents for ../terraform/backend.hcl"
  value       = <<-EOT
    bucket = "${aws_s3_bucket.state.id}"
    region = "${var.region}"
  EOT
}
