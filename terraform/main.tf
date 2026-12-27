terraform {
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.0"
    }
  }
}

provider "aws" {
  region = "us-east-1"
}

data "aws_availability_zones" "available" {}

# Network: 2 public subnets, no NAT gateway (saves ~$32/month)
module "vpc" {
  source  = "terraform-aws-modules/vpc/aws"
  version = "~> 6.0"

  name                    = "portfolio"
  cidr                    = "10.0.0.0/16"
  azs                     = slice(data.aws_availability_zones.available.names, 0, 2)
  public_subnets          = ["10.0.1.0/24", "10.0.2.0/24"]
  map_public_ip_on_launch = true
  public_subnet_tags      = { "kubernetes.io/role/elb" = 1 }
}

# EKS in Auto Mode: AWS adds/removes nodes, disks and load balancers
module "eks" {
  source  = "terraform-aws-modules/eks/aws"
  version = "~> 21.0"

  name                                     = "portfolio"
  kubernetes_version                       = "1.35"
  endpoint_public_access                   = true
  enable_cluster_creator_admin_permissions = true
  compute_config = {
    enabled    = true
    node_pools = ["general-purpose"]
  }

  vpc_id     = module.vpc.vpc_id
  subnet_ids = module.vpc.public_subnets
}

# Image registry for the Drupal image
resource "aws_ecr_repository" "portfolio" {
  name         = "portfolio"
  force_delete = true
}

output "ecr_url" {
  value = aws_ecr_repository.portfolio.repository_url
}
