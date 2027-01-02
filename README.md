<div align="center">

# StableBar store

Widgets and themes for [StableBar](https://github.com/stablebox/StableBar), the native macOS bar.<br>
Every package is open source, checked here and published by this repository's CI, not by its author.

[![CI](https://github.com/stablebox/stablebar-packages/actions/workflows/ci.yml/badge.svg)](https://github.com/stablebox/stablebar-packages/actions/workflows/ci.yml)
[![MIT license](https://img.shields.io/badge/license-MIT-blue)](LICENSE)

[**Packages**](#packages) · [Request a package](https://github.com/stablebox/stablebar-packages/issues/new?template=package_request.yml) · [Add your own](CONTRIBUTING.md) · [StableBar guide](https://github.com/stablebox/StableBar/blob/main/docs/packages.md)

</div>

## Get a package

In StableBar, open **Settings → Packages → Store** and select a package. Its page shows the widgets it adds, the settings it asks for and the access it needs. Choose **Add to bar** to install and turn it on. Store themes also appear in **Settings → Theme**, where **Get** installs and selects one.

When a newer version is published, Packages lists it under **Updates available**. StableBar never updates a package by itself. If the new version runs new commands, contacts new hosts or needs new permissions, StableBar lists them and asks first. The old version stays installed, so you can go back to it.

From the command line, `StableBar --install-package weather` installs a package without turning it on.

## Packages

Clock & date, Battery, System monitor, Network and Calendar now ship with StableBar Essentials. [Update StableBar](https://github.com/stablebox/StableBar/releases/latest) to turn existing Store versions into built-in widgets automatically, keeping your settings and placement.

<!-- packages -->
| Preview | Package | Access |
| --- | --- | --- |
| <img src="packages/agent-status/preview.png" width="260" alt=""> | **[Agent status](packages/agent-status)**<br>Shows Claude Code waiting or finishing and Codex finishing. Add Claude's Notification, Stop and UserPromptSubmit hooks and Codex's notify command using this package's README. | Runs commands<br>Needs jq |
| <img src="packages/ai-usage/preview.png" width="260" alt=""> | **[AI usage](packages/ai-usage)**<br>Shows your Claude Code, Codex and Antigravity limits in one widget, with reset countdowns and weekly pace, using the sign-ins those tools already keep and renewing an expired Claude Code sign-in with its CLI when installed. With Antigravity's CLI (agy) 1.5.22 or later installed, agy reports Antigravity's limits and keeps its sign-in current. When Codex keeps its sign-in in the Keychain, Codex's CLI (codex) reports its limits. | Runs commands<br>Contacts api.anthropic.com, platform.claude.com, chatgpt.com, auth.openai.com, aicode.googleapis.com, daily-cloudcode-pa.googleapis.com, oauth2.googleapis.com |
| <img src="packages/amphetamine/preview.png" width="260" alt=""> | **[Amphetamine](packages/amphetamine)**<br>Toggle Amphetamine from the bar, set its timer or keep the Mac awake indefinitely with an inline hover slider, and see the time remaining. | Runs commands<br>Permissions: automation |
|  | **[Catppuccin](packages/catppuccin)**<br>Colors from the Catppuccin palette, Latte in light and Mocha in dark: rounded pills on a solid strip, with a Mauve pill for the focused workspace. | No commands |
| <img src="packages/city-of-angels/preview.png" width="260" alt=""> | **[City of Angels](packages/city-of-angels)**<br>A ribbed white bar in light and black in dark, widgets underlined in purple and gold along the bottom edge, and a red scoreboard clock, in LED digits once Doto is installed and the clock takes the Time role. | No commands |
|  | **[Classic](packages/classic)**<br>StableBar's original look, once called Built-in: each widget on its own floating tile over a clear bar, light or dark, with a blue accent. | No commands |
| <img src="packages/cosmic-ranger/preview.png" width="260" alt=""> | **[Cosmic Ranger](packages/cosmic-ranger)**<br>Raised pearl-white keys in light mode, a mint glow in dark mode and a violet key for clocks with the Time role. | No commands |
| <img src="packages/dev-servers/preview.png" width="260" alt=""> | **[Development servers](packages/dev-servers)**<br>Lists your listening TCP ports and their processes, with actions to open localhost or stop a process. | Runs commands<br>Needs jq |
| <img src="packages/dock-badges/preview.png" width="260" alt=""> | **[Dock badges](packages/dock-badges)**<br>Shows each running app's icon and Dock badge side by side, with a popup showing the total and opening each app. | Runs commands<br>Needs jq |
| <img src="packages/elci/preview.png" width="260" alt=""> | **[Elci](packages/elci)**<br>Shows your Android phone's battery and notifications, rings the phone, controls its music and Do Not Disturb, and sends it files and your clipboard. Needs the Elci app on your Mac and phone, from elci.tolkriv.site. | Runs commands<br>Permissions: automation |
|  | **[Fern](packages/fern)**<br>A floating olive-black strip of pill groups with a pale-lime accent and Material-style tonal states, in dark and light. Set in Rubik, with the system font until it's installed. | No commands |
| <img src="packages/github-notifications/preview.png" width="260" alt=""> | **[GitHub notifications](packages/github-notifications)**<br>Shows your unread GitHub notification count and lists the latest ones, each opening on GitHub. | Runs commands<br>Contacts api.github.com |
|  | **[Gruvbox](packages/gruvbox)**<br>Colors from the Gruvbox palette, set in American Typewriter, with red, orange and yellow 70s stripes along the bottom of the bar and an orange block for the focused workspace. | No commands |
| <img src="packages/homebrew-outdated/preview.png" width="260" alt=""> | **[Homebrew outdated](packages/homebrew-outdated)**<br>Shows how many Homebrew formulae and casks are outdated, and lists them. | Runs commands<br>Needs brew |
| <img src="packages/lcd-watch/preview.png" width="260" alt=""> | **[LCD Watch](packages/lcd-watch)**<br>A digital watch: gray-green LCD keys in a dark brushed steel bezel in light, and a backlit blue-green screen in a black resin case in dark, set in DIN Alternate. | No commands |
|  | **[Léman](packages/leman)**<br>Lake blue-green colors: morning mist in light, night water in dark, with teal for the accent. | No commands |
| <img src="packages/neon-noir-arcade/preview.png" width="260" alt=""> | **[Neon Noir Arcade](packages/neon-noir-arcade)**<br>Neon Noir as arcade buttons: square dark keys standing on solid sodium orange slabs, an orange DIN clock, a cyan underline on the focused workspace's slab and square popups with an orange offset shadow. | No commands |
| <img src="packages/neon-noir-dawn/preview.png" width="260" alt=""> | **[Neon Noir Dawn](packages/neon-noir-dawn)**<br>Neon Noir at sunrise, always light: cream keys and popups, brown ink, and a burnt orange DIN clock and underline. | No commands |
| <img src="packages/neon-noir-holo/preview.png" width="260" alt=""> | **[Neon Noir Holo](packages/neon-noir-holo)**<br>Neon Noir as a hologram: iridescent keys and popups shifting from blue to violet to magenta, ice text, an ice cyan DIN clock and a cyan underline. | No commands |
| <img src="packages/neon-noir/preview.png" width="260" alt=""> | **[Neon Noir](packages/neon-noir)**<br>A rainy city at night: dark key caps of one height floating over the wallpaper, one per widget, with pale steel blue text, a neon red DIN clock, a red underline in the focused workspace's key and borderless popups. | No commands |
|  | **[Nord](packages/nord)**<br>Colors from the Nord palette, Snow Storm in light and Polar Night in dark: a slim strip set in Avenir Next, with a short frost dash under the focused workspace. | No commands |
|  | **[Notch](packages/notch)**<br>A pure black bar in both appearances that blends into the MacBook notch, with a cyan accent. | No commands |
| <img src="packages/now-playing/preview.png" width="260" alt=""> | **[Now playing](packages/now-playing)**<br>Shows what plays in Control Center's Now Playing, from Music and Spotify to a video in a browser, with its artwork, as a compact strip with bouncing bars or a player with elapsed time, play/pause and a progress line, and a popup with the timeline, play/pause, and the previous, next and 15-second skips the app offers. | No commands |
| <img src="packages/openvpn-connect/preview.png" width="260" alt=""> | **[OpenVPN Connect](packages/openvpn-connect)**<br>Shows whether OpenVPN Connect is connected with its own icon, or the VPN's speeds. Click it to connect or disconnect each profile, follow the connected one's traffic, or open OpenVPN Connect. | Runs commands<br>Needs jq |
|  | **[Phosphor](packages/phosphor)**<br>An amber CRT terminal: glowing Monaco on black in dark, brown ink on printout paper in light, with the focused workspace in reverse video. | No commands |
| <img src="packages/pocket-4-shades/preview.png" width="260" alt=""> | **[Pocket 4-Shades](packages/pocket-4-shades)**<br>Four shades of olive green from early handheld screens: square pixel keys with a hard offset shadow, set in Silom, pale in light and dark in dark. | No commands |
| <img src="packages/proton-vpn/preview.png" width="260" alt=""> | **[Proton VPN](packages/proton-vpn)**<br>Shows whether Proton VPN is connected, connecting or disconnected. Click it to open Proton VPN's menu and connect or disconnect. | Runs commands<br>Permissions: accessibility |
| <img src="packages/quick-ask/preview.png" width="260" alt=""> | **[Quick ask](packages/quick-ask)**<br>Ask Claude Code or Codex from the bar in a quick chat. Choose the model and effort, follow up, copy or retry an answer, and drag the chat anywhere to keep it on screen. Needs claude or codex signed in. | Runs commands<br>Needs jq<br>Contacts api.anthropic.com, chatgpt.com, api.openai.com |
| <img src="packages/status-ring/preview.png" width="260" alt=""> | **[Status ring](packages/status-ring)**<br>Shows the battery, network and volume in one ring open at the bottom, after the design of DuoBar (github.com/Mikeli7666/DuoBar). Its popup has cards for Wi-Fi and network speed, the volume and output device, the battery with your Bluetooth devices' charge, and a System card with CPU, memory and the apps using the most. | No commands<br>Permissions: location |
| <img src="packages/synthwave-sunset/preview.png" width="260" alt=""> | **[Synthwave Sunset](packages/synthwave-sunset)**<br>An 80s night drive: neon pink keys glowing on a violet horizon, an orange-to-magenta focused workspace and a sunset clock, set in Futura. Dawn pastels in light. | No commands |
| <img src="packages/tailscale/preview.png" width="260" alt=""> | **[Tailscale](packages/tailscale)**<br>Shows whether your Tailscale VPN is connected, with your Tailscale IP in its tooltip. Click it to connect or disconnect, pick an exit node, copy a device's IP, change settings, switch accounts or open Tailscale's menu. | Runs commands<br>Permissions: accessibility |
| <img src="packages/tunnelblick/preview.png" width="260" alt=""> | **[Tunnelblick](packages/tunnelblick)**<br>Shows whether Tunnelblick is connected, connecting or disconnected. Click it to connect or disconnect each VPN, or open Tunnelblick's menu. | Runs commands<br>Permissions: automation, accessibility |
| <img src="packages/weather/preview.png" width="260" alt=""> | **[Weather](packages/weather)**<br>Shows the current temperature and conditions from wttr.in, with feels-like, humidity, wind and today's high and low. | Runs commands<br>Contacts wttr.in |
| <img src="packages/workstation/preview.png" width="260" alt=""> | **[Workstation](packages/workstation)**<br>A 90s workstation desktop: beveled gray keys on a teal strip, a navy focused workspace and a sunken clock, set in Tahoma. Graphite in dark. | No commands |
<!-- /packages -->

Previews show sample data. On your bar, a package takes the look of your theme.

## What a package can do

| Kind | What it can do | Who checks it |
| --- | --- | --- |
| Theme | Sets colors, fonts and styles. Runs no commands. | CI |
| Widgets | Uses StableBar's built-in widgets, popups and system data. Runs no commands; StableBar refuses one that tries. | CI |
| Commands | Runs scripts as you, so it can do anything you can. | CI, then a maintainer reads every script and command, for every version |

The Access column lists what each package declares: the command-line tools it needs, the macOS permissions it uses and the hosts it contacts. StableBar shows these before you add a package but doesn't enforce them. For a package that runs commands, a maintainer checks them against the code before it is published.

## How packages reach your Mac

When a pull request merges, CI publishes the `store` release of this repository: an `index.json` listing each package's current version, and one archive for every version ever published. StableBar downloads the index and an archive over HTTPS, checks the archive against the SHA-256 in the index, and reviews it with the same code that reviews a local folder. Each version in the index links the commit it was built from.

A published version never changes and its archive is never deleted. A version you installed stays on your Mac until you remove it, so a configuration that pins it keeps working.

## Report a problem

- A package doesn't work: [report a package bug](https://github.com/stablebox/stablebar-packages/issues/new?template=package_bug.yml).
- A package does something it doesn't declare, or puts your data at risk: report it privately, as described in [SECURITY.md](.github/SECURITY.md).
- StableBar itself: [StableBar's issues](https://github.com/stablebox/StableBar/issues).

## Add a package

Packages come in through pull requests. [CONTRIBUTING.md](CONTRIBUTING.md) covers the package folder, the rules CI checks, testing on your Mac and the review.

## License

[MIT](LICENSE)
