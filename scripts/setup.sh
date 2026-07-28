#!/usr/bin/env bash
# One-time local setup for StateOfMind contributors.
# Run: bash scripts/setup.sh
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "$0")/.." && pwd)"

echo "→ Pointing git hooks at .githooks…"
git -C "$REPO_ROOT" config core.hooksPath .githooks
chmod +x "$REPO_ROOT/.githooks/pre-commit"
echo "✓ Pre-commit hook installed."

if ! command -v swiftformat &>/dev/null; then
  echo ""
  echo "→ SwiftFormat not found — installing via Homebrew…"
  brew install swiftformat
  echo "✓ SwiftFormat installed."
else
  echo "✓ SwiftFormat already present ($(swiftformat --version))."
fi

echo ""
echo "All set. SwiftFormat will run automatically on every commit."
