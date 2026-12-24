# o-o
*looky-looky*

[**Live demo**](https://jahala.github.io/o-o/example/index.o-o.html)

Each `.o-o.html` file is a self-updating living document — open it in a browser to read, run it with `bash` to update.

```
open  article.o-o.html   # read it
bash  article.o-o.html   # update it
```

No build step, no server, no database. The file *is* the app.

Every `.o-o.html` is a polyglot: valid HTML *and* valid bash. The browser renders a formatted article with contents, citations and embedded images. Bash starts the program inside the file, which sends an LLM research agent to the web, checks what it brings back, and saves the new version.

## Quick Start

```bash
# Update an existing document
bash example/anthropic-leadership.o-o.html

# Create a new living document
bash example/index.o-o.html --new "SpaceX Starship / Development progress and mission timeline"

# Update all stale documents
bash example/index.o-o.html --update-all
```

## How It Works

```
┌──────────────────────────────────────────┐
│  </./dev/null  : << 'OO_HTML'  >         │  ← a comment to the browser,
├──────────────────────────────────────────┤    skipped text to bash
│  HTML page: styles, script, article      │  ← the browser shows this
│  JSON: meta, contract, sources,          │  ← the program reads this
│        changelog                         │
├── <!--  OO_HTML ─────────────────────────┤
│  exec perl -x "$0" "$@"                  │  ← bash runs this
│  The program: update, index, sync        │    (a comment to the browser)
└── --> ───────────────────────────────────┘
```

When you run `bash file.o-o.html`:

1. The program checks whether the document is due. If not, it stops, and nothing is spent.
2. It copies the article, its pictures and its sources to a temporary folder.
3. Claude works in that folder. It can search the web and edit those copies. It has no shell and cannot reach your other files or settings.
4. The program checks the result: required sections, citations, links, no scripts. If something is wrong, the agent gets one chance to fix it.
5. The program embeds new pictures, raises the version, writes the changelog with the cost, and saves the document in one step.

If any step fails, your document stays exactly as it was. The details are in [docs/architecture.md](docs/architecture.md).

## The Update Contract

Each document embeds a JSON contract that controls the agent:

```json
{
  "identity": { "subject": "...", "scope": "...", "audience": "...", "tone": "..." },
  "guidance": ["Extra instructions for this document only (optional)"],
  "research": { "intents": ["..."], "required_sections": ["..."], "source_policy": {...} },
  "budget":   { "max_cost_usd": 3 },
  "images":   { "allow": true, "max_per_article": 8, "max_file_kb": 150, "resize_max_px": 800 }
}
```

Change it from the command line:

```bash
bash document.o-o.html --show                              # See the contract
bash document.o-o.html --set scope "US market analysis"    # Also: subject, audience, tone, budget, update_every_days
bash document.o-o.html --add intent "quarterly earnings"   # Or: --add section "Outlook"
bash document.o-o.html --remove intent "old search"
```

A document is due when `update_every_days` have passed since its last update. Until then, running it costs nothing. Use `--force` to update anyway.

Click **Version** in a document's header to see its contract in the browser.

## Index / Library Manager

`index.o-o.html` manages the documents in its folder. It is a page of cards to browse and a set of commands. To start your own library, copy it to an empty folder and run it.

```bash
bash index.o-o.html                                    # Rebuild index
bash index.o-o.html --new "Topic / extended scope"     # Create new document
bash index.o-o.html --new                              # Create (interactive)
bash index.o-o.html --update-all                       # Update stale documents
bash index.o-o.html --update-all --force               # Force update all
```

## Options

```
bash document.o-o.html [OPTIONS]

  --model NAME    Use a specific model (e.g. opus, sonnet, haiku)
  --agent NAME    Agent to use (default: claude)
  --force         Update even if not due yet
  --sync          Give every document in the folder this file's styles and code
  --help, -h      Show help
```

To add your own styles, put an `oo.css` file in the folder and run `--sync`.

## Requirements

- **bash** and **Perl 5.14+**, both part of macOS and most Linux systems
- **[Claude Code CLI](https://docs.anthropic.com/en/docs/claude-code)** (`claude` command)
- **curl** for pictures, and on Linux **ImageMagick** to shrink large ones

No Python, Node or jq.

## Ideas

- A self-updating competitive intel brief on your main rival
- A sentinel doc that watches for a regulatory ruling and alerts when it drops
- A living product comparison that re-benchmarks every month
- A due diligence file on a company you're evaluating
- A weekly team briefing that writes itself
- A personal wiki that keeps itself current

## On a Schedule

Your own computer can keep a library current with cron or launchd, and open a pull request for you to review. See [docs/scheduling.md](docs/scheduling.md).

## On the Roadmap

- **Diff viewer**: visual side-by-side showing exactly what changed between versions

## Cost

The eight example documents cost **$1.13 to $2.97** each to update with Opus in November 2026. A new document has a budget of $3, which `--set budget` changes. The changelog inside each document records what every update cost.

## Development

The code is in `src/`, and `perl scripts/build.pl` puts it into the documents in `example/`. Run the tests with `prove -j4 t/`; they cost nothing.

## Support

[!["Buy Me A Coffee"](https://www.buymeacoffee.com/assets/img/custom_images/orange_img.png)](https://buymeacoffee.com/jahala)

## License

MIT
