# Kernel Panic

Your bar as a crash screen. Light mode is white text on a bright blue screen;
dark mode is a black console with gray text and a red clock. The focused
workspace is in reverse video, and app icons take the text color.

Text is set in Menlo, which ships with macOS.

## Panic clock

The preview shows a clock with the **Time** presentation role, which gives it a
white box in light mode and a red one in dark mode. To get it, select the clock
in **Settings → Widgets**, open **More** and set **Presentation role → Time**.
In JSON, add `"role": "time"` to the clock widget. Without the role, the clock
looks like the other keys.
