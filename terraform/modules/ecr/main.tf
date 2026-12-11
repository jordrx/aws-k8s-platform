# One container registry per microservice.

variable "repositories" {
  type = list(string)
}

resource "aws_ecr_repository" "this" {
  for_each = toset(var.repositories)

  name                 = each.value
  image_tag_mutability = "MUTABLE" # the "latest" tag moves; real releases use the commit SHA
  force_delete         = true      # lets "terraform destroy" remove repos that still hold images

  image_scanning_configuration {
    scan_on_push = true
  }
}

# Keep only the 10 most recent images, so storage stays almost free.
resource "aws_ecr_lifecycle_policy" "this" {
  for_each   = aws_ecr_repository.this
  repository = each.value.name

  policy = jsonencode({
    rules = [{
      rulePriority = 1
      description  = "Keep last 10 images"
      selection = {
        tagStatus   = "any"
        countType   = "imageCountMoreThan"
        countNumber = 10
      }
      action = { type = "expire" }
    }]
  })
}

output "repository_arns" {
  value = [for r in aws_ecr_repository.this : r.arn]
}

output "registry" {
  # <account>.dkr.ecr.<region>.amazonaws.com
  value = split("/", values(aws_ecr_repository.this)[0].repository_url)[0]
}
