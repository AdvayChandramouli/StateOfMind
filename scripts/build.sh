#!/usr/bin/env bash
set -euo pipefail

PROJECT="StateOfMind.xcodeproj"
SCHEME="StateOfMind"
BUILD_DIR="${BUILD_DIR:-build}"
CONFIGURATION="${CONFIGURATION:-Release}"

APP_PATH="$BUILD_DIR/Build/Products/$CONFIGURATION/StateOfMind.app"

usage() {
  echo "Usage: $0 [build|run|seed|test|clean]"
  echo "  build   Build the app (default)"
  echo "  run     Build and launch"
  echo "  seed    Build, relaunch, and replace demo journal rows"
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
  seed)
    "$0" build
    echo "Quitting StateOfMind if it is open..."
    osascript -e 'tell application "StateOfMind" to quit' >/dev/null 2>&1 || true
    pkill -x StateOfMind >/dev/null 2>&1 || true
    sleep 0.4
    echo "Seeding ten days of demo journal entries..."
    open "$APP_PATH" --args --seed-demo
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
