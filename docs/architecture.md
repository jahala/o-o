# How o-o works

A living document is one file that is a web page, a bash script and the program that updates it. The file needs no server, database or installation.

## Principles

1. **The file is the app.** A document works alone, anywhere, with bash, Perl and Claude Code.
2. **One writer.** Only `OO::Document::write_file` saves a document. It builds the whole file from its parts and swaps it in at once, so a document is never half written.
3. **The agent proposes, the program decides.** The agent never touches the document. It works on copies in a temporary folder, and the program saves the result only if it passes the checks.
4. **The web is untrusted.** Text from a web page may end up in an article, but never as code.
5. **The page works without its script.** Contents, links and data are in the HTML. The script adds comfort.

## The file

| Part | A browser sees | bash sees |
|---|---|---|
| `</./dev/null # …` | the start of a comment | an empty redirect |
| `: << 'OO_HTML'`, then `>` | the end of that comment | the start of skipped text |
| The page: styles, script, article and four JSON blocks | the page | skipped text |
| `<!--`, then `OO_HTML` | the start of a comment | the end of skipped text |
| `exec perl -x "$0" "$@"` | comment | runs the program below, which is where bash stops |
| `#!perl` … `__END__` | comment | never read; Perl loads it whole before it starts |
| `# -->` | the end of the comment | never read |

The JSON blocks are `meta` (title, version, dates), `contract` (what the document is about and how it may be updated), `sources` (what earlier updates found) and `changelog`. An index has only `meta`.

Three rules keep the parts apart, and the writer enforces them: no line of the page may start with `#!` or be `OO_HTML`; the program may not contain an end-of-comment mark; JSON never contains `<`. Only the page's own script may run, because its hash is in the content security policy.

## The code

| File | Job |
|---|---|
| `src/tool/10-json.pl` | JSON with a stable key order |
| `src/tool/20-article.pl` | Article text: links, ids, and the checks |
| `src/tool/30-page.pl` | HTML for the article page and the index |
| `src/tool/40-document.pl` | The file format: read, build, save |
| `src/tool/50-contract.pl` | `--show`, `--set`, `--add`, `--remove` |
| `src/tool/60-images.pl` | Pictures: download, shrink, embed |
| `src/tool/70-prompt.pl` | What the agent is told |
| `src/tool/80-update.pl` | One update, and how the agent is run |
| `src/tool/85-library.pl` | Work on a whole folder |
| `src/tool/90-main.pl` | The command line |
| `src/page/` | Styles and script of the page |
| `scripts/build.pl` | Puts all of this into `example/` |

Files 10 to 50 and 70 do no input or output, apart from reading and saving in 40. Each file uses only files with a lower number, except that 40 builds pages through 30.

## An update

1. The article, with its pictures as separate files, and the sources are copied to a temporary folder.
2. Claude runs there with `--restricted`. It can read and write in that folder, search, and fetch pages. It has no shell, and loads none of the user's settings, hooks or servers.
3. The program checks the result: required sections, citations, tags, links, no scripts, valid sources. If something is wrong, the agent gets one chance to fix it, within the same budget.
4. New pictures are downloaded over https, shrunk and embedded.
5. The document is read again, so a contract edited in the meantime is kept. The new article goes in, and the program itself writes the version, date and changelog entry with model, cost and duration.

If any step fails, the document stays exactly as it was.

## Decisions

- **D1 · Perl for the program (2026-12-24).** The old shell code edited JSON and HTML with `sed` and regular expressions, which broke on quotes and slashes. Perl was already required, ships with macOS and mainstream Linux, and has a JSON parser. bash only starts it.
- **D2 · Sources in `src/`, built into the documents (2026-12-24).** Before, any document could be the original, and the page template existed twice.
- **D3 · `--sync` copies everything (2026-12-24).** Copying only styles or only code could leave a document with parts from two versions that do not fit together.
- **D4 · No paragraph ids (2026-12-24).** They were meant for a future "what changed" view, nothing used them, and half the documents had duplicates. Such a view can compare the article text of two versions.
- **D5 · Actions only run tests (2026-12-24).** See [scheduling.md](scheduling.md#why-not-github-actions).

## Known limits

- The checks prove that an article is complete and safe, not that it is true. The changelog and the sources are there for the reader to judge.
- Documents made before 2026-12-24 have the old format and are not read.
- Shrinking pictures needs `sips` (macOS) or ImageMagick. Without either, large pictures are left out.
