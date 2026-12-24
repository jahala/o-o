# Updating documents on a schedule

A document updates itself when you run it. To make that happen without you, let your own computer run one script on a timer:

```bash
/path/to/o-o/scripts/scheduled-update.sh
```

It updates every stale document in `example/` and rebuilds the index. Documents that are not due cost nothing, so run it as often as your shortest `update_every_days`.

## Settings

Set these as environment variables.

| Variable | Meaning | Default |
|---|---|---|
| `OO_DOCS_DIR` | Folder with the documents and `index.o-o.html` | `example/` |
| `OO_TARGET` | One document, instead of every stale one | every stale one |
| `OO_MODEL` | Model to use | your Claude default |
| `OO_LOG` | Log file (keeps its last 5000 lines) | `~/.o-o/update.log` |
| `OO_ENV_FILE` | File that exports `ANTHROPIC_API_KEY`, if you use a key instead of `claude login`. Run `chmod 600` on it | `~/.o-o/env` |
| `OO_PATH` | `PATH` for the run | the usual places for `claude` and Homebrew |

The most a run can cost is the sum of the budgets of the documents that are due.

## macOS: launchd

Save this as `~/Library/LaunchAgents/com.o-o.update.plist`, with your own path:

```xml
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>Label</key>            <string>com.o-o.update</string>
  <key>ProgramArguments</key> <array><string>/path/to/o-o/scripts/scheduled-update.sh</string></array>
  <key>StartCalendarInterval</key>
  <dict>
    <key>Weekday</key> <integer>1</integer>
    <key>Hour</key>    <integer>6</integer>
    <key>Minute</key>  <integer>0</integer>
  </dict>
</dict>
</plist>
```

Then run `launchctl load ~/Library/LaunchAgents/com.o-o.update.plist`. A run missed during sleep starts when the Mac wakes.

## Linux: cron

```cron
0 6 * * 1 /path/to/o-o/scripts/scheduled-update.sh
```

## Reviewing updates before they are published

With `--pr`, the script also commits the changed documents to a new branch, pushes it, and opens a pull request. It needs `git`, a logged-in `gh`, and a clone that is used for nothing else, because it switches branches. If one document fails, the others are still published for review, and the script reports the failure.

## Why not GitHub Actions?

GitHub's [terms for Actions](https://docs.github.com/en/site-policy/github-terms/github-terms-for-additional-products-and-features#actions) say: "You may only access and use GitHub Actions to develop and test your application(s)." An agent that researches and writes articles is neither, on GitHub's machines or on your own runner. Accounts have been suspended for use outside those terms. This repository uses Actions only to run its tests.
