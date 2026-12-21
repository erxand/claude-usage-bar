# How it works

## Where the numbers come from

1. **`claude -p "/usage"`**, every 5 minutes unless you change it. It uses no tokens and works with no session open.
   Claude Code does its own sign-in, so the app never sees your credentials.
2. **Claude Code's status line** (optional), which has fresh numbers after each reply in a session.

The text that `/usage` prints is not a documented format, so a Claude Code update could change it. If the app can't
get new numbers, it says why in the dropdown, dims the old ones and adds a clock symbol. It doesn't show old numbers
as current.

## Add the status line numbers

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

## Fix problems

**The menu bar item is missing.** A menu bar manager such as Hidden Bar can hide new items. Show the hidden items, then
hold Cmd and drag this one to where you want it. You can also open the app again to get its settings window.

**The numbers are old or missing.** Click the menu bar item to read why. To see what the app can read:

```sh
"/Applications/Claude Usage Bar.app/Contents/MacOS/ClaudeUsageBar" --print-usage
```

## Uninstall

Turn off "Open at login" in the app settings, quit the app, then delete `/Applications/Claude Usage Bar.app` and
`~/.claude-usage-bar`. If you added the status line script, remove it too.
