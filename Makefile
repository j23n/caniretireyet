# Last Monday: every command a contributor, an agent and CI run. The targets follow the
# build contract the j23n apps share (j23n/apple-ci); .apple-ci/apple.mk is a copy of its rules
# (`make update-apple-ci` refreshes it). On Linux, put /opt/swift/usr/bin on the PATH first
# (CLAUDE.md).

SHELL := /bin/bash
PYTHON ?= python3

PROJECT_SPEC := project.yml
XCODEPROJ := CanIRetireYet.xcodeproj
# The project lists every file, so it's generated again when a folder's files change: a new branch
# adds some, or a pull removes one.
PROJECT_INPUTS := $(shell find App -type d)
# Where your team and bundle identifier were before Signing.xcconfig: make project warns while it exists.
SIGNING_OLD := App/Config/Local.xcconfig
SCHEME := CanIRetireYet
PLATFORMS := ios mac
SWIFT_PACKAGES := .
# The app's unit tests (App/Tests) run on the Mac, signed to run locally without the entitlements an
# app without a provisioning profile can't launch with. `make screenshots` runs the scheme's screen
# tests.
TEST_APP_PLATFORMS := mac
TEST_APP_FLAGS := -only-testing:CanIRetireYetTests CODE_SIGN_ENTITLEMENTS= ENABLE_HARDENED_RUNTIME=NO

include .apple-ci/apple.mk

RESULTS ?= $(CURDIR)/.build/results
SCREENSHOTS ?= $(CURDIR)/.build/screenshots
SCREENSHOT_SCRIPT := .github/scripts/screenshots.py
SCREEN_TESTS := CanIRetireYetScreenTests
US_SCREEN_TESTS := CanIRetireYetScreenTests/ScreenshotTests/usScreens(_:)
US_SCREENSHOTS ?= $(CURDIR)/.build/us-screenshots
# Numbers and dates as in the US, whatever the Mac's own region is.
SCREENSHOT_REGION := -testLanguage en -testRegion US
TAP_PLATFORMS ?= iphone mac
TAPS = $(XCODEBUILD) $(XCODEBUILD_FLAGS) test -project $(XCODEPROJ) -scheme CanIRetireYetTaps -derivedDataPath '$(DERIVED_DATA)'

.PHONY: help bootstrap test build-package automerge-linux oracle screenshots screenshots-us taps taps-mac taps-iphone try-sync try-sync-pause try-sync-resume \
	try-sync-clean ci-linux ci-macos ci-macos-app open-mac-app clean

help:
	@echo "make bootstrap    XcodeGen and the Xcode project"
	@echo "make signing TEAM=…   your team, in Signing.xcconfig (git ignores it)"
	@echo "make test         the package's tests (macOS and Linux)"
	@echo "make build        the app and its widgets for the iOS Simulator and the Mac, unsigned"
	@echo "make test-app     the app's unit tests (App/Tests) on the Mac"
	@echo "make open-mac-app whether the Mac app that make test-app builds opens (a Mac only)"
	@echo "make oracle       the numbers worked out again from the docs, compared with retire's (tools/oracle)"
	@echo "make screenshots  each screen on the Mac and iPhone and iPad simulators, as pictures in .build/screenshots"
	@echo "make taps         taps through adding files in the running app, on the Mac and an iPhone simulator"
	@echo "make screenshots-us  the US screens for the website and the App Store, zipped in .build/us-screenshots"
	@echo "make try-sync     sync between the Mac app and two simulators, without iCloud (then -pause, -resume, -clean)"
	@echo "make ci-linux | ci-macos | ci-macos-app   what CI runs"

bootstrap: tools project

# The package and the CLI; no warnings in our code (CLAUDE.md).
build-package:
	$(SWIFT) build

# RecordStorage's Automerge on Linux: its Rust core, built once into .deps/ (tools/automerge-linux).
# Macs use the prebuilt framework that automerge-swift ships.
automerge-linux:
	SWIFT="$(SWIFT)" tools/automerge-linux/setup.sh

ifeq ($(shell uname -s),Linux)
build-package swift-test: automerge-linux
endif

test: swift-test

