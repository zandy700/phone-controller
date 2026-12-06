#!/bin/bash
# Phone Controller helper for Mac. Double-click this file to start it.
cd "$(dirname "$0")" || exit 1
if ! command -v python3 >/dev/null 2>&1; then
  echo "Python 3 isn't installed. macOS will offer to install it (Command Line Tools)."
  echo "After it finishes, double-click start-mac.command again."
  xcode-select --install 2>/dev/null
  read -n 1 -s -r -p "Press any key to close."
  exit 1
fi
python3 server.py "$@"
echo
read -n 1 -s -r -p "Helper stopped. Press any key to close."
