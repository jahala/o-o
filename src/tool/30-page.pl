# What a browser shows, built from plain data. Pure functions.
package OO::Page {
    use strict; use warnings; use utf8;

    my @MONTHS = qw(Jan Feb Mar Apr May Jun Jul Aug Sep Oct Nov Dec);

    # Plain text for one line of HTML. A line break here could start a line that
    # bash or Perl reads as code (see OO::Article::_neutral).
    sub escape {
        my ($text) = @_;
        $text =~ s/[\s\x00-\x1F]+/ /g;
        $text =~ s/&/&amp;/g; $text =~ s/</&lt;/g; $text =~ s/>/&gt;/g; $text =~ s/"/&quot;/g;
        return $text;
    }

    sub title       { my ($doc) = @_; return escape($doc->{meta}{title}) }
    sub description {
        my ($doc) = @_;
        return 'Self-updating living documents' if $doc->{meta}{kind} eq 'index';
        my $text = OO::Article::excerpt($doc->{article}, 200);
        $text =~ s/"/&quot;/g;
        return $text;
    }

    sub body {
        my ($doc, $file) = @_;
        return $doc->{meta}{kind} eq 'index' ? _index_body($doc) : _article_body($doc, $file);
    }

    sub _article_body {
        my ($doc, $file) = @_;
        my $meta  = $doc->{meta};
        my $title = title($doc);
        my $date  = $meta->{as_of} || '—';
        my $toc   = join "\n", map {
            my ($level, $id, $text) = @$_;
            qq{<a href="#$id"} . ($level == 3 ? ' class="toc-h3"' : '') . ">$text</a>";
        } OO::Article::headings($doc->{article});
        $toc = qq{<nav class="toc" aria-label="Contents">\n<strong>Contents</strong>\n<div class="toc-links">\n$toc\n</div>\n</nav>\n} if $toc;
        my $panel = _contract_panel($doc->{contract}, escape($file));
        return <<"HTML";
<div class="wrap">
<header>
<a href="index.o-o.html" class="back-link">&larr; Back to index</a>
<h1 id="doc-title">$title</h1>
<div class="meta">As of $date &bull; <button type="button" class="version-badge" aria-expanded="false" aria-controls="contract-panel">Version $meta->{version}</button></div>
<div class="contract-panel" id="contract-panel" hidden>
$panel</div>
</header>
$toc<article id="article">
$doc->{article}
</article>
<footer class="doc-footer">This is an <a href="https://github.com/jahala/o-o">o-o</a> living document.</footer>
</div>
HTML
    }

    sub _contract_panel {
        my ($contract, $file) = @_;
        my $identity = $contract->{identity};
        my $research = $contract->{research};
        my $html = "<dl>\n";
        for my $field (qw(subject scope audience tone)) {
            next unless $identity->{$field};
            $html .= '<dt>' . ucfirst($field) . '</dt><dd>' . escape($identity->{$field}) . "</dd>\n";
        }
        for (['Research intents', $research->{intents}], ['Required sections', $research->{required_sections}]) {
            my ($label, $items) = @$_;
            next unless $items && @$items;
            $html .= "<dt>$label</dt><dd>" . join('', map { '<span class="tag">' . escape($_) . '</span>' } @$items) . "</dd>\n";
        }
        $html .= sprintf "<dt>Budget</dt><dd>\$%.2f</dd>\n</dl>\n", $contract->{budget}{max_cost_usd};
        my @examples = ('--set scope &quot;new value&quot;', '--add intent &quot;search query&quot;', '--remove section &quot;Old Section&quot;');
        return $html . '<p class="commands">Edit via CLI:' . join('', map { "<br>\n<code>bash $file $_</code>" } @examples) . "</p>\n";
    }

    sub stub {
        my ($file) = @_;
        return '<div class="stub-notice">' . "\n<p><strong>This document has not been populated yet.</strong></p>\n"
            . "<p>To fill it with researched content, run:</p>\n<p><code>bash " . escape($file) . "</code></p>\n</div>";
    }

    sub _index_body {
        my ($doc) = @_;
        my $meta  = $doc->{meta};
        my $title = title($doc);
        return <<"HTML";
<div class="wrap index-layout">
<header>
<h1 id="doc-title">$title</h1>
<p class="subtitle">Self-updating living documents &mdash; <a href="https://github.com/jahala/o-o">github.com/jahala/o-o</a></p>
</header>
<div class="stats-bar">
<div class="stat"><strong>$meta->{document_count}</strong> documents</div>
<div class="stat">Last scanned: $meta->{last_scan}</div>
<input type="search" id="search-input" placeholder="Search..." aria-label="Search documents">
</div>
<article id="article">
$doc->{article}
</article>
</div>
HTML
    }

    # The library listing. Each entry: file, bytes, title, as_of, version, excerpt.
    sub listing {
        my ($index_file, @entries) = @_;
        my $command = 'bash ' . escape($index_file) . ' --new &quot;Your Topic&quot;';
        return <<"HTML" unless @entries;
<div class="empty-state">
<p><strong>No documents found.</strong></p>
<p>Create one with:</p>
<p><code>$command</code></p>
</div>
HTML
        @entries = sort { $b->{as_of} cmp $a->{as_of} or lc $a->{title} cmp lc $b->{title} } @entries;
        my @newest = @entries > 8 ? @entries[0 .. 7] : @entries;
        my $cards  = join '', map { _card($_) } @newest;
        my $rows   = join '', map { _row($_) } @entries;
        my $header = join "\n", map { qq{<th aria-sort="none"><button type="button">$_</button></th>} }
            'Title', 'Size', 'Last Updated', 'Version';
        return <<"HTML";
<div class="card-grid">
$cards</div>
<table id="library">
<thead>
<tr>
$header
</tr>
</thead>
<tbody>
$rows</tbody>
</table>
<p class="empty-state" id="no-results" hidden>No documents match your search.</p>
HTML
    }

    sub _card {
        my ($entry) = @_;
        my ($file, $title) = map { escape($entry->{$_}) } qw(file title);
        my $badge = $entry->{as_of} =~ /^(\d{4})-(\d\d)-(\d\d)$/ ? sprintf('%s %d, %d', $MONTHS[$2 - 1], $3, $1) : 'New';
        return <<"HTML";
<a class="card" href="$file">
<span class="card-title">$title</span>
<span class="card-badge">$badge</span>
<span class="card-excerpt">$entry->{excerpt}</span>
</a>
HTML
    }

    sub _row {
        my ($entry) = @_;
        my ($file, $title) = map { escape($entry->{$_}) } qw(file title);
        my $size = sprintf '%dK', ($entry->{bytes} + 512) / 1024;
        my $date = $entry->{as_of} || '—';
        return <<"HTML";
<tr>
<td><a href="$file">$title</a></td>
<td data-sort="$entry->{bytes}">$size</td>
<td data-sort="$entry->{as_of}">$date</td>
<td data-sort="$entry->{version}">$entry->{version}</td>
</tr>
HTML
    }
}
1;
