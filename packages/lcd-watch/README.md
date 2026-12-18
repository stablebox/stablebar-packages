# LCD Watch

A digital watch on your bar. Light mode is a gray-green LCD in a dark brushed
steel bezel; dark mode lights the screen up in blue-green inside a black resin
case. App icons take the segment color.

Text is set in DIN Alternate, which ships with macOS.

## Watch face clock

The preview shows a clock with the **Time** presentation role, which gives it
larger digits in a thicker bezel. To get it, select the clock in **Settings →
Widgets**, open **More** and set **Presentation role → Time**. In JSON, add
`"role": "time"` to the clock widget. Without the role, the clock looks like the
other keys.
