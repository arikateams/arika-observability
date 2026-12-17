terraform {
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.0"
    }
  }

  required_version = ">= 1.5.0"
}

provider "aws" {
  region = "us-east-1"
}

module "arika-staging" {
  source           = "../../modules/app_server"
  ami_id           = var.ami_id
  instance_type    = var.instance_type
  instance_count   = var.instance_count
  environment      = var.environment
  key_name         = var.key_name
  private_key_path = var.private_key_path





}

