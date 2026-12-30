#!/bin/sh
# Prints what VRM Toolbar last wrote; hides the widget while the app isn't running.
file="$HOME/Library/Application Support/VRM Toolbar/stablebar.json"
if pgrep -xq VRMToolbar && [ -f "$file" ]; then
  cat "$file"
else
  echo '{"text":"","hidden":true}'
fi
