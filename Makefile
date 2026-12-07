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
VERIFY_DIR := Tools/VerifyMenuBar

# The app name comes from the identity file, so a rename stays a one-file
# change. PRODUCT_NAME there must be a literal value.
APP_NAME := $(shell sed -n 's/^PRODUCT_NAME[[:space:]]*=[[:space:]]*//p' Config/Identity.xcconfig | sed 's/[[:space:]]*$$//')
APP := $(DERIVED_DATA)/Build/Products/$(CONFIGURATION)/$(APP_NAME).app

# Distribution (archive-mas, archive-direct; see Tools/archive). The team
# defaults to DEVELOPMENT_TEAM in the identity file; set TEAM_ID to use
# another. NOTARY_PROFILE names a notarytool keychain profile. DRY_RUN=1
# builds an ad-hoc signed archive and runs the checks without any
# credentials.
TEAM_ID ?= $(shell sed -n 's/^DEVELOPMENT_TEAM[[:space:]]*=[[:space:]]*//p' Config/Identity.xcconfig | sed 's/[[:space:]]*$$//')
NOTARY_PROFILE ?=
DRY_RUN ?=
export TEAM_ID NOTARY_PROFILE DRY_RUN

SWIFT_SOURCES := App $(PACKAGE_DIR)/Package.swift $(PACKAGE_DIR)/Sources $(PACKAGE_DIR)/Tests \
	$(VERIFY_DIR)/Package.swift $(VERIFY_DIR)/Sources $(VERIFY_DIR)/Tests
SHIPPING_SOURCES := App $(PACKAGE_DIR)/Sources
REQUIRED_TOOLS := xcodebuild swift xcodegen swiftlint

# Matches compiler, linker and build-system warnings, not flags such as
# -warnings-as-errors in logged command lines.
WARNING_PATTERN := (^|: )warning: |^--- xcodebuild: WARNING

# Each String Catalog, paired with the folder where the build writes the
# strings the compiler finds in its target's code (SWIFT_EMIT_LOC_STRINGS).
# xcodebuild does not update the catalogs: `make strings` does, and
# `make build` fails while one is out of date. See ADR 0008.
INTERMEDIATES := $(DERIVED_DATA)/Build/Intermediates.noindex
STRING_CATALOGS := \
	App/Localizable.xcstrings=$(INTERMEDIATES)/BlendedPill.build/$(CONFIGURATION)/BlendedPill.build/Objects-normal \
	$(PACKAGE_DIR)/Sources/Coordinator/Resources/Localizable.xcstrings=$(INTERMEDIATES)/IsletKit.build/$(CONFIGURATION)/Coordinator-t.build/Objects-normal
STRINGS_CHECK_DIR := $(BUILD_DIR)/strings-check

.PHONY: all help bootstrap generate build strings test coverage lint format verify archive-mas archive-direct clean

all: lint test build

