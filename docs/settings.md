# Settings

Click the menu bar item, then the gear. The layout follows the settings of [Stats](https://github.com/exelban/stats).

<img src="settings.png" width="780" alt="The settings page of the 5-hour limit">

The sidebar has a page for each limit: 5-hour, weekly, and any model with its own weekly limit. On a page:

- Turn the limit on or off.
- Click a widget to add or remove it.
- Drag the widgets in use to reorder them. Drag the limits in the sidebar to reorder those.

The gear at the bottom of the sidebar has the settings for the whole app: text size, spacing, how often to check, and
opening at login.

## Widgets

| Widget | Shows |
| --- | --- |
| Label | The name of the limit, in your own words |
| Percent, usage bar, usage ring | How much you have used, or have left |
| Time left, time bar, time ring | How long until the limit resets: `3h 4m`, `3:04`, `3h` or a percentage |
| Reset time | The clock time of the reset |
| Pace | Usage compared with an even spend. Above `1.0×`, you run out before the reset |

Each widget in use has its own options further down the page, such as color and format.

## Color ranges

A widget's color can change with usage. Open **Color ranges** under the widget to choose where each color starts.
**+** splits a range to add another color, and **−** removes one. **Apply to all** gives every widget the same colors.

## The settings file

Changes apply at once and are saved in `~/.claude-usage-bar/settings.json`. You can also edit that file by hand while
the app runs. Leave out anything you don't want to change from the default:

```json
{
  "refreshMinutes": 3,
  "limits": [
    { "window": "fiveHour", "widgets": [
      { "kind": "ring", "colorRanges": [{ "from": 0, "color": "#FFFFFF" }, { "from": 80, "color": "#FF453A" }] },
      { "kind": "timeLeft", "timeFormat": "colon" }
    ] },
    { "window": "weekly", "label": "week", "widgets": [{ "kind": "label" }, { "kind": "pace" }] }
  ]
}
```
