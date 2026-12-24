# Pictures: base64 inside a document, ordinary files in the agent's folder.
# The agent only names a picture; downloading, shrinking and embedding happen here.
package OO::Images {
    use strict; use warnings; use utf8;
    use MIME::Base64 ();

    my %EXTENSION = ('image/jpeg' => 'jpg', 'image/png' => 'png', 'image/gif' => 'gif', 'image/webp' => 'webp', 'image/svg+xml' => 'svg');
    my $IMAGE = qr{(<img\b[^>]*?\ssrc=)(["'])(.*?)\2}is;

    # Embedded pictures become files in $folder. Returns the lighter HTML and
    # what was embedded, so an untouched picture goes back byte for byte.
    sub extract {
        my ($html, $folder) = @_;
        my ($number, %embedded) = (0);
        $html =~ s{$IMAGE}{
            my ($before, $quote, $source) = ($1, $2, $3);
            if (my ($type, $data) = $source =~ m{^data:([^;,]+);base64,(.*)$}s) {
                my $name = 'image-' . ++$number . '.' . ($EXTENSION{$type} || 'bin');
                _write("$folder/$name", MIME::Base64::decode_base64($data));
                $embedded{$name} = $source;
                $source = $name;
            }
            "$before$quote$source$quote";
        }ge;
        return ($html, \%embedded);
    }

    # The reverse, plus any picture the agent added: an https address, or a file
    # it made in $folder. A picture that cannot be used is left out with a warning.
    sub embed {
        my ($html, $folder, $embedded, $rules, $download) = @_;
        my ($number, $count, @dropped, @warnings) = (0, 0);
        $html =~ s{$IMAGE}{
            my ($before, $quote, $source) = ($1, $2, $3);
            my $data = $embedded->{$source};
            if (!$data) {
                $source =~ s/&amp;/&/g;
                $data = eval {
                    die "this document allows no images\n" unless $rules->{allow};
                    die "the limit is $rules->{max_per_article} images\n" if $count >= $rules->{max_per_article};
                    _new_picture($source, "$folder/new-" . ++$number, $folder, $rules, $download);
                };
                push @warnings, "left out the image $source: $@" unless $data;
            }
            $count++ if $data;
            push @dropped, 1 unless $data;
            $before . $quote . ($data || 'oo-dropped') . $quote;
        }ge;
        if (@dropped) {
            $html =~ s{<figure\b(?:(?!</figure>).)*?src=["']oo-dropped["'].*?</figure>\s*}{}gs;
            $html =~ s{<img\b[^>]*?src=["']oo-dropped["'][^>]*>}{}g;
        }
        chomp @warnings;
        return ($html, \@warnings);
    }

    sub _new_picture {
        my ($source, $target, $folder, $rules, $download) = @_;
        my $file;
        if ($source =~ m{^https://}i) {
            $file = $target;
            $download->($source, $file);
        } elsif ($source =~ m{^[\w-][\w.-]*$} && -f "$folder/$source" && !-l "$folder/$source") {
            $file = "$folder/$source";
        } else {
            die "it is not an https address or a file in the work folder\n";
        }
        my $type = type_of(_read($file)) or die "it is not a JPEG, PNG, GIF, WebP or SVG picture\n";
        $file = _shrink($file, $type, $rules) unless $type eq 'image/svg+xml';
        my $bytes = _read($file);
        die "it is larger than $rules->{max_file_kb} KB\n" if length $bytes > 1024 * $rules->{max_file_kb};
        return 'data:' . type_of($bytes) . ';base64,' . MIME::Base64::encode_base64($bytes, '');
    }

    # Decided by the content. A name or a server's word for it can be wrong.
    sub type_of {
        my ($bytes) = @_;
        return 'image/jpeg' if $bytes =~ /^\xFF\xD8\xFF/;
        return 'image/png'  if $bytes =~ /^\x89PNG\r\n/;
        return 'image/gif'  if $bytes =~ /^GIF8[79]a/;
        return 'image/webp' if $bytes =~ /^RIFF....WEBP/s;
        return 'image/svg+xml' if $bytes =~ /^\s*(?:<\?xml.*?\?>\s*)?(?:<!--.*?--\s*>\s*|<!DOCTYPE[^>]*>\s*)*<svg[\s>]/s;
        return undef;
    }

    sub download {
        my ($url, $file) = @_;
        system('curl', '-sSfL', '--proto', '=https', '--proto-redir', '=https', '--max-time', 60, '--max-filesize', 30_000_000,
            '-A', 'living-document-image-fetcher/1.0', '-o', $file, '--', $url) == 0
            or die "the download failed\n";
    }

    # Narrower and narrower, until it fits both limits.
    sub _shrink {
        my ($file, $type, $rules) = @_;
        my $width = _width($file);
        my $limit = 1024 * $rules->{max_file_kb};
        return $file if -s $file <= $limit && (!defined $width || $width <= $rules->{resize_max_px});
        die "it is too large, and shrinking it needs sips (macOS) or ImageMagick\n" unless defined $width;
        my $start = $width < $rules->{resize_max_px} ? $width : $rules->{resize_max_px};
        for my $share (1, 0.75, 0.5, 0.35) {
            my $smaller = "$file-$share." . $EXTENSION{$type};
            _resize($file, $smaller, int $start * $share);
            return $smaller if -s $smaller && -s $smaller <= $limit;
        }
        die "it does not fit in $rules->{max_file_kb} KB\n";
    }

    sub _width {
        my ($file) = @_;
        my @command = _has('sips') ? ('sips', '-g', 'pixelWidth', $file) : _has('identify') ? ('identify', '-format', "width: %w\n", $file) : return undef;
        open my $out, '-|', @command or return undef;
        my ($width) = join('', <$out>) =~ /[wW]idth: (\d+)/;
        close $out;
        return $width;
    }

    sub _resize {
        my ($from, $to, $width) = @_;
        my @command = _has('sips') ? ('sips', '--resampleWidth', $width, $from, '--out', $to) : ('convert', $from, '-resize', "${width}x", $to);
        open my $out, '-|', @command or return;
        1 while <$out>;
        close $out;
    }

    sub _has { my ($name) = @_; return scalar grep { -x "$_/$name" } split /:/, $ENV{PATH} }

    sub _read  { my ($path) = @_; open my $in, '<:raw', $path or die "cannot read $path: $!\n"; local $/; return scalar <$in> }
    sub _write { my ($path, $bytes) = @_; open my $out, '>:raw', $path or die "cannot write $path: $!\n"; print {$out} $bytes; close $out or die "cannot write $path: $!\n" }
}
1;
