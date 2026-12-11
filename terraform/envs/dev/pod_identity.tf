# Example of least privilege for a pod: the "orders" service account can READ
# one S3 bucket, through EKS Pod Identity. No access key exists anywhere.
# Test: kubectl run s3test --rm -it --image=amazon/aws-cli --overrides='{"spec":{"serviceAccountName":"orders"}}' -- s3 ls s3://<bucket>

resource "aws_s3_bucket" "demo" {
  bucket_prefix = "platform-dev-demo-"
  force_destroy = true
}

data "aws_iam_policy_document" "pod_trust" {
  statement {
    actions = ["sts:AssumeRole", "sts:TagSession"]
    principals {
      type        = "Service"
      identifiers = ["pods.eks.amazonaws.com"]
    }
  }
}

resource "aws_iam_role" "orders_pod" {
  name               = "platform-dev-orders-pod"
  assume_role_policy = data.aws_iam_policy_document.pod_trust.json
}

data "aws_iam_policy_document" "read_demo_bucket" {
  statement {
    actions   = ["s3:ListBucket"]
    resources = [aws_s3_bucket.demo.arn]
  }
  statement {
    actions   = ["s3:GetObject"]
    resources = ["${aws_s3_bucket.demo.arn}/*"]
  }
}

resource "aws_iam_role_policy" "orders_pod" {
  role   = aws_iam_role.orders_pod.id
  policy = data.aws_iam_policy_document.read_demo_bucket.json
}

resource "aws_eks_pod_identity_association" "orders" {
  cluster_name    = module.eks.cluster_name
  namespace       = "default"
  service_account = "orders"
  role_arn        = aws_iam_role.orders_pod.arn
}

output "demo_bucket" {
  value = aws_s3_bucket.demo.bucket
}
