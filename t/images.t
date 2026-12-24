use strict; use warnings; use utf8; use FindBin; use lib "$FindBin::Bin/lib"; use Test::More; use Helper;
use File::Temp ();

my $folder = File::Temp::tempdir('oo-test-XXXXXX', TMPDIR => 1, CLEANUP => 1);
my $rules  = { allow => 1, max_per_article => 8, max_file_kb => 150, resize_max_px => 800 };
my $html   = load("$ROOT/example/anthropic-leadership.o-o.html")->{article};

my ($light, $embedded) = OO::Images::extract($html, $folder);
is keys %$embedded, 4, 'embedded pictures become files';
ok length $light < 60_000, 'and leave a small text for the agent';
is +(OO::Images::embed($light, $folder, $embedded, { %$rules, max_file_kb => 1 }, sub { die }))[0], $html, 'untouched pictures go back byte for byte, without a download';

my ($png) = map { $_->{'image-3.png'} } $embedded;
my $fake = sub { my ($url, $file) = @_; die "the download failed\n" if $url =~ /missing/; open my $o, '>:raw', $file; print {$o} $url =~ /page/ ? '<html>' : MIME::Base64::decode_base64($png =~ s/.*,//sr); close $o };
my $figure = sub { qq{<figure class="fig-right"><img src="$_[0]" alt="x"><figcaption>c</figcaption></figure>} };
my ($out, $warnings) = OO::Images::embed($figure->('https://x.org/a.png?a=1&amp;b=2'), $folder, {}, $rules, $fake);
is $out, $figure->($png), 'a new picture within the limits is embedded as it is';
for (['https://x.org/missing.png', 'the download failed'], ['https://x.org/page.png', 'not a JPEG'], ['file:///etc/hosts', 'not an https address'], ['../secret.svg', 'not an https address'], ['http://x.org/a.png', 'not an https address']) {
    my ($source, $why) = @$_;
    ($out, $warnings) = OO::Images::embed('<p>a</p>' . $figure->($source) . '<p>b</p>', $folder, {}, $rules, $fake);
    is $out, '<p>a</p><p>b</p>', "left out with its figure: $source";
    like $warnings->[0], qr/\Q$why/, 'with the reason';
}
($out, $warnings) = OO::Images::embed($figure->('https://x.org/a.png') x 3, $folder, {}, { %$rules, max_per_article => 2 }, $fake);
is scalar(() = $out =~ /<img/g), 2, 'the limit on the number of pictures holds';
($out, $warnings) = OO::Images::embed($figure->('https://x.org/a.png'), $folder, {}, { %$rules, allow => 0 }, $fake);
is $out, '', 'a document can refuse pictures';

SKIP: {
    skip 'shrinking needs sips or ImageMagick, and this machine has neither', 2 unless grep { my $d = $_; grep { -x "$d/$_" } qw(sips convert) } split /:/, $ENV{PATH};
    ($out, $warnings) = OO::Images::embed($figure->('https://x.org/a.png'), $folder, {}, { %$rules, resize_max_px => 100 }, $fake);
    my ($data) = $out =~ m{data:image/png;base64,([^"]+)};
    ok $data, 'a picture that is too wide is shrunk' or diag "@$warnings";
    is unpack('N', substr MIME::Base64::decode_base64($data // ''), 16, 4), 100, 'to the allowed width';
}
done_testing;
