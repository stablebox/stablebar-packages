#!/bin/sh
# Prints the widget's JSON from Elci's AppleScript status.
exec osascript -l JavaScript "$PACKAGE_DIR/scripts/status.js"
