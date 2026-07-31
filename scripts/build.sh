#!/usr/bin/env bash
set -euo pipefail

PROJECT="StateOfMind.xcodeproj"
SCHEME="StateOfMind"
BUILD_DIR="${BUILD_DIR:-build}"
CONFIGURATION="${CONFIGURATION:-Release}"

APP_PATH="$BUILD_DIR/Build/Products/$CONFIGURATION/StateOfMind.app"

usage() {
  echo "Usage: $0 [build|run|test|clean]"
  echo "  build   Build the app (default)"
  echo "  run     Build and launch"
  echo "  test    Run unit tests"
  echo "  clean   Remove build artifacts"
  exit 1
}

CMD="${1:-build}"

xcpretty_pipe() {
  if command -v xcpretty &>/dev/null; then
    xcpretty
  else
    cat
  fi
}

case "$CMD" in
  build)
    echo "Building $SCHEME ($CONFIGURATION)..."
    xcodebuild build \
      -project "$PROJECT" \
      -scheme "$SCHEME" \
      -destination "platform=macOS" \
      -configuration "$CONFIGURATION" \
      -derivedDataPath "$BUILD_DIR" \
      CODE_SIGNING_ALLOWED=NO | xcpretty_pipe
    echo "Built: $APP_PATH"
    ;;
  run)
    "$0" build
    echo "Launching StateOfMind..."
    open "$APP_PATH"
    ;;
  test)
    echo "Running unit tests..."
    xcodebuild test \
      -project "$PROJECT" \
      -scheme "$SCHEME" \
      -destination "platform=macOS" \
      -only-testing:StateOfMindTests \
      CODE_SIGNING_ALLOWED=NO | xcpretty_pipe
    ;;
  clean)
    echo "Cleaning..."
    rm -rf "$BUILD_DIR"
    xcodebuild clean -project "$PROJECT" -scheme "$SCHEME"
    ;;
  *)
    usage
    ;;
esac
