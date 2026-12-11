# EKS cluster: AWS runs the control plane, we run 2 small SPOT worker nodes.

variable "name" {
  type = string
}

variable "kubernetes_version" {
  type = string
  # Check the versions in STANDARD support before changing this:
  #   aws eks describe-cluster-versions --query "clusterVersions[].{v:clusterVersion,status:versionStatus}"
  # A version in EXTENDED support costs about 6x more per hour.
  default = "1.36"
}

variable "vpc_id" {
  type = string
}

variable "subnet_ids" {
  type = list(string)
}

module "eks" {
  source  = "terraform-aws-modules/eks/aws"
  version = "~> 21.0"

  name               = var.name
  kubernetes_version = var.kubernetes_version

  # Public API endpoint so kubectl works from your laptop. Fine for a demo.
  endpoint_public_access = true

  # The IAM identity that runs "terraform apply" becomes cluster admin.
  enable_cluster_creator_admin_permissions = true

  vpc_id     = var.vpc_id
  subnet_ids = var.subnet_ids

  addons = {
    coredns    = {}
    kube-proxy = {}
    vpc-cni = {
      before_compute = true
    }
    # Lets pods get AWS permissions through an IAM role, without any access key.
    eks-pod-identity-agent = {
      before_compute = true
    }
  }

  eks_managed_node_groups = {
    default = {
      ami_type       = "AL2023_x86_64_STANDARD"
      instance_types = ["t3.medium", "t3a.medium"] # two types = better SPOT availability
      capacity_type  = "SPOT"                      # up to ~70% cheaper, can be reclaimed

      min_size     = 1
      max_size     = 3
      desired_size = 2
    }
  }
}

output "cluster_name" {
  value = module.eks.cluster_name
}

output "cluster_endpoint" {
  value = module.eks.cluster_endpoint
}
