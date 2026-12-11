output "cluster_name" {
  value = module.eks.cluster_name
}

output "configure_kubectl" {
  description = "Run this to point kubectl at the new cluster"
  value       = "aws eks update-kubeconfig --region ${var.region} --name ${module.eks.cluster_name}"
}

output "ecr_registry" {
  description = "Put this in charts/platform/values-dev.yaml (image.registry)"
  value       = module.ecr.registry
}

output "github_actions_role_arn" {
  description = "Save it as the GitHub repository variable AWS_ROLE_ARN"
  value       = module.github_oidc.role_arn
}
