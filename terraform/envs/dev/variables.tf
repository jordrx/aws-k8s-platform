variable "region" {
  type    = string
  default = "eu-west-3" # Paris
}

variable "github_repo" {
  type        = string
  description = "owner/repo allowed to push images, for example jordrx/aws-k8s-platform"
  default     = "jordrx/aws-k8s-platform"
}
