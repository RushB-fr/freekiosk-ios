.PHONY: setup generate open test clean

# Simulator used by `make test`; override with `make test SIMULATOR="iPhone 17 Pro"`.
SIMULATOR ?= iPhone 17

setup:  ## Install the tools (once per Mac)
	brew list xcodegen >/dev/null 2>&1 || brew install xcodegen

generate:  ## Regenerate FreeKiosk.xcodeproj from project.yml
	xcodegen generate

open: generate  ## Regenerate and open the project in Xcode
	open FreeKiosk.xcodeproj

test: generate  ## Run the unit tests on a simulator, like CI
	xcodebuild test -project FreeKiosk.xcodeproj -scheme FreeKiosk \
		-destination "platform=iOS Simulator,name=$(SIMULATOR)" -quiet CODE_SIGNING_ALLOWED=NO

clean:  ## Remove generated files
	rm -rf FreeKiosk.xcodeproj FreeKiosk/Info.plist DerivedData build
