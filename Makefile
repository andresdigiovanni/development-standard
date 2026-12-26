# ShellCheck and Bats fall back to Docker and npx when they are not installed.
SHELLCHECK ?= $(shell command -v shellcheck || echo docker run --rm -v "$(CURDIR):/mnt:ro" koalaman/shellcheck:stable)
BATS ?= $(shell command -v bats || echo npx --yes bats)

.PHONY: check test test-bash3 ci

check:
	$(SHELLCHECK) install.sh .standard/bin/devstd .standard/lib/*.sh

test:
	$(BATS) tests

# The Bash version of macOS, with BusyBox tools.
test-bash3:
	docker build -q -t devstd-bash3 -f tests/bash3.Dockerfile tests
	docker run --rm -v "$(CURDIR):/src:ro" devstd-bash3 bats /src/tests

# What CI runs on Linux. "make test" does not need Docker, so Bash 3.2 is apart.
ci:
	.standard/bin/devstd ci
	$(MAKE) test-bash3

# >>> development-standard >>>
include .standard/standard.mk
.PHONY: setup commit release publish
setup: devstd-setup
commit: devstd-commit
release: devstd-release
publish: devstd-publish
# <<< development-standard <<<
