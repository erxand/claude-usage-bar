# Contributing

```sh
scripts/test.sh                                         # unit tests
scripts/build-app.sh                                    # build/Claude Usage Bar.app
swift run ClaudeUsageBar --snapshots /tmp/snapshots     # draw the app in different states, to check its looks
swift run ClaudeUsageBar --doc-images docs              # redraw the pictures in the README and docs
swift scripts/make-icon.swift                           # redraw the app icon
```

`Sources/UsageCore` holds everything that needs no screen: reading and merging the numbers, settings, and wording.
`Sources/ClaudeUsageBar` is the app.

All pictures use invented numbers. The menu bar item, dropdown and settings page in them are drawn by the app's own
code; the desktop and window frame around them are simulated.
