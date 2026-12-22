# Builds, checks, and installs the sidedoor command. Run `make help` for the targets.

PREFIX ?= $(HOME)/.local
TOOLS  := swift run --quiet -c release --package-path BuildTools
DEMO   := xcodebuild -quiet -project Demo/Demo.xcodeproj -scheme Demo CODE_SIGNING_ALLOWED=NO

.PHONY: help build test lint install demo device-check

help: ## List the targets.
	@awk -F':.*## ' '/^[a-z-]+:.*## / { printf "  make %-13s %s\n", $$1, $$2 }' $(MAKEFILE_LIST)

build: ## Build everything in debug.
	swift build

test: ## Run the tests.
	swift test

lint: ## Check every file the way the commit hook checks staged ones, and the branch's story.
	swiftlint lint --quiet
	$(TOOLS) swiftlucid --include-tests .
	$(TOOLS) swiftwhy check Sources

install: ## Build the command and copy it to PREFIX/bin (~/.local/bin unless set).
	swift build -c release --product sidedoor
	mkdir -p $(PREFIX)/bin
	install "$$(swift build -c release --show-bin-path)/sidedoor" $(PREFIX)/bin/sidedoor

demo: ## Build the demo app for a simulator, into .build/demo.
	$(DEMO) -configuration Debug -destination 'generic/platform=iOS Simulator' -derivedDataPath .build/demo build

device-check: ## Check that a device build of the demo contains none of Sidedoor's code.
	$(DEMO) -configuration Release -destination 'generic/platform=iOS' -derivedDataPath .build/device build
	@# The linker keeps one empty marker per module, named FORCE_LOAD, which holds no code.
	@if nm .build/device/Build/Products/Release-iphoneos/Demo.app/Demo | grep -v FORCE_LOAD \
		| grep -E 'SidedoorWire|SidedoorData|SDR|SidedoorKit6Server'; \
		then echo "Sidedoor's code is in the device build" >&2; exit 1; \
		else echo "The device build has none of Sidedoor's code"; fi
