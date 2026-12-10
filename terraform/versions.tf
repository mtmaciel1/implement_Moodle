terraform {
  required_version = ">= 1.4.0"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.0"
    }
  }
}

provider "aws" {
  region = var.aws_region
}

variable "aws_region" {
  description = "Regiao AWS onde todos os recursos serao criados (AWS Academy Learner Lab opera exclusivamente em us-east-1, N. Virginia)."
  type        = string
  default     = "us-east-1"
}
