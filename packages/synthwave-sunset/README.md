# Synthwave Sunset

An 80s night drive. In dark mode, the strip fades from night to a magenta
horizon, and each key glows neon pink. The focused workspace runs from orange to
magenta. Light mode is the same drive at dawn, in pastels. Hovering turns a
key's glow cyan.

Text is set in Futura, which ships with macOS.

## Sunset clock

The preview shows a clock with the **Time** presentation role, which gives it a
key that fades from orange to magenta to violet. To get it, select the clock in
**Settings → Widgets**, open **More** and set **Presentation role → Time**. In
JSON, add `"role": "time"` to the clock widget. Without the role, the clock
looks like the other keys.
