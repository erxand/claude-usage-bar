# Claude Usage Bar

A Mac menu bar app that shows how much of your Claude plan you have used, in the 5-hour window and in the week.
You choose what it shows and how it looks.

![The default menu bar item](docs/menubar-default-dark.png)

It never asks for a token, password or cookie. It asks the Claude Code you already have installed, which does its own
sign-in.

<img src="docs/popover.png" width="300" alt="The details that open when you click the menu bar item">

## Install

You need macOS 14 or later, [Claude Code](https://code.claude.com/docs) signed in with a Claude subscription, and
Apple's Command Line Tools with Swift 6 (`xcode-select --install`).

```sh
git clone https://github.com/erxand/claude-usage-bar.git
cd claude-usage-bar
scripts/build-app.sh --install
```

This builds the app on your Mac, puts it in `/Applications` and opens it. Click the menu bar item for details,
right-click it for the menu.

**You don't see it?** A menu bar manager such as Hidden Bar can hide new items. Show the hidden items, then hold Cmd
and drag this one to where you want it. You can also open the app again to get its settings window.

## Settings

The layout follows the settings of [Stats](https://github.com/exelban/stats). The sidebar has a page for each limit:
5-hour, weekly, and any model with its own weekly limit. On a page, turn the limit on or off and click the widgets you
want. Drag the ones in use to reorder them, and drag the limits in the sidebar to reorder those.

![The settings page of the 5-hour limit](docs/settings.png)

| Widget | Shows |
| --- | --- |
| Label | The name of the limit, in your own words |
| Percent, usage bar, usage ring | How much you have used, or have left |
| Time left, time bar, time ring | How long until the limit resets: `3h 4m`, `3:04`, `3h` or a percentage |
| Reset time | The clock time of the reset |
| Pace | Usage compared with an even spend. Above `1.0×`, you run out before the reset |

Each widget in use has its own options below, such as color and format. Its color can change with usage: open **Color
ranges** to choose where each color starts, split a range to add another color, or use the same colors for every widget.

The gear at the bottom of the sidebar has the settings for the whole app: text size, spacing, how often to check, and
opening at login.

![A menu bar item with more widgets](docs/menubar-showcase-dark.png)

Changes apply at once. They are saved in `~/.claude-usage-bar/settings.json`, which you can also edit by hand while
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

## Where the numbers come from

1. **`claude -p "/usage"`**, every 5 minutes unless you change it. It uses no tokens and works with no session open.
2. **Claude Code's status line** (optional), which has fresh numbers after each reply in a session.

The text that `/usage` prints is not a documented format, so a Claude Code update could change it. If the app can't
get new numbers, it says why in the popover, dims the old ones and adds a clock symbol. It doesn't show old numbers
as current.

To see what the app can read:

```sh
"/Applications/Claude Usage Bar.app/Contents/MacOS/ClaudeUsageBar" --print-usage
```

### Add the status line numbers

This needs `jq`. Put this in your [status line script](https://code.claude.com/docs/en/statusline), after the line that
reads the input. Here that line is `input=$(cat)`.

```bash
save_usage() {
  local file="$HOME/.claude-usage-bar/statusline.json" usage
  [ -d "${file%/*}" ] || return
  usage=$(jq -ce 'select(.rate_limits) | {session_id, rate_limits, recorded_at: now}' <<<"$input") || return
  printf '%s\n' "$usage" >"$file.tmp" && mv -f "$file.tmp" "$file"
}
save_usage >/dev/null 2>&1 &
```

## Develop

```sh
scripts/test.sh                                         # unit tests
scripts/build-app.sh                                    # build/Claude Usage Bar.app
swift run ClaudeUsageBar --snapshots /tmp/snapshots     # draw the app with invented numbers into PNG files
swift scripts/make-icon.swift                           # redraw the app icon
```

`Sources/UsageCore` holds everything that needs no screen: reading and merging the numbers, settings, and wording.
`Sources/ClaudeUsageBar` is the app.

## Uninstall

Turn off "Open at login" in Settings, quit the app, then delete `/Applications/Claude Usage Bar.app` and
`~/.claude-usage-bar`.

## About

This is an unofficial tool. It is not made or supported by Anthropic. MIT license.
