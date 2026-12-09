.RECIPEPREFIX := >
ENV := infra/envs/lab

.PHONY: fmt validate-bootstrap up down

fmt:
> terraform fmt -recursive

validate-bootstrap:
> cd bootstrap && terraform init -backend=false && terraform validate

# Phase 1 fills in infra/envs/lab. Until then these targets refuse to run.
up:
> @test -d $(ENV) || (echo "Phase 1 not built yet: $(ENV) does not exist" && exit 1)
> cd $(ENV) && terraform init && terraform apply

down:
> @test -d $(ENV) || (echo "Nothing to destroy: $(ENV) does not exist" && exit 1)
> cd $(ENV) && terraform destroy
