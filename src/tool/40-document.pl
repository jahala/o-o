# The file format. This is the only code that knows how a document is laid out,
# and write_file() is the only code that saves one.
#
# A document is a web page, a bash script and a Perl program in one file:
#   - Line 1 is an empty redirect to bash and the start of a comment to a browser.
#   - bash skips the page as a heredoc, then hands the file to `perl -x`.
#   - A browser sees everything after the page as one HTML comment.
package OO::Document {
    use strict; use warnings; use utf8;
    use Digest::SHA ();
    use Encode ();
    use File::Basename ();

    my $PAGE_END      = "\n<!--\nOO_HTML\n";
    my $PROGRAM_START = "#!perl\n";
    my $PROGRAM_END   = "__END__\n";
    # The second heredoc is never reached. It keeps the whole file valid bash.
    my $BEFORE_PROGRAM = qq{exec perl -x "\$0" "\$@"\n: << 'OO_PERL'\n};
    my $AFTER_PROGRAM  = "OO_PERL\n# --" . ">\n";
    my $ICON = q{data:image/svg+xml,<svg xmlns='http://www.w3.org/2000/svg' viewBox='0 0 100 100'><circle cx='30' cy='50' r='18' fill='none' stroke='%232563eb' stroke-width='6'/><circle cx='70' cy='50' r='18' fill='none' stroke='%232563eb' stroke-width='6'/></svg>};
    my @DATA_BLOCKS = qw(meta contract sources changelog);

    sub parse {
        my ($text) = @_;
        my $end   = index $text, $PAGE_END;
        my $start = index $text, qq{\n<article id="article">\n};
        my $stop  = rindex $text, "\n</article>\n", $end;
        die "this is not an o-o document, or it was made by an older version\n" if $end < 0 || $start < 0 || $stop < $start;
        $start += length qq{\n<article id="article">\n};

        my $head = substr $text, 0, $start;
        my $tail = substr $text, $stop, $end - $stop + 1;
        my $tool = substr $text, $end + length $PAGE_END;

        my %doc = (article => substr($text, $start, $stop - $start));
        ($doc{css})        = $head =~ m{<style id="oo-css">\n(.*?)</style>}s;
        ($doc{custom_css}) = $head =~ m{<style id="oo-custom-css">\n(.*?)</style>}s;
        ($doc{js})         = $head =~ m{<script id="oo-js">\n(.*?)</script>}s;
        ($doc{program})    = $tool =~ m{^\Q$PROGRAM_START\E(.*)^\Q$PROGRAM_END\E}ms;
        for my $name (@DATA_BLOCKS) {
            my ($json) = $tail =~ m{<script id="oo-$name" type="application/json">\n(.*?)</script>}s or next;
            $doc{$name} = eval { OO::Json::decode($json) } or die "the $name data in this document is not valid JSON\n";
        }
        die "this document is damaged: a part of the file is missing\n" if grep { !defined $doc{$_} } qw(css js program meta);
        return \%doc;
    }

    sub render {
        my ($doc, $file) = @_;
        my $script = "\n$doc->{js}";
        my $hash   = Digest::SHA::sha256_base64(Encode::encode('UTF-8', $script)) . '=';
        my $title  = OO::Page::title($doc);
        my $about  = OO::Page::description($doc);
        my $custom = defined $doc->{custom_css} ? qq{<style id="oo-custom-css">\n$doc->{custom_css}</style>\n} : '';
        my $body   = OO::Page::body($doc, $file);
        my $data   = join '', map {
            qq{<script id="oo-$_" type="application/json">\n} . OO::Json::encode($doc->{$_}) . "</script>\n"
        } grep { $doc->{$_} } @DATA_BLOCKS;

        # Only the script with this hash may run, whatever an article contains.
        my $policy = "default-src 'none'; style-src 'unsafe-inline'; script-src 'sha256-$hash'; img-src data:; base-uri 'none'; form-action 'none'";

        my $page = <<"HTML";
</./dev/null # An o-o living document. Open it in a browser to read it; run it with bash to update it.
: << 'OO_HTML'
>
<!DOCTYPE html>
<html lang="en">
<head>
<meta charset="utf-8">
<meta http-equiv="Content-Security-Policy" content="$policy">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>$title</title>
<meta name="description" content="$about">
<meta property="og:title" content="$title">
<meta property="og:description" content="$about">
<link rel="icon" href="$ICON">
<style id="oo-css">
$doc->{css}</style>
$custom<script id="oo-js">$script</script>
</head>
<body>
$body
$data</body>
</html>
HTML
        chomp $page;
        _assert_safe($doc, $page);
        return $page . $PAGE_END . $BEFORE_PROGRAM . $PROGRAM_START . $doc->{program} . $PROGRAM_END . $AFTER_PROGRAM;
    }

    # Nothing in the page may reach bash or Perl, and nothing in the program may reach the page.
    sub _assert_safe {
        my ($doc, $page) = @_;
        my @openers = $page =~ /^(#!|OO_HTML$)/mg;
        die "internal error: page text would run as code\n" if @openers || $page =~ /\0/;
        die "internal error: the program would show up in the page\n" if $doc->{program} =~ /--!?>|^(__END__|OO_PERL)$/m;
        die "internal error: the page script would end early\n" if $doc->{js} =~ m{</script|<!--}i;
        die "oo.css must not contain </style\n" if ($doc->{css} . ($doc->{custom_css} // '')) =~ m{</style}i;
    }

    sub read_file {
        my ($path) = @_;
        open my $in, '<:raw', $path or die "cannot read $path: $!\n";
        local $/;
        return Encode::decode('UTF-8', scalar <$in>);
    }

    sub name_of { my ($path) = @_; return Encode::decode('UTF-8', File::Basename::basename($path)) }

    sub load { my ($path) = @_; return parse(read_file($path)) }

    # Written beside the old file, then swapped in, so a reader or a crash never
    # meets half a document.
    sub write_file {
        my ($path, $doc) = @_;
        my $bytes = Encode::encode('UTF-8', render($doc, name_of($path)));
        my $mode  = -e $path ? (stat _)[2] & 07777 : 0755;
        my $temporary = "$path.$$.tmp";
        my $ok = eval {
            open my $out, '>:raw', $temporary or die "cannot write $temporary: $!\n";
            print {$out} $bytes or die "cannot write $temporary: $!\n";
            close $out or die "cannot write $temporary: $!\n";
            chmod $mode, $temporary;
            rename $temporary, $path or die "cannot replace $path: $!\n";
        };
        return if $ok;
        my $error = $@;
        unlink $temporary;
        die $error;
    }
}
1;
