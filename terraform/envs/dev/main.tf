terraform {
  required_version = ">= 1.6"
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.0"
    }
  }

  # Remote state created by terraform/bootstrap.
  # Replace the bucket name with the "state_bucket" output of the bootstrap.
  backend "s3" {
    bucket         = "tfstate-aws-k8s-platform-eac59bb5"
    key            = "envs/dev/terraform.tfstate"
    region         = "eu-north-1"
    dynamodb_table = "tfstate-lock-aws-k8s-platform"
    encrypt        = true
  }
}

provider "aws" {
  region = var.region
  default_tags {
    tags = { Project = "aws-k8s-platform", Environment = "dev", ManagedBy = "terraform" }
  }
}

locals {
  name     = "platform-dev"
  services = ["gateway", "catalog", "orders"]
}

module "network" {
  source = "../../modules/network"
  name   = local.name
}

module "eks" {
  source     = "../../modules/eks"
  name       = local.name
  vpc_id     = module.network.vpc_id
  subnet_ids = module.network.private_subnet_ids
}

module "ecr" {
  source       = "../../modules/ecr"
  repositories = local.services
}

module "github_oidc" {
  source              = "../../modules/github-oidc"
  github_repo         = var.github_repo
  ecr_repository_arns = module.ecr.repository_arns
}
