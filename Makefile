.RECIPEPREFIX := >
ENV := infra/envs/lab
BUCKET = eks-sre-lab-tfstate-$(shell aws sts get-caller-identity --query Account --output text)
INIT = terraform init -backend-config=bucket=$(BUCKET)

.PHONY: fmt validate-bootstrap validate-lab plan up down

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
