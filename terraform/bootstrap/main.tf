# Run ONCE, with a local state, to create the remote state storage used by envs/dev.
#   cd terraform/bootstrap && terraform init && terraform apply
# Never destroy this one while envs/dev still has resources.

terraform {
  required_version = ">= 1.6"
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.0"
    }
    random = {
      source  = "hashicorp/random"
      version = "~> 3.6"
    }
  }
}

variable "region" {
  type    = string
  default = "eu-north-1" # Stockholm
}

provider "aws" {
  region = var.region
  default_tags {
    tags = { Project = "aws-k8s-platform", ManagedBy = "terraform" }
  }
}

resource "random_id" "suffix" {
  byte_length = 4
}

# S3 bucket that stores the Terraform state file.
resource "aws_s3_bucket" "state" {
  bucket = "tfstate-aws-k8s-platform-${random_id.suffix.hex}"
}

resource "aws_s3_bucket_versioning" "state" {
  bucket = aws_s3_bucket.state.id
  versioning_configuration {
    status = "Enabled" # lets you recover a previous state if one gets corrupted
  }
}

resource "aws_s3_bucket_server_side_encryption_configuration" "state" {
  bucket = aws_s3_bucket.state.id
  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm = "AES256"
    }
  }
}

resource "aws_s3_bucket_public_access_block" "state" {
  bucket                  = aws_s3_bucket.state.id
  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

# DynamoDB table used as a lock: two "terraform apply" can never run at the same time.
resource "aws_dynamodb_table" "lock" {
  name         = "tfstate-lock-aws-k8s-platform"
  billing_mode = "PAY_PER_REQUEST" # costs nothing when idle
  hash_key     = "LockID"

  attribute {
    name = "LockID"
    type = "S"
  }
}

output "state_bucket" {
  value = aws_s3_bucket.state.bucket
}

output "lock_table" {
  value = aws_dynamodb_table.lock.name
}
