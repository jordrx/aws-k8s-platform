SERVICES := gateway catalog orders
CLUSTER  := platform
TF_DEV   := terraform/envs/dev

.PHONY: test lint build compose kind-up kind-load deploy-local open-local kind-down \
        tf-bootstrap tf-up tf-down kubeconfig addons-eks argocd-install load-test

## ---------- Code ----------
test:  ## Run the unit tests of every service
	@for s in $(SERVICES); do echo "== $$s"; (cd services/$$s && python -m pytest -q) || exit 1; done

lint:  ## Lint and format check
	ruff check services && ruff format --check services

build:  ## Build the 3 images locally
	@for s in $(SERVICES); do docker build -t $$s:local services/$$s || exit 1; done

compose:  ## Run the whole stack with Docker Compose (http://localhost:8080/api/products)
	docker compose up --build

## ---------- Local Kubernetes (kind) ----------
kind-up:  ## Create the kind cluster with metrics-server and Traefik
	kind create cluster --config k8s/kind-config.yaml
	helm repo add metrics-server https://kubernetes-sigs.github.io/metrics-server/
	helm repo add traefik https://traefik.github.io/charts
	helm repo update
	helm upgrade --install metrics-server metrics-server/metrics-server -n kube-system \
	  --set args={--kubelet-insecure-tls}
	helm upgrade --install traefik traefik/traefik -n traefik --create-namespace

kind-load: build  ## Copy the local images into the kind nodes
	@for s in $(SERVICES); do kind load docker-image $$s:local --name $(CLUSTER); done

deploy-local: kind-load  ## Install the Helm chart on kind
	helm upgrade --install platform charts/platform

open-local:  ## Reach the gateway through Traefik on http://localhost:8080
	kubectl port-forward -n traefik svc/traefik 8080:80

load-test:  ## Generate traffic to watch the autoscaler (needs k6)
	k6 run --vus 50 --duration 2m k8s/load-test.js

kind-down:
	kind delete cluster --name $(CLUSTER)

## ---------- AWS (costs money while it runs: always finish with make tf-down) ----------
tf-bootstrap:  ## Once: create the S3 bucket and DynamoDB table for the remote state
	cd terraform/bootstrap && terraform init && terraform apply

tf-up:  ## Create VPC + EKS + ECR, and print how long it took
	cd $(TF_DEV) && terraform init && time terraform apply -auto-approve

kubeconfig:  ## Point kubectl at EKS
	$$(cd $(TF_DEV) && terraform output -raw configure_kubectl)

addons-eks:  ## Traefik behind an AWS load balancer + metrics-server
	helm repo add traefik https://traefik.github.io/charts
	helm repo add metrics-server https://kubernetes-sigs.github.io/metrics-server/
	helm repo update
	helm upgrade --install metrics-server metrics-server/metrics-server -n kube-system
	helm upgrade --install traefik traefik/traefik -n traefik --create-namespace \
	  --set service.type=LoadBalancer

argocd-install:  ## Install Argo CD and register the application
	kubectl create namespace argocd --dry-run=client -o yaml | kubectl apply -f -
	kubectl apply -n argocd --server-side -f https://raw.githubusercontent.com/argoproj/argo-cd/stable/manifests/install.yaml
	kubectl apply -f argocd/application.yaml

tf-down:  ## Destroy everything in AWS (except the state bucket), and print how long it took
	-helm uninstall traefik -n traefik  # removes the AWS load balancer first
	cd $(TF_DEV) && time terraform destroy -auto-approve
