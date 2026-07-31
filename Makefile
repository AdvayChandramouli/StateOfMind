# Variables — override at call site, e.g. make build CONFIGURATION=Debug
PROJECT       = StateOfMind.xcodeproj
SCHEME        = StateOfMind
DEST          = platform=macOS
BUILD_DIR     = build
CONFIGURATION = Release

APP_PATH      = $(BUILD_DIR)/Build/Products/$(CONFIGURATION)/StateOfMind.app

.PHONY: build run test clean fmt fmt-check

build:
	xcodebuild build \
	  -project $(PROJECT) \
	  -scheme $(SCHEME) \
	  -destination "$(DEST)" \
	  -configuration $(CONFIGURATION) \
	  -derivedDataPath $(BUILD_DIR) \
	  CODE_SIGNING_ALLOWED=NO \
	  | xcpretty || cat

run: build
	open "$(APP_PATH)"

test:
	xcodebuild test \
	  -project $(PROJECT) \
	  -scheme $(SCHEME) \
	  -destination "$(DEST)" \
	  -only-testing:StateOfMindTests \
	  CODE_SIGNING_ALLOWED=NO \
	  | xcpretty || cat

clean:
	rm -rf $(BUILD_DIR)
	xcodebuild clean -project $(PROJECT) -scheme $(SCHEME)

fmt:
	swiftformat .

fmt-check:
	swiftformat --lint .
