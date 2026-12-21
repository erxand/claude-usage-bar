# Claude Usage Bar

See how much of your Claude plan is left, right in the Mac menu bar.

<img src="docs/hero.png" width="640" alt="The menu bar item with the 5-hour and weekly limits, and the dropdown with the details">

- **Know before you hit a limit.** Your 5-hour and weekly usage, the time until each resets, and whether you are on
  pace to run out.
- **Nothing to hand over.** It never asks for a token, password or cookie. It asks the Claude Code you already have.
- **Free to run.** Checking your usage costs no tokens.
- **Yours to arrange.** Pick rings, bars, numbers and colors by clicking and dragging. No config file needed.

<img src="docs/looks.png" width="309" alt="Four ways to set up the menu bar item: numbers, rings, bars, and a mix">

## Quick start

You need macOS 14 or later, [Claude Code](https://code.claude.com/docs) signed in with a Claude subscription, and
Apple's Command Line Tools with Swift 6 (`xcode-select --install`).

```sh
git clone https://github.com/erxand/claude-usage-bar.git
cd claude-usage-bar
scripts/build-app.sh --install
```

This builds the app on your Mac, puts it in `/Applications` and opens it. Click the menu bar item for details, and the
gear in the dropdown for settings.

Can't see it? A menu bar manager such as Hidden Bar may be hiding it. See [Fix problems](docs/how-it-works.md#fix-problems).

## More

- [Settings](docs/settings.md): every widget, color ranges, and the settings file
- [How it works](docs/how-it-works.md): where the numbers come from, live updates, fixing problems, uninstalling
- [Contributing](CONTRIBUTING.md): build, test and draw the pictures

This is an unofficial tool. It is not made or supported by Anthropic. [MIT license](LICENSE).
