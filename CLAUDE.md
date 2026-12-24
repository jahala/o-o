# o-o

Self-updating documents: each `.o-o.html` file is a web page, a bash script and its own updater. How it works, and why: `docs/architecture.md`.

## Working here

- Change code in `src/`, never inside `example/*.o-o.html`. Then run `perl scripts/build.pl` to put it in every example.
- Merging to `main` publishes `example/` on GitHub Pages.
- **Running an article costs money.** `bash example/x.o-o.html` starts a real research agent, up to its budget, whenever it is past its `update_every_days`. To try something, use the tests: they put a free stand-in, `t/bin/claude`, first on the `PATH`.
- The program may use only core Perl 5.14+ modules, `curl`, and `sips` or ImageMagick. The browser side has no dependencies.

## Rules, and what holds them

| Rule | Held by |
|---|---|
| Examples match `src/` and pass the update checks | `t/examples.t` |
| Text from the web never runs as code | `t/document.t`, `t/article.t`, `t/browser.t` |
| A failed update leaves the document untouched | `t/update.t` |
| Only `OO::Document::write_file` saves a document | review |
| GitHub Actions only test this code: no timers, agents or secrets | `t/repository.t` |

## Tests

| When | Command |
|---|---|
| While working | `prove t/<the file you touch>.t` |
| Before a pull request | `prove -j4 t/` (about 20 seconds of processor time) |

CI runs the same on each pull request and on `main`. The browser test needs Chrome. `t/repository.t` also checks that the real `claude` knows every option the program uses, where it is installed. A change to the prompt or the agent options needs one real run on a throwaway document with a small budget.