# The oracle (tools/oracle/README.md): the export's numbers, saved, money in and out, the savings
# rate and the planner's deterministic run worked out again in Python from the docs, and compared
# with what the package's retire prints for the example library, the made-up libraries in
# tools/oracle/scenarios.py and changed copies of the example library's plans.
oracle: build-package
	cd tools/oracle && RETIRE="$$($(SWIFT) build --show-bin-path)/retire" $(PYTHON) -m unittest

# The screen tests (App/ScreenTests) on the Mac (signed to run locally, without the entitlements an
# app without a provisioning profile can't launch with, or its sandbox, so they can write their
# pictures) and on the newest iPhone and iPad simulators, booted while the Mac's run builds. Their pictures
# go to .build/screenshots (TEST_RUNNER_ hands SCREENSHOTS_DIR to the tests) and into the log
# (App/README.md, "Screenshots").
screenshots: project
	@mkdir -p $(RESULTS)
	@rm -rf $(RESULTS)/mac.xcresult $(RESULTS)/iphone.xcresult $(RESULTS)/ipad.xcresult $(SCREENSHOTS)
	@status=0; \
	device=$$($(PYTHON) $(SCREENSHOT_SCRIPT) pick-iphone) && xcrun simctl boot "$$device" || true; \
	ipad=$$($(PYTHON) $(SCREENSHOT_SCRIPT) pick-ipad) && xcrun simctl boot "$$ipad" || true; \
	export TEST_RUNNER_SCREENSHOTS_DIR='$(SCREENSHOTS)'; \
	$(XCODEBUILD) $(XCODEBUILD_FLAGS) test -project $(XCODEPROJ) -scheme $(SCHEME) -destination 'platform=macOS' \
	  '-only-testing:$(SCREEN_TESTS)' $(SCREENSHOT_REGION) -derivedDataPath $(DERIVED_DATA) -resultBundlePath $(RESULTS)/mac.xcresult \
	  $(SIGNED_LOCALLY) CODE_SIGN_ENTITLEMENTS= ENABLE_HARDENED_RUNTIME=NO || status=1; \
	$(XCODEBUILD) $(XCODEBUILD_FLAGS) test -project $(XCODEPROJ) -scheme $(SCHEME) -destination "platform=iOS Simulator,id=$$device" \
	  '-only-testing:$(SCREEN_TESTS)' $(SCREENSHOT_REGION) -derivedDataPath $(DERIVED_DATA) -resultBundlePath $(RESULTS)/iphone.xcresult \
	  $(UNSIGNED) || status=1; \
	$(XCODEBUILD) $(XCODEBUILD_FLAGS) test -project $(XCODEPROJ) -scheme $(SCHEME) -destination "platform=iOS Simulator,id=$$ipad" \
	  '-only-testing:$(SCREEN_TESTS)' $(SCREENSHOT_REGION) -derivedDataPath $(DERIVED_DATA) -resultBundlePath $(RESULTS)/ipad.xcresult \
	  $(UNSIGNED) || status=1; \
	$(PYTHON) $(SCREENSHOT_SCRIPT) print $(SCREENSHOTS) || status=1; \
	$(PYTHON) $(SCREENSHOT_SCRIPT) failures $(RESULTS) || status=1; \
	exit $$status

# Taps through adding files in the running app, on the Mac and the newest iPhone simulator
# (App/TapTests, App/README.md, "Tapping through"). A picture of each step goes to .build/screenshots.
taps: $(addprefix taps-,$(TAP_PLATFORMS))

taps-mac: project
	@mkdir -p $(RESULTS) $(SCREENSHOTS)
	TEST_RUNNER_SCREENSHOTS_DIR='$(SCREENSHOTS)' $(TAPS) -destination 'platform=macOS' \
	  -resultBundlePath $(RESULTS)/taps-mac-$$(date +%Y%m%d-%H%M%S).xcresult \
	  $(SIGNED_LOCALLY) CODE_SIGN_ENTITLEMENTS='$$(TAP_TESTS_ENTITLEMENTS)' ENABLE_HARDENED_RUNTIME=NO

taps-iphone: project
	@mkdir -p $(RESULTS) $(SCREENSHOTS)
	device=$$($(PYTHON) $(SCREENSHOT_SCRIPT) pick-iphone); xcrun simctl boot "$$device" || true; \
	TEST_RUNNER_SCREENSHOTS_DIR='$(SCREENSHOTS)' $(TAPS) -destination "platform=iOS Simulator,id=$$device" \
	  -resultBundlePath $(RESULTS)/taps-iphone-$$(date +%Y%m%d-%H%M%S).xcresult $(UNSIGNED)

