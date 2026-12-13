# Kubernetes Platform on AWS

A production-style platform for a small microservices application: infrastructure as code with **Terraform**, **Kubernetes (EKS)**, **Helm**, CI/CD with **GitHub Actions**, and GitOps delivery with **Argo CD**.

![CI](https://github.com/jordrx/aws-k8s-platform/actions/workflows/ci-cd.yml/badge.svg)

## Architecture

```mermaid
flowchart LR
    dev[git push] --> gha[GitHub Actions<br/>lint · tests · Trivy]
    gha -- OIDC, no keys --> ecr[(Amazon ECR)]
    gha -- bumps image tag --> repo[(Git repo<br/>values-dev.yaml)]
    repo --> argo[Argo CD]
    subgraph aws[AWS · eu-north-1]
      subgraph vpc[VPC · 2 AZ]
        lb[Load balancer] --> traefik[Traefik ingress]
        subgraph eks[EKS cluster]
          traefik --> gw[gateway]
          gw --> cat[catalog]
          gw --> ord[orders]
          ord --> redis[(Redis)]
        end
      end
    end
    argo --> eks
    ecr --> eks
```

| Component | Role |
| --- | --- |
| `services/gateway` | Public entry point, forwards to catalog and orders, refuses orders for unknown products |
| `services/catalog` | Product list |
| `services/orders` | Creates and reads orders, stored in Redis |
| `charts/platform` | Helm chart: deployments, probes, requests/limits, autoscaling, ingress, one service account per service |
| `terraform/` | Remote state (S3 + DynamoDB lock), VPC, EKS, ECR, GitHub OIDC role, EKS Pod Identity example |
| `.github/workflows` | CI (lint, tests, image scan) and CD (push to ECR, GitOps tag bump) |
| `argocd/` | Argo CD application that keeps the cluster in sync with Git |

Every service exposes `/health` (liveness) and `/metrics` (Prometheus format). `orders` also exposes `/ready`, which fails when Redis is unreachable.

## Run it locally

Requirements: Docker, Python 3.12, kind, kubectl, Helm.

```bash
make test        # unit tests of the 3 services
make compose     # whole stack with Docker Compose → http://localhost:8080/api/products

make kind-up       # local Kubernetes cluster + metrics-server + Traefik
make deploy-local  # build images, load them into kind, install the chart
make open-local    # → http://localhost:8080/api/products
make load-test     # in another terminal: kubectl get hpa gateway -w
```

## Deploy on AWS

```bash
make tf-bootstrap   # once: S3 bucket + DynamoDB table for the Terraform state
# copy the bucket name into terraform/envs/dev/main.tf (backend "s3")
make tf-up          # VPC + EKS + ECR (prints how long it took)
make kubeconfig
make addons-eks     # Traefik behind an AWS load balancer, metrics-server
make argocd-install # Argo CD + the application
```

Then, in the GitHub repository settings, add the variable `AWS_ROLE_ARN` (output `github_actions_role_arn`) and set `image.registry` in `charts/platform/values-dev.yaml` (output `ecr_registry`). From then on, every merge on `main` is built, scanned, pushed and deployed automatically.

## Cost control

The platform is meant to run only during work sessions.

- `make tf-down` destroys everything (it removes the load balancer first).
- Worker nodes are SPOT instances, with a single NAT gateway.
- ECR keeps only the 10 most recent images.
- An AWS Budgets alert is set at 5 USD and 15 USD.

## Results

| Measure | Value |
| --- | --- |
| Full `terraform apply` | _to be measured_ |
| Full `terraform destroy` | _to be measured_ |
| Merge → running in production | _to be measured_ |
| Total AWS cost of the project | _to be measured_ |

## Design choices

- **Traefik** as ingress controller: the community ingress-nginx project has been retired.
- **OIDC between GitHub and AWS**: no long-lived access key exists anywhere.
- **GitOps**: the cluster state is whatever Git says. A rollback is a `git revert`.
- **Pod Identity** instead of credentials in pods: the `orders` pod can read one S3 bucket, and nothing else.
