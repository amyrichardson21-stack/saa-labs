terraform {
  required_version = ">= 1.10"
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.0"
    }
    archive = {
      source  = "hashicorp/archive"
      version = "~> 2.4"
    }
  }
}

provider "aws" {
  region = var.region

  # Every resource gets these tags, so you can always find what a project created.
  default_tags {
    tags = {
      Project   = "saa-labs"
      Lab       = "04-serverless-pipeline"
      ManagedBy = "terraform"
    }
  }
}