# The US example library's screens for the website and the App Store, in a folder and a zip of their
# own each time. The Mac's come from the screen tests. The iPhone's and iPad's are the simulators' own
# screenshots of the running app, with the status bar and the bars' glass, which a view a test draws
# doesn't have.
screenshots-us: project
	@status=0; run=$$(date +%Y%m%d-%H%M%S); out='$(US_SCREENSHOTS)'/$$run; mkdir -p "$$out" $(RESULTS); \
	export TEST_RUNNER_SCREENSHOTS_DIR="$$out"; \
	$(XCODEBUILD) $(XCODEBUILD_FLAGS) test -project $(XCODEPROJ) -scheme $(SCHEME) -destination 'platform=macOS' \
	  '-only-testing:$(US_SCREEN_TESTS)' $(SCREENSHOT_REGION) -derivedDataPath '$(DERIVED_DATA)' \
	  -resultBundlePath $(RESULTS)/mac-us-$$run.xcresult \
	  $(SIGNED_LOCALLY) CODE_SIGN_ENTITLEMENTS= ENABLE_HARDENED_RUNTIME=NO || status=1; \
	$(MAKE) --no-print-directory build-ios || status=1; \
	for family in iphone ipad; do \
	  device=$$($(PYTHON) $(SCREENSHOT_SCRIPT) pick-$$family) && \
	  $(PYTHON) $(SCREENSHOT_SCRIPT) simulator "$$device" $$family \
	    '$(DERIVED_DATA)/Build/Products/$(CONFIG)-iphonesimulator/Last Monday.app' "$$out" || status=1; \
	done; \
	(cd "$$out" && zip -q "../us-screenshots-$$run.zip" *.png) || status=1; \
	echo "$$(ls "$$out" | wc -l | tr -d ' ') of 18 pictures: $(US_SCREENSHOTS)/us-screenshots-$$run.zip"; \
	exit $$status

# Sync between the Mac app, an iPhone and an iPad simulator, through a folder instead of iCloud and with
# the example library, or a copy of LIBRARY=<folder> (App/README.md, "Trying sync on one Mac"). The Mac's app is
# signed to run locally, without the entitlements that need a provisioning profile.
try-sync: project build-ios
	$(XCODE) -destination '$(MAC_DESTINATION)' build $(SIGNED_LOCALLY) CODE_SIGN_ENTITLEMENTS= ENABLE_HARDENED_RUNTIME=NO
	@PRODUCTS='$(DERIVED_DATA)/Build/Products' LIBRARY='$(LIBRARY)' tools/try-sync/try-sync.sh start

try-sync-pause try-sync-resume try-sync-clean: try-sync-%:
	@PRODUCTS='$(DERIVED_DATA)/Build/Products' tools/try-sync/try-sync.sh $*

ci-linux: build-package test oracle

# The Mac's run on main and by hand: the app for the iOS Simulator and the Mac, its unit tests, and
# whether the Mac app opens. Linux builds and tests the whole package on every push, and building the
# app builds every package module it links.
ci-macos: build test-app open-mac-app

# A pull request's Mac run (ci.yml): the app for the Mac and its unit tests. The iOS Simulator's
# build, whose iPhone-only code is a few hundred lines, waits for main, or a ci:ios label.
ci-macos-app: build-mac test-app open-mac-app

# Opens the Mac app that test-app built and checks that it's still running after 10 seconds. It has a
# made-up library in memory: it never looks for the real one, iCloud, the Keychain or the App Store.
# The tests start it through Xcode, which finds frameworks that the app alone doesn't.
open-mac-app: test-app
	@'$(DERIVED_DATA)/Build/Products/Debug/Last Monday.app/Contents/MacOS/Last Monday' -screenLibrary example -screenNoRun & \
	app=$$!; sleep 10; \
	if kill -0 $$app 2>/dev/null; then kill $$app; echo "The Mac app opens."; \
	else echo "The Mac app stopped within 10 seconds of opening."; exit 1; fi

clean:
	rm -rf $(XCODEPROJ) .build/DerivedData $(RESULTS) $(SCREENSHOTS)
