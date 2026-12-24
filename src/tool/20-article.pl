# The article body as text. Pure functions: HTML in, HTML or a list of problems out.
#
# An article has two forms. The agent reads and writes the plain one, with bare
# [s1] citations. The page form adds what readers need: heading ids, citation
# links, and reference ids. for_page() and for_agent() convert between them.
package OO::Article {
    use strict; use warnings; use utf8;

    my $REFERENCES = qr{<h2\b[^>]*\bid=["']references["'][^>]*>}i;

    sub slug {
        my ($text) = @_;
        $text = lc $text;
        $text =~ s/&\w+;|&#\w+;|['’]//g;
        $text =~ s/[^\p{L}\p{N}]+/-/g;
        $text =~ s/^-+|-+$//g;
        return substr $text, 0, 60;
    }

    sub text_of {
        my ($html) = @_;
        $html =~ s/<[^>]*>//g;
        $html =~ s/\s+/ /g;
        $html =~ s/^ | $//g;
        return $html;
    }

    sub for_page {
        my ($html) = @_;
        $html = _with_heading_ids(_neutral($html));
        my ($body, $references) = _split_references($html);
        return _with_citation_links($body) . _with_reference_ids($references);
    }

    sub for_agent {
        my ($html) = @_;
        my ($body, $references) = _split_references($html);
        $body =~ s{<a href="#s\d+" class="cite">(\[s\d+\])</a>}{$1}g;
        $references =~ s/<li id="s\d+"/<li/g;
        return $body . $references;
    }

    # Table of contents entries: [level, id, inner text as HTML].
    sub headings {
        my ($html) = @_;
        my @found;
        while ($html =~ m{<h([23])\b[^>]*\bid="([^"]*)"[^>]*>(.*?)</h\1>}gis) {
            push @found, [$1, $2, text_of($3)];
        }
        return @found;
    }

    # The first paragraph, cut at a word. Still HTML-escaped.
    sub excerpt {
        my ($html, $length) = @_;
        my ($paragraph) = $html =~ m{<p\b[^>]*>(.*?)</p>}is or return '';
        my $text = text_of($paragraph);
        $text =~ s/\s*\[s\d+\]//g;
        return $text if length $text <= $length;
        $text = substr $text, 0, $length;
        $text =~ s/[\s,;:.]*\s\S*$//;
        return "$text…";
    }

    # Everything that would make this article wrong or unsafe to publish.
    sub problems {
        my ($html, $contract) = @_;
        my @problems;
        my ($body, $references) = _split_references($html);

        my %present = map { slug(text_of($_)) => 1 } $html =~ m{<h2\b[^>]*>(.*?)</h2>}gis;
        for my $section (@{ $contract->{research}{required_sections} || [] }) {
            push @problems, qq{the required section "$section" has no <h2>} unless $present{ slug($section) };
        }

        my $listed = () = $references =~ /<li\b/gi;
        my %cited = map { $_ => 1 } $body =~ /\[s(\d+)\]/g;
        for my $number (sort { $a <=> $b } keys %cited) {
            push @problems, "[s$number] is cited, but the references list has $listed entries"
                if $number < 1 || $number > $listed;
        }

        my %seen;
        for my $id ($html =~ /<[^>]*\sid=["']([^"']+)["']/g) {
            push @problems, qq{the id "$id" is used twice} if $seen{$id}++ == 1;
        }

        push @problems, _unsafe_markup($html), _unbalanced_tags($html);
        return @problems;
    }

    sub _unsafe_markup {
        my ($html) = @_;
        my @problems;
        my %tags = map { lc $_ => 1 } $html =~ m{</?(article|script|style|iframe|object|embed|form|input|button|link|meta|base|html|head|body|title|textarea|template|plaintext|xmp|noscript)\b}gi;
        push @problems, "<$_> is not allowed in an article" for sort keys %tags;
        while ($html =~ /<[a-z][^>]*>/gi) {
            my $tag   = $&;
            my $start = substr $tag, 0, 80;
            (my $names = $tag) =~ s/"[^"]*"|'[^']*'/""/g;
            push @problems, "event handlers are not allowed: $start" if $names =~ m{[\s"/]on[a-z]+\s*=}i;
            push @problems, "only http(s), mailto and # links are allowed: $start"
                if $tag =~ /\bhref\s*=\s*+["']?+\s*+(?!https?:|mailto:|#)/i;
        }
        push @problems, 'HTML comments are not allowed in an article' if $html =~ /<!/;
        return @problems;
    }

    sub _unbalanced_tags {
        my ($html) = @_;
        my %balance;
        while ($html =~ m{<(/?)(div|section|figure|figcaption|table|thead|tbody|ul|ol|blockquote|pre|code|h[1-6]|a|span|strong|em|svg)\b[^>]*?(/?)>}gi) {
            next if $3;
            $balance{ lc $2 } += $1 ? -1 : 1;
        }
        return map { "<$_> is " . ($balance{$_} > 0 ? 'opened but not closed' : 'closed but not opened') }
            grep { $balance{$_} } sort keys %balance;
    }

    sub _split_references {
        my ($html) = @_;
        return $html =~ $REFERENCES ? (substr($html, 0, $-[0]), substr($html, $-[0])) : ($html, '');
    }

    # The article sits inside a bash heredoc, above a Perl program. A line that
    # ends the heredoc, or that looks like the program's first line, would turn
    # article text into code. Written as entities, the reader sees no difference.
    sub _neutral {
        my ($html) = @_;
        $html =~ s/\r\n?/\n/g;
        $html =~ s/[\x00-\x08\x0B\x0C\x0E-\x1F]//g;
        $html =~ s/^(\s*)OO_HTML/$1&#79;O_HTML/mg;
        $html =~ s/^#!/&#35;!/mg;
        return $html;
    }

    sub _with_heading_ids {
        my ($html) = @_;
        my %taken = map { $_ => 1 } $html =~ /\sid=["']([^"']+)["']/g;
        $html =~ s{<h([23])\b((?:(?!\bid=)[^>])*)>(.*?)</h\1>}{
            my ($level, $attributes, $inner) = ($1, $2, $3);
            my $base = slug(text_of($inner)) || 'section';
            my ($id, $n) = ($base, 2);
            $id = $base . '-' . $n++ while $taken{$id}++;
            qq{<h$level id="$id"$attributes>$inner</h$level>};
        }gise;
        return $html;
    }

    sub _with_citation_links {
        my ($html) = @_;
        my $skip = 0;    # inside a link or code, a citation stays text
        return join '', map {
            if (m{^<(/?)(a|code|pre)\b}i) { $skip += $1 ? -1 : 1 }
            elsif (!/^</ && !$skip)       { s{\[s(\d+)\]}{<a href="#s$1" class="cite">[s$1]</a>}g }
            $_;
        } split /(<[^>]+>)/, $html;
    }

    sub _with_reference_ids {
        my ($html) = @_;
        my $number = 0;
        $html =~ s{<li\b(?:\s+id="[^"]*")?}{'<li id="s' . ++$number . '"'}ge;
        return $html;
    }
}
1;
