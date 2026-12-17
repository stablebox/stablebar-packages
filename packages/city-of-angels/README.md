# City of Angels

Purple and gold on a white jersey for the day, and on a black one at night. The bar is ribbed like jersey mesh, every widget is underlined in purple and gold along its bottom edge, and the clock turns into an arena scoreboard.

![City of Angels in the light appearance](bar-light.png)
![City of Angels in the dark appearance](bar-dark.png)

- **Bar:** ribbed like jersey mesh, white in the light appearance and black in the dark one, 40 points tall.
- **Widgets:** no tile, text straight on the bar, a purple and gold double underline along the bar's bottom edge. Hovering tints the widget.
- **Workspaces:** the focused workspace in purple (gold in the dark appearance).
- **Clock:** every clock becomes a scoreboard as soon as you choose the theme: a black panel with red
  digits. Steps 1 and 2 turn the digits into LEDs.
- **Popups:** white or near black, with a purple (gold in the dark appearance) border. Popups use the system font.

The theme alone gives the bar, the underlines and the scoreboard panel. The screenshots add four
steps: the font, then three settings of your own widgets. A theme can style widgets but can't change
their content or their role, so these steps are yours to take. The theme's **Settings** tab in the
Store repeats steps 1 and 2.

## 1. Font

The LED digits are set in [Doto](https://fonts.google.com/specimen/Doto), a free dot-matrix font
(SIL Open Font License). Install it with `brew install --cask font-doto` or from Google Fonts. Until
it's installed, the scoreboard uses the system font. To keep the system font on purpose, set
**Scoreboard font** to `system` in the theme's **Settings** tab.

## 2. LED digits

In **Settings → Widgets**, select your clock and choose **More → Role → Time**. The date and time
take the LED font, 20 points, with a soft red glow.

## 3. Amber date and red time

For the date in amber and the time in red, each with a soft LED glow, as in the screenshots, run:

```sh
StableBar --set clock '{
  "role": "time",
  "format": "dd.MM  HH:mm",
  "layout": {
    "type": "row",
    "children": [
      {
        "type": "field",
        "field": "date",
        "style": {
          "foreground": "#ffb81c",
          "fontName": "Doto",
          "fontSize": 15,
          "fontWeight": "bold",
          "shadowFrom": "content",
          "shadowColor": "#ffb81cd9",
          "shadowRadius": 3,
          "shadowOffsetX": 0,
          "shadowOffsetY": 0
        }
      },
      {
        "type": "field",
        "field": "time",
        "style": {
          "foreground": "#ff3b2f",
          "fontName": "Doto",
          "fontSize": 20,
          "fontWeight": "bold",
          "shadowFrom": "content",
          "shadowColor": "#ff3b2fd9",
          "shadowRadius": 3,
          "shadowOffsetX": 0,
          "shadowOffsetY": 0
        }
      }
    ]
  }
}' --persist
```

`clock` is the ID of the clock in the starter bar. If yours has another ID, find it in
**Settings → Widgets → More → Edit as JSON…** or with `StableBar --query`, and use it instead.

The format `dd.MM  HH:mm` (such as `22.10  09:41`) keeps the scoreboard to digits: it reads the same
in every language, keeps its width as the minutes change, and stays on the LED font's strengths.
Change `format` to any DateFormatter pattern if you prefer, such as `EEE d MMM  HH:mm`.

## 4. Basketball

To replace the Apple logo with a basketball, select the Apple menu in **Settings → Widgets** and
type `basketball.fill` in **Symbol** under **Icon**: a one-color basketball in the text color. For
the color emoji of the screenshots, run:

```sh
StableBar --set apple '{"layout":{"type":"text","text":"🏀","style":{"fontSize":16}},"style":{"background":"#00000000"}}' --persist
```

## Workspaces

The workspaces widget is underlined as a whole, like every widget. To keep the underline off it,
replace `spaces` with your workspaces widget's ID and run:

```sh
StableBar --set spaces '{"style":{"background":"#00000000"}}' --persist
```

## Other themes

Steps 2 to 4, and the workspaces setting, change your widgets, not the theme, so they stay when you choose another theme: the
clock keeps its role, which the other theme styles in its own way, and the amber date keeps its
color. To undo them, remove `role`, `format` and `layout` from the clock, and `layout` from the
Apple menu, in **Settings → Widgets → More → Edit as JSON…**.
