PYTHON ?= python3
VENV ?= .venv
BIN := $(abspath $(VENV))/bin

.PHONY: help setup test lint up smoke down
help: ## Show available targets
	@awk -F ':.*## ' '/^[a-z-]+:.*## / {printf "  %-15s %s\n", $$1, $$2}' $(MAKEFILE_LIST)

setup: ## Install Python development dependencies locally
	$(PYTHON) -m venv $(VENV)
	$(BIN)/python -m pip install -q -r services/python/dev.txt

test: ## Run Python tests and the Go race detector
	cd services/python && $(BIN)/python -m pytest -q
	cd services/go && go test -race ./...

lint: ## Check Python, Go and the Compose manifest
	$(BIN)/ruff check services/python scripts
	$(BIN)/ruff format --check services/python scripts
	cd services/go && test -z "$$(gofmt -l .)" && go vet ./...
	docker compose config -q

up: ## Build both clocks and wait for readiness
	docker compose up --build --wait --wait-timeout 90

smoke: ## Check the live HTTP contract on both ports
	$(PYTHON) scripts/smoke.py

down: ## Stop the local stack and retain the visit database
	$(STACK) down

.PHONY: terraform
terraform: ## Format-check, validate and mock-test each provider independently
	terraform fmt -check -recursive infra/terraform
	@set -e; for root in infra/terraform/*/; do \
		terraform -chdir=$$root init -backend=false -input=false -lockfile=readonly && \
		terraform -chdir=$$root validate && \
		terraform -chdir=$$root test || exit 1; \
	done

.PHONY: ansible
ansible: ## Check deployment syntax and render port bindings locally
	ansible-playbook -i infra/ansible/inventory/example.ini infra/ansible/site.yml --syntax-check
	ansible-playbook -i localhost, infra/ansible/preview.yml

STACK = docker compose -f compose.yaml -f observability/compose.yaml
.PHONY: observe
observe: ## Add Grafana, Prometheus, Loki, Alloy and Jaeger
	$(STACK) up --build --wait --wait-timeout 120

.PHONY: telemetry
telemetry: ## Test both dashboards, seven scrape targets and fresh logs
	$(STACK) exec -T prometheus promtool check config /etc/prometheus/prometheus.yml
	$(PYTHON) scripts/check_observability.py
	$(PYTHON) scripts/check_trace.py

.PHONY: render chart
render: ## Export plain Kubernetes manifests without test hooks
	@mkdir -p build
	helm template clock deploy/chart --no-hooks > build/clock.yaml

chart: render ## Validate local and production chart profiles
	helm lint deploy/chart --strict
	helm lint experiments/replicas --strict
	helm template counters experiments/replicas > build/counters.yaml
	helm lint deploy/chart --strict -f deploy/chart/values-prod.yaml
	helm template clock deploy/chart -f deploy/chart/values-prod.yaml \
		--set ingress.enabled=true,vault.enabled=true,vault.role=demo,vault.path=kv/data/demo \
		> build/production.yaml
	kubeconform -strict -summary -kubernetes-version 1.35.0 build/clock.yaml build/production.yaml build/counters.yaml

.PHONY: cluster
cluster: ## Run the Helm test and replace a pod in a disposable kind cluster
	docker compose build
	./scripts/cluster.sh

.PHONY: ipfs
ipfs: ## Add and retrieve the standalone clock in an offline Kubo container
	./scripts/ipfs.sh

.PHONY: traffic
traffic: ## Send three minutes of sample traffic to the local dashboard
	$(PYTHON) scripts/traffic.py

.PHONY: recording
recording: ## Capture a live terminal demo with agg and default ports
	$(PYTHON) scripts/record_demo.py
	agg --theme github-dark --font-family "DejaVu Sans Mono" --font-size 21 \
		--line-height 1.3 --last-frame-duration 3.5 build/demo.cast build/demo.gif

.PHONY: scan policy
scan: ## Scan local images and write CycloneDX inventories under build/security
	./scripts/scan.sh

policy: ## Run Checkov on all three Terraform roots
	checkov --framework terraform -d infra/terraform --compact --quiet

.PHONY: benchmark
benchmark: ## Run three local k6 trials of both time APIs
	mkdir -p build
	@set -e; for run in 1 2 3; do \
		k6 run --quiet --no-usage-report -e RUN=trial-$$run benchmarks/clocks.js; \
	done

.PHONY: gitops
gitops: ## Exercise Argo CD rollback and automatic drift correction in kind
	docker compose build
	./scripts/gitops.sh

.PHONY: recovery
recovery: ## Stop the local Go service, verify the alert, then restore it
	$(PYTHON) scripts/recovery.py

.PHONY: site
site: ## Assemble the interactive demo and measured results for GitHub Pages
	$(PYTHON) scripts/site.py

.PHONY: release-up
release-up: ## Start the verified GHCR images by digest without building locally
	docker compose -f compose.yaml -f compose.release.yaml up --no-build --pull always --wait --wait-timeout 90

.PHONY: images
images: ## Compare the same Go binary in scratch and distroless containers
	./scripts/images.sh

.PHONY: secrets
secrets: ## Verify SOPS and live Vault injection in a disposable kind cluster
	docker compose build
	./scripts/secrets.sh

.PHONY: peers
peers: ipfs ## Transfer the offline site between two isolated Kubo nodes
	./scripts/peers.sh

.PHONY: yandex
yandex: ## Test a private Yandex Cloud host plan with a mocked provider
	terraform -chdir=experiments/yandex fmt -check
	terraform -chdir=experiments/yandex init -input=false -backend=false -lockfile=readonly
	terraform -chdir=experiments/yandex validate
	terraform -chdir=experiments/yandex test
