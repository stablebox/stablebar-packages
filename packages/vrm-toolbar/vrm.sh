#!/bin/sh
# Shows what VRM Toolbar last wrote; hides the widget while the app isn't running.
# The file is rebuilt from display strings only, so nothing in it can become a command.
file="$HOME/Library/Application Support/VRM Toolbar/stablebar.json"
hidden='{"text":"","hidden":true}'
if pgrep -xq VRMToolbar && [ -f "$file" ]; then
  osascript -l JavaScript - "$file" <<'JS' || echo "$hidden"
function run(argv) {
  ObjC.import("Foundation")
  const text = $.NSString.stringWithContentsOfFileEncodingError(argv[0], $.NSUTF8StringEncoding, null)
  const data = JSON.parse(ObjC.unwrap(text))
  const out = { text: String(data.text || ""), hidden: data.hidden === true }
  for (const key of ["icon", "tooltip", "state"]) {
    if (typeof data[key] === "string") out[key] = data[key]
  }
  // Rows with a command are dropped: the package's own button opens the app.
  out.menu = (Array.isArray(data.menu) ? data.menu : [])
    .filter(row => row && !row.onClick)
    .map(row => ({ title: String(row.title || ""), detail: String(row.detail || "") }))
  return JSON.stringify(out)
}
JS
else
  echo "$hidden"
fi
