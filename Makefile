# Developer entry points. `make` alone runs the full gate: lint, test, build.
# Nothing here installs software or changes system settings.

SHELL := /bin/bash
.SHELLFLAGS := -euo pipefail -c
MAKEFLAGS += --no-print-directory

PROJECT := BlendedPill.xcodeproj
SCHEME := BlendedPill
CONFIGURATION ?= Debug
BUILD_DIR := build
DERIVED_DATA := $(BUILD_DIR)/DerivedData
PACKAGE_DIR := Packages/IsletKit

# The app name comes from the identity file, so a rename stays a one-file
# change. PRODUCT_NAME there must be a literal value.
APP_NAME := $(shell sed -n 's/^PRODUCT_NAME[[:space:]]*=[[:space:]]*//p' Config/Identity.xcconfig | sed 's/[[:space:]]*$$//')
APP := $(DERIVED_DATA)/Build/Products/$(CONFIGURATION)/$(APP_NAME).app

SWIFT_SOURCES := App $(PACKAGE_DIR)/Package.swift $(PACKAGE_DIR)/Sources $(PACKAGE_DIR)/Tests
SHIPPING_SOURCES := App $(PACKAGE_DIR)/Sources
REQUIRED_TOOLS := xcodebuild swift xcodegen swiftlint

# Matches compiler, linker and build-system warnings, not flags such as
# -warnings-as-errors in logged command lines.
WARNING_PATTERN := (^|: )warning: |^--- xcodebuild: WARNING

.PHONY: all help bootstrap generate build test lint format verify archive-mas archive-direct clean

all: lint test build

help:
	@echo "make bootstrap       check required tools, then generate the project"
	@echo "make generate        generate $(PROJECT) from project.yml (XcodeGen)"
	@echo "make build           build the app ($(CONFIGURATION)), fail on warnings, scan the binary for private API"
	@echo "make test            run the IsletKit tests and the tool self-tests"
	@echo "make lint            SwiftLint, swift format lint, private API source scan"
	@echo "make format          rewrite Swift sources with swift format"
	@echo "make verify          screenshot check of the menu bar (not implemented yet)"
	@echo "make archive-mas     Mac App Store archive (not implemented yet)"
	@echo "make archive-direct  Developer ID archive and notarized DMG (not implemented yet)"
	@echo "make clean           remove build output and the generated project"

bootstrap:
	@missing=0; \
	for tool in $(REQUIRED_TOOLS); do \
		if command -v "$$tool" >/dev/null; then \
			printf '%-11s %s\n' "$$tool" "$$(command -v "$$tool")"; \
		else \
			printf '%-11s MISSING\n' "$$tool" >&2; missing=1; \
		fi; \
	done; \
	if [[ $$missing -ne 0 ]]; then \
		echo "bootstrap: install the missing tools (Xcode from the App Store; brew install xcodegen swiftlint), then rerun." >&2; \
		exit 1; \
	fi
	@$(MAKE) generate

generate:
	@xcodegen generate --spec project.yml --quiet
	@echo "generate: $(PROJECT)"

build: generate
	@mkdir -p $(BUILD_DIR)
	@echo "build: $(SCHEME) ($(CONFIGURATION)), log in $(BUILD_DIR)/xcodebuild.log"
	@if ! xcodebuild -project $(PROJECT) -scheme $(SCHEME) -configuration $(CONFIGURATION) \
		-destination 'platform=macOS' -derivedDataPath $(DERIVED_DATA) build \
		> $(BUILD_DIR)/xcodebuild.log 2>&1; then \
		grep -E '(^|: )error: ' $(BUILD_DIR)/xcodebuild.log >&2 || tail -n 40 $(BUILD_DIR)/xcodebuild.log >&2; \
		echo "build: FAILED" >&2; exit 1; \
	fi
	@if grep -E '$(WARNING_PATTERN)' $(BUILD_DIR)/xcodebuild.log >&2; then \
		echo "build: FAILED, warnings above" >&2; exit 1; \
	fi
	@Tools/check-private-api --binary "$(APP)"
	@echo "build: OK, $(APP)"

test:
	@mkdir -p $(BUILD_DIR)
	@if ! swift test --package-path $(PACKAGE_DIR) > $(BUILD_DIR)/swift-test.log 2>&1; then \
		cat $(BUILD_DIR)/swift-test.log >&2; echo "test: FAILED" >&2; exit 1; \
	fi
	@if grep -E '$(WARNING_PATTERN)' $(BUILD_DIR)/swift-test.log >&2; then \
		echo "test: FAILED, warnings above" >&2; exit 1; \
	fi
	@grep -E '^(✔|✘) (Test run|Suite)' $(BUILD_DIR)/swift-test.log | grep -v 'with 0 tests' || true
	@Tools/tests/check-private-api-test
	@echo "test: OK"

lint:
	@swiftlint lint --strict --quiet
	@swift format lint --strict --recursive --parallel $(SWIFT_SOURCES)
	@Tools/check-private-api --sources $(SHIPPING_SOURCES)
	@echo "lint: OK"

format:
	@swift format format --in-place --recursive --parallel $(SWIFT_SOURCES)

verify:
	@echo "verify: not implemented yet. Tools/verify-menubar (backlog item verify-tooling) will" >&2
	@echo "        screenshot the menu bar and check that the strip is #000000." >&2
	@exit 1

archive-mas:
	@echo "archive-mas: not implemented yet (Phase 4, release prep). It will need DEVELOPMENT_TEAM" >&2
	@echo "             in Config/Identity.xcconfig and an Apple Distribution certificate." >&2
	@exit 1

archive-direct:
	@echo "archive-direct: not implemented yet (Phase 4, release prep). It will need DEVELOPMENT_TEAM," >&2
	@echo "                a Developer ID Application certificate and a notarytool keychain profile." >&2
	@exit 1

clean:
	rm -rf $(BUILD_DIR) $(PROJECT) $(PACKAGE_DIR)/.build
