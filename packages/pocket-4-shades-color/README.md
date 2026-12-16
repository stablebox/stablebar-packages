# Pocket 4-Shades Color

The color sequel to Pocket 4-Shades. The strip is the console's shell: berry red
in light mode and translucent purple in dark mode. Widgets sit on screen keys
with a dark outline and a hard shadow, and each element takes its own color: red
for the focused workspace, green for hover and visible workspaces, blue for the
clock. App icons keep their colors.

Text is set in Silom, which ships with macOS.

## Blue clock

The preview shows a clock with the **Time** presentation role, which gives it a
blue key with cream digits. To get it, select the clock in **Settings →
Widgets**, open **More** and set **Presentation role → Time**. In JSON, add
`"role": "time"` to the clock widget. Without the role, the clock looks like the
other keys.
