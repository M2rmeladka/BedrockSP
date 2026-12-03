# stratpick Makefile
#
# Single entry point for installing, testing, linting and packaging.

PREFIX ?= /usr/local
DESTDIR ?=
SUDO_USER ?=
VERSION := $(shell cat VERSION 2>/dev/null || echo dev)
DISTDIR := dist/stratpick-$(VERSION)
DISTTAR := dist/stratpick-$(VERSION).tar.gz

SHELL_SCRIPTS := \
	install.sh \
	uninstall.sh \
	test/run_tests.sh \
	scripts/setup-bedrock.sh \
	scripts/lib/common.sh \
	contrib/nvidia-compat/refresh-nvidia-compat

DESTDIR_ARG := $(if $(DESTDIR),--destdir "$(DESTDIR)")

.PHONY: all help install install-bedrock install-nvidia uninstall test lint fmt check dist release clean

all: help

help: ## Show this help
	@grep -hE '^[a-zA-Z0-9_-]+:.*?## ' $(MAKEFILE_LIST) | \
		sort | \
		awk 'BEGIN {FS = ":.*?## "}; {printf "  \033[36m%-18s\033[0m %s\n", $$1, $$2}'

install: ## Install the picker only (no autologin)
	@./install.sh --prefix "$(PREFIX)" $(DESTDIR_ARG)

install-bedrock: ## Install Bedrock adapter + tty1 autologin for $(SUDO_USER)
	@test -n "$(SUDO_USER)" || { \
		echo "SUDO_USER is not set; run: sudo make install-bedrock" >&2; exit 1; }
	@./install.sh --prefix "$(PREFIX)" $(DESTDIR_ARG) \
		--user "$(SUDO_USER)" --bedrock

install-nvidia: ## Install Bedrock adapter + NVIDIA compat units for $(SUDO_USER)
	@test -n "$(SUDO_USER)" || { \
		echo "SUDO_USER is not set; run: sudo make install-nvidia" >&2; exit 1; }
	@./install.sh --prefix "$(PREFIX)" $(DESTDIR_ARG) \
		--user "$(SUDO_USER)" --bedrock --nvidia

uninstall: ## Remove installed files (keeps logs and the NVIDIA farm)
	@./uninstall.sh --prefix "$(PREFIX)" $(DESTDIR_ARG)

test: ## Run the test suite
	@./test/run_tests.sh

lint: ## Run shellcheck on every shell script
	@command -v shellcheck >/dev/null 2>&1 || { \
		echo "shellcheck not installed" >&2; exit 1; }
	shellcheck -s sh src/stratpick/stratpick
	shellcheck -s sh $(SHELL_SCRIPTS)

fmt: ## Check shell formatting with shfmt (optional)
	@if command -v shfmt >/dev/null 2>&1; then \
		shfmt -d -s -i 4 src/stratpick/stratpick $(SHELL_SCRIPTS); \
	else \
		echo "shfmt not installed; skipping formatting check"; \
	fi

check: lint test ## Run lint and tests

dist: ## Build a release tarball in dist/
	@rm -rf dist
	@mkdir -p "$(DISTDIR)"
	@cp -a src contrib scripts examples docs test VERSION LICENSE README.md \
		CHANGELOG.md install.sh uninstall.sh Makefile "$(DISTDIR)/"
	@tar -czf "$(DISTTAR)" -C dist "stratpick-$(VERSION)"
	@rm -rf "$(DISTDIR)"
	@echo "Created $(DISTTAR)"

release: dist ## Publish the GitHub release for v$(VERSION)
	@command -v gh >/dev/null 2>&1 || { echo "gh not installed" >&2; exit 1; }
	@test -f "docs/releases/v$(VERSION).md" || { \
		echo "missing docs/releases/v$(VERSION).md" >&2; exit 1; }
	gh release create "v$(VERSION)" "$(DISTTAR)" \
		--title "stratpick v$(VERSION)" \
		--notes-file "docs/releases/v$(VERSION).md"

clean: ## Remove build artifacts
	rm -rf build dist *.tar.gz
