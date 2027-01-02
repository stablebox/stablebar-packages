# Ripple Dock

Keep the app strip centered on a full-width top bar. The second widget is an ellipsis menu for managing pins. Place it on the right. Leave the system Dock enabled or hidden as you prefer.

## First launch

Install Apple’s Command Line Tools for Xcode or Xcode before adding this package. The first launch compiles the included Swift source locally and may take half a minute. No prebuilt helper is shipped. Later launches reuse the build until the source or build script changes.

## Using the strip

- Click an icon to launch or focus its app. Click the front app again to hide it, or choose **Keep active**.
- Move the pointer over an icon to enlarge it and its neighbors downwards. Choose **Off** or 23–60 pt. Icons are 22 pt at rest.
- For magnification, keep Ripple Dock as the only center widget. The overlay estimates the strip’s position from the bar and icon widths. Turn magnification off for other layouts.
- Right-click the strip or click the ellipsis to pin running apps, unpin them, and reorder pins with the arrows. To pin a new app, open it first.
- Dim icons are closed. A longer teal mark identifies the front app. A short mark means running, and a smaller mark means hidden.
- On narrow screens, the strip keeps the active app visible. The menu shows all apps and counts overflow.

## Access

The provider watches local app and screen changes. It reads the bundled defaults until you first change the pins, then stores your choices in StableBar’s per-configuration state directory. It uses that directory for its compiled helper as well.

The helper launches apps with macOS Open and hides them with AppKit. If hiding fails, it can use an existing Accessibility grant to hide the selected app. It never asks for that grant. No network service or separate login item is needed.
