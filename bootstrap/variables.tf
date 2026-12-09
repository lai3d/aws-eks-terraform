variable "region" {
  description = "AWS region for the state bucket."
  type        = string
  default     = "ap-southeast-1"
}

variable "bucket_prefix" {
  description = "State bucket name prefix; a random suffix is appended for global uniqueness."
  type        = string
  default     = "tfstate"
}

variable "noncurrent_version_expiration_days" {
  description = "Days to keep old versions of state files."
  type        = number
  default     = 90
}
