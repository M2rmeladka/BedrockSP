# stratpick Makefile

PREFIX ?= /usr/local
BINDIR = $(PREFIX)/bin
SHAREDIR = $(PREFIX)/share/stratpick
SYSTEMD_DIR = /etc/systemd/system
GETTY_DROPIN = $(SYSTEMD_DIR)/getty@tty1.service.d

.PHONY: all install uninstall test lint clean help

all:
	@echo "stratpick - TTY session picker"
	@echo "Targets:"
	@echo "  make install        Install picker only (no autologin)"
	@echo "  make install-bedrock  Install with Bedrock adapter + autologin for \$SUDO_USER"
	@echo "  make install-nvidia   Install with Bedrock + NVIDIA compat (requires \$SUDO_USER)"
	@echo "  make uninstall        Remove all installed files"
	@echo "  make test             Run shellcheck and basic tests"
	@echo "  make lint             Run shellcheck on all scripts"
	@echo "  make clean            Remove build artifacts"

install:
	@./install.sh --prefix $(PREFIX)

install-bedrock:
	@./install.sh --prefix $(PREFIX) --user \"$(SUDO_USER)\" --bedrock

install-nvidia:
	@./install.sh --prefix $(PREFIX) --user \"$(SUDO_USER)\" --bedrock --nvidia

uninstall:
	@./uninstall.sh --prefix $(PREFIX)

test: lint
	@./test/run_tests.sh

lint:
	@which shellcheck >/dev/null 2>&1 || (echo "shellcheck not installed" && exit 1)
	shellcheck -s sh src/stratpick/stratpick
	shellcheck -s sh contrib/nvidia-compat/refresh-nvidia-compat
	shellcheck -s sh scripts/setup-bedrock.sh
	shellcheck -s sh install.sh
	shellcheck -s sh uninstall.sh

clean:
	rm -rf build dist *.tar.gz

# Release packaging
VERSION = $(shell git describe --tags --always --dirty 2>/dev/null || echo "dev")
DIST = stratpick-$(VERSION)

dist: clean
	@mkdir -p $(DIST)
	@cp -r src contrib scripts examples docs LICENSE README.md install.sh uninstall.sh Makefile $(DIST)/
	@tar -czf $(DIST).tar.gz $(DIST)
	@rm -rf $(DIST)
	@echo "Created $(DIST).tar.gz"

help:
	@grep -E '^[a-zA-Z_-]+:.*?## .*$$' $(MAKEFILE_LIST) | sort | awk 'BEGIN {FS = ":.*?## "}; {printf "\033[36m%-20s\033[0m %s\n", $$1, $$2}'