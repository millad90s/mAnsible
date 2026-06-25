.DEFAULT_GOAL := help
SHELL := /bin/bash

.PHONY: help deps lint syntax test ping site staging dry-run

help: ## Show this help
	@grep -E '^[a-zA-Z_-]+:.*?## .*$$' $(MAKEFILE_LIST) \
		| awk 'BEGIN {FS = ":.*?## "}; {printf "  \033[36m%-12s\033[0m %s\n", $$1, $$2}'

deps: ## Install Galaxy collections and Python tooling
	ansible-galaxy collection install -r requirements.yml
	pip install -r requirements-dev.txt

lint: ## Run yamllint + ansible-lint
	yamllint -c .yamllint .
	ansible-lint

syntax: ## Syntax-check all playbooks
	for pb in playbooks/*.yml; do \
		ansible-playbook --syntax-check $$pb -i inventories/staging/hosts.yml; \
	done

test: ## Run Molecule tests for the common and nginx roles
	cd roles/common && molecule test
	cd roles/nginx && molecule test

ping: ## Connectivity check against the production inventory
	ansible all -m ping

dry-run: ## Check-mode run of site.yml against staging
	ansible-playbook playbooks/site.yml -i inventories/staging/hosts.yml --check --diff

staging: ## Converge the staging environment
	ansible-playbook playbooks/site.yml -i inventories/staging/hosts.yml

site: ## Converge production
	ansible-playbook playbooks/site.yml -i inventories/production/hosts.yml
