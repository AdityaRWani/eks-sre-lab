.RECIPEPREFIX := >
ENV := infra/envs/lab
BUCKET = eks-sre-lab-tfstate-$(shell aws sts get-caller-identity --query Account --output text)
INIT = terraform init -backend-config=bucket=$(BUCKET)

.PHONY: images obs-config fmt validate-bootstrap validate-lab plan up down obs-up obs-down dashboard demo-monitored grafana-password port-forward-grafana port-forward-prometheus port-forward-alertmanager

fmt:
> terraform fmt -recursive

validate-bootstrap:
> cd bootstrap && terraform init -backend=false && terraform validate

validate-lab:
> cd $(ENV) && terraform init -backend=false && terraform validate

plan:
> cd $(ENV) && $(INIT) && terraform plan

up:
> @test -d $(ENV) || (echo "Phase 1 not built yet: $(ENV) does not exist" && exit 1)
> cd $(ENV) && $(INIT) && terraform apply

down:
> @test -d $(ENV) || (echo "Nothing to destroy: $(ENV) does not exist" && exit 1)
> cd $(ENV) && $(INIT) && terraform destroy

# Builds both images for linux/amd64 and pushes them to ECR. Run after `make up`: the repos are destroyed with the cluster.
# Usage: make images [TAG=...]   (default tag is the short git commit; Docker Desktop must be running)
ACCOUNT_ID_NOW = $(shell aws sts get-caller-identity --query Account --output text)
REGISTRY = $(ACCOUNT_ID_NOW).dkr.ecr.us-east-1.amazonaws.com
TAG ?= $(shell git rev-parse --short HEAD)
images:
> aws ecr get-login-password --region us-east-1 | docker login --username AWS --password-stdin $(REGISTRY)
> docker buildx build --platform linux/amd64 --push -f app/frontend/Dockerfile -t $(REGISTRY)/eks-sre-lab/frontend:$(TAG) app
> docker buildx build --platform linux/amd64 --push -f app/backend/Dockerfile -t $(REGISTRY)/eks-sre-lab/backend:$(TAG) app
> @echo "pushed tag $(TAG)"

# ---- Phase 3, Piece 5 Part B: monitoring on the cluster (run after `make up` and the kubeconfig command) ----
OBS_VALUES = charts/observability/values.yaml
OBS_TPL = charts/observability/alertmanager.tpl.yaml
OBS_AM = charts/observability/alertmanager.generated.yaml

# Builds the untracked Alertmanager config from the template and the Terraform output.
obs-config:
> cd $(ENV) && $(INIT) >/dev/null && terraform output -raw alerts_topic_arn > ../../../charts/observability/topic.arn.tmp
> sed "s|TOPIC_ARN|$$(cat charts/observability/topic.arn.tmp)|" $(OBS_TPL) > $(OBS_AM)
> @echo "wrote $(OBS_AM)"

obs-up: obs-config
> helm repo add prometheus-community https://prometheus-community.github.io/helm-charts
> helm repo update
> helm upgrade --install kube-prometheus-stack prometheus-community/kube-prometheus-stack --namespace monitoring --create-namespace -f $(OBS_VALUES) -f $(OBS_AM) --wait --timeout 10m
> $(MAKE) dashboard

# Loads the latency SLO dashboard. The Grafana sidecar picks up ConfigMaps labelled grafana_dashboard=1.
dashboard:
> kubectl -n monitoring create configmap latency-slo-dashboard --from-file=latency-slo.json=app/grafana/dashboards/latency-slo.json --dry-run=client -o yaml | kubectl apply -f -
> kubectl -n monitoring label configmap latency-slo-dashboard grafana_dashboard=1 --overwrite

# Deploys the demo chart with its ServiceMonitor and PrometheusRule switched on. Usage: make demo-monitored ACCOUNT_ID=... TAG=...
demo-monitored:
> helm upgrade --install demo charts/demo --set image.registry=$(ACCOUNT_ID).dkr.ecr.us-east-1.amazonaws.com --set image.tag=$(TAG) --set monitoring.enabled=true

grafana-password:
> @kubectl -n monitoring get secret kube-prometheus-stack-grafana -o jsonpath='{.data.admin-password}' | base64 -d; echo

port-forward-grafana:
> kubectl -n monitoring port-forward svc/kube-prometheus-stack-grafana 3000:80

port-forward-prometheus:
> kubectl -n monitoring port-forward svc/kps-prometheus 9090:9090

port-forward-alertmanager:
> kubectl -n monitoring port-forward svc/kps-alertmanager 9093:9093

# Uninstall monitoring before `make down`, so no volumes or load balancers are left behind.
obs-down:
> helm uninstall kube-prometheus-stack -n monitoring