help:
	@echo "make bootstrap       check required tools, then generate the project"
	@echo "make generate        generate $(PROJECT) from project.yml (XcodeGen)"
	@echo "make build           build the app ($(CONFIGURATION)), fail on warnings or stale String Catalogs,"
	@echo "                     scan the binary for private API"
	@echo "make strings         update the String Catalogs from the strings the last build found in the code"
	@echo "make test            run the IsletKit tests and the tool self-tests"
	@echo "make coverage        IsletKit line coverage of the package sources"
	@echo "make lint            SwiftLint, swift format lint, private API source scan"
	@echo "make format          rewrite Swift sources with swift format"
	@echo "make verify          screenshot check of the menu bar: black strip, dark corners, light text"
	@echo "make archive-mas     Mac App Store archive and signed .pkg, checked (TEAM_ID; DRY_RUN=1 without)"
	@echo "make archive-direct  Developer ID archive, notarized and stapled DMG, checked"
	@echo "                     (TEAM_ID, NOTARY_PROFILE; DRY_RUN=1 without)"
	@echo "make clean           remove build output and the generated project; keeps release archives in dist/"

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
	@# Syncs a copy of each catalog and fails if that changes it: a string
	@# is missing, unused, or has a new comment. The copy keeps the file
	@# name, because sync matches it to the table name.
	@i=0; for pair in $(STRING_CATALOGS); do \
		catalog=$${pair%%=*}; extracted=$${pair#*=}; i=$$((i + 1)); \
		files=$$(find "$$extracted" -name '*.stringsdata' 2>/dev/null || true); \
		if [[ -z $$files ]]; then echo "build: FAILED, no extracted strings in $$extracted" >&2; exit 1; fi; \
		copy="$(STRINGS_CHECK_DIR)/$$i/$${catalog##*/}"; mkdir -p "$${copy%/*}"; cp "$$catalog" "$$copy"; \
		xcrun xcstringstool sync "$$copy" --stringsdata $$files 2>/dev/null; \
		if ! cmp -s "$$catalog" "$$copy"; then \
			echo "build: FAILED, $$catalog is out of date; run make strings" >&2; exit 1; \
		fi; \
	done
	@Tools/check-private-api --binary "$(APP)"
	@echo "build: OK, $(APP)"

strings:
	@for pair in $(STRING_CATALOGS); do \
		catalog=$${pair%%=*}; extracted=$${pair#*=}; \
		files=$$(find "$$extracted" -name '*.stringsdata' 2>/dev/null || true); \
		if [[ -z $$files ]]; then echo "strings: no extracted strings in $$extracted; run make build" >&2; exit 1; fi; \
		xcrun xcstringstool sync "$$catalog" --stringsdata $$files; \
	done
	@echo "strings: OK; review the catalog changes with git diff"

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
	@Tools/tests/archive-test
	@if ! swift test --package-path $(VERIFY_DIR) > $(BUILD_DIR)/verify-menubar-test.log 2>&1; then \
		cat $(BUILD_DIR)/verify-menubar-test.log >&2; echo "test: FAILED (verify-menubar)" >&2; exit 1; \
	fi
	@if grep -E '$(WARNING_PATTERN)' $(BUILD_DIR)/verify-menubar-test.log >&2; then \
		echo "test: FAILED, warnings above (verify-menubar)" >&2; exit 1; \
	fi
	@grep -E '^(✔|✘) Test run' $(BUILD_DIR)/verify-menubar-test.log | sed 's/^/verify-menubar: /'
	@echo "test: OK"

# Line coverage of the IsletKit sources (tests and dependencies left out),
# over all six test bundles. The full report goes to build/coverage.txt.
coverage:
	@mkdir -p $(BUILD_DIR)
	@if ! swift test --package-path $(PACKAGE_DIR) --enable-code-coverage > $(BUILD_DIR)/coverage-test.log 2>&1; then \
		cat $(BUILD_DIR)/coverage-test.log >&2; echo "coverage: tests FAILED" >&2; exit 1; \
	fi
	@codecov=$$(swift test --package-path $(PACKAGE_DIR) --show-codecov-path); products=$${codecov%/codecov/*}; \
	objects=(); for bundle in "$$products"/*.xctest; do \
		name=$${bundle##*/}; objects+=(-object "$$bundle/Contents/MacOS/$${name%.xctest}"); \
	done; \
	xcrun llvm-cov report "$${objects[@]}" -instr-profile "$$products/codecov/default.profdata" \
		-ignore-filename-regex='(\.build|Tests)/' > $(BUILD_DIR)/coverage.txt
	@awk '$$1 == "TOTAL" { print "coverage: IsletKit lines " $$10 " (" $$8 " lines, " $$9 " not run); report in $(BUILD_DIR)/coverage.txt" }' \
		$(BUILD_DIR)/coverage.txt

lint:
	@swiftlint lint --strict --quiet
	@cd $(VERIFY_DIR) && swiftlint lint --strict --quiet
	@swift format lint --strict --recursive --parallel $(SWIFT_SOURCES)
	@Tools/check-private-api --sources $(SHIPPING_SOURCES)
	@echo "lint: OK"

format:
	@swift format format --in-place --recursive --parallel $(SWIFT_SOURCES)

# Needs an unlocked screen and Screen Recording permission for the terminal.
# Captures and the report go to build/verify/<time>/; never commit them.
verify:
	@Tools/verify-menubar

# Real archives go to dist/<mas|direct>/<time>/, which clean leaves alone;
# dry runs to build/archive/dry-run/ (see Tools/archive). Uploading to App
# Store Connect is left to the owner.
archive-mas: generate
	@Tools/archive mas

archive-direct: generate
	@Tools/archive direct

clean:
	rm -rf $(BUILD_DIR) $(PROJECT) $(PACKAGE_DIR)/.build $(VERIFY_DIR)/.build
