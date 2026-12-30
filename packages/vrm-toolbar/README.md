# VRM Toolbar

Shows values from your Victron VRM installation on your bar. Click the widget for the list.

The widget needs the free, open source [VRM Toolbar](https://github.com/svenwal/VRM-Toolbar) app
(0.5.0 or later, Apple silicon, macOS 14 or later), an independent project that isn't affiliated with
Victron Energy.

1. Install [VRM Toolbar](https://github.com/svenwal/VRM-Toolbar/releases/latest) and sign in.
2. On its **Displays** page, set each value you want to **Show in › StableBar**.

The widget stays hidden while the app isn't running or no value is set to StableBar.

## How it works

The app writes the widget's JSON to `~/Library/Application Support/VRM Toolbar/stablebar.json` and posts
the `world.walther.vrm-toolbar.update` distributed notification. `vrm.sh` reads that file and passes on only
its display strings, never a command. It makes no network requests and never sees your VRM access token.
