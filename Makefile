# ==============================================================================
# terraform-aws-pypi
# ==============================================================================

VENV           := .venv
PIP            := $(VENV)/bin/pip
BIN            := $(CURDIR)/bin
export PATH    := $(BIN):$(PATH)

# Platform detection for binary downloads
OS             := $(shell uname -s | tr '[:upper:]' '[:lower:]')
UNAME_M        := $(shell uname -m)
ifeq ($(UNAME_M),x86_64)
  ARCH := amd64
else ifeq ($(UNAME_M),amd64)
  ARCH := amd64
else ifeq ($(UNAME_M),arm64)
  ARCH := arm64
else ifeq ($(UNAME_M),aarch64)
  ARCH := arm64
else
  $(error Unsupported architecture: $(UNAME_M))
endif

# Tool versions
TFLINT_VERSION  := 0.64.0
TFDOCS_VERSION  := 0.24.0

TFLINT          := $(BIN)/tflint
TFDOCS          := $(BIN)/terraform-docs

.DEFAULT_GOAL   := help

# End-to-end test account: the maintainers' sandbox. Override for your own, e.g. make e2e E2E_PROFILE=my-sandbox
E2E_PROFILE     ?= coldwheel-nonprod
E2E_REGION      ?= eu-central-1
E2E_ENV         := AWS_PROFILE=$(E2E_PROFILE) AWS_REGION=$(E2E_REGION)

# ==============================================================================
# Setup
# ==============================================================================

.PHONY: venv
venv: ## Create Python virtual environment
	@test -d $(VENV) || python3 -m venv $(VENV)
	@$(PIP) install --upgrade pip

.PHONY: install-python
install-python: venv ## Install Python dev dependencies
	@echo "==> Installing Python requirements..."
	@$(PIP) install -r requirements-dev.txt

.PHONY: install-devops
install-devops: $(TFLINT) $(TFDOCS) ## Download tflint and terraform-docs into ./bin
	@echo "==> DevOps tools ready ($(OS)-$(ARCH))"
	@$(TFLINT) --version
	@$(TFDOCS) --version

.PHONY: install-hooks
install-hooks: install-python ## Install the git pre-commit and pre-push hooks
	@echo "==> Installing pre-commit and pre-push git hooks..."
	@$(VENV)/bin/pre-commit install

$(TFLINT):
	@echo "==> Installing TFLint v$(TFLINT_VERSION)..."
	@mkdir -p $(BIN)
	@curl -sSLo /tmp/tflint.zip \
		"https://github.com/terraform-linters/tflint/releases/download/v$(TFLINT_VERSION)/tflint_$(OS)_$(ARCH).zip"
	@unzip -o /tmp/tflint.zip tflint -d $(BIN)
	@chmod +x $(TFLINT)
	@rm -f /tmp/tflint.zip

$(TFDOCS):
	@echo "==> Installing terraform-docs v$(TFDOCS_VERSION)..."
	@mkdir -p $(BIN)
	@curl -sSLo /tmp/tfdocs.tar.gz \
		"https://github.com/terraform-docs/terraform-docs/releases/download/v$(TFDOCS_VERSION)/terraform-docs-v$(TFDOCS_VERSION)-$(OS)-$(ARCH).tar.gz"
	@tar -xzf /tmp/tfdocs.tar.gz -C $(BIN) terraform-docs
	@chmod +x $(TFDOCS)
	@rm -f /tmp/tfdocs.tar.gz

.PHONY: install
install: install-devops install-hooks ## Bootstrap full local toolchain
	@echo "==> Install complete"

# ==============================================================================
# Terraform quality
# ==============================================================================

.PHONY: fmt
fmt: ## Format Terraform files
	@terraform fmt -recursive .

.PHONY: fmt-check
fmt-check: ## Check Terraform formatting (CI)
	@terraform fmt -check -recursive -diff .

.PHONY: tflint
tflint: $(TFLINT) ## Run TFLint
	@echo "==> Running TFLint..."
	@$(TFLINT) --init
	@$(TFLINT) -f compact

.PHONY: validate
validate: ## Run terraform init + validate
	@echo "==> Validating Terraform..."
	@terraform init -backend=false -input=false
	@terraform validate

.PHONY: parity
parity: $(TFDOCS) ## Check that every input and output of the pinned base module is passed through unchanged
	@echo "==> Checking parity with the base module..."
	@terraform init -backend=false -input=false >/dev/null
	@$(TFDOCS) json --output-file "" . >.terraform/wrapper-docs.json
	@$(TFDOCS) json --output-file "" .terraform/modules/pypi >.terraform/base-docs.json
	@python3 scripts/check-base-parity.py .terraform/wrapper-docs.json .terraform/base-docs.json . .terraform/modules/pypi

.PHONY: e2e
e2e: ## Deploy to the E2E_PROFILE account, run the base module's e2e suite, destroy (KEEP=1 keeps it up)
	@$(E2E_ENV) scripts/e2e.sh run

.PHONY: e2e-test
e2e-test: ## Re-run the suite against a deployment kept with KEEP=1 (PYTEST_ARGS="-k upload" for a part)
	@$(E2E_ENV) scripts/e2e.sh test

.PHONY: e2e-destroy
e2e-destroy: ## Remove the e2e deployment (re-run hours later if Lambda@Edge replicas block it)
	@$(E2E_ENV) scripts/e2e.sh down

.PHONY: tf-test
tf-test: ## Run Terraform unit tests with mocked providers (Terraform >= 1.7)
	@echo "==> Running terraform test..."
	@terraform init -backend=false -input=false
	@terraform test

.PHONY: docs
docs: $(TFDOCS) ## Generate Terraform docs into README.md
	@echo "==> Generating terraform-docs..."
	@$(TFDOCS) .

.PHONY: docs-check
docs-check: docs ## Fail if README docs are out of date (CI)
	@git diff --exit-code -- README.md || \
		(echo "ERROR: README.md terraform docs are stale. Run 'make docs' and commit." && exit 1)

.PHONY: lint
lint: fmt-check tflint ## Format-check + TFLint

.PHONY: pre-commit
pre-commit: install-python ## Run all pre-commit hooks on every file
	@echo "==> Running pre-commit..."
	@$(VENV)/bin/pre-commit run --all-files --show-diff-on-failure


# ==============================================================================
# Release
# ==============================================================================

.PHONY: release
release: ## Start a release VERSION=x.y.z: branch, CHANGELOG, README pin, commit, push (CONTRIBUTING.md)
	@scripts/release.sh start $(VERSION)

.PHONY: release-tag
release-tag: ## After the release pull request is merged: tag main with its version (starts the Release workflow)
	@scripts/release.sh tag

# ==============================================================================
# Meta
# ==============================================================================

.PHONY: check
check: pre-commit validate tf-test parity ## Run full local CI suite

.PHONY: clean
clean: ## Remove caches, venv, and downloaded binaries
	@rm -rf $(VENV) $(BIN) .terraform
	@echo "==> Cleaned"

.PHONY: help
help: ## Show available targets
	@grep -E '^[a-zA-Z_-]+:.*?## .*$$' $(MAKEFILE_LIST) | \
		awk 'BEGIN {FS = ":.*?## "}; {printf "\033[36m%-18s\033[0m %s\n", $$1, $$2}'
