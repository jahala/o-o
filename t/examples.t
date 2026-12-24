# The published documents must match src/ and pass the same check as an update.
use strict; use warnings; use utf8; use FindBin; use lib "$FindBin::Bin/lib"; use Test::More; use Helper;

is system($^X, "$ROOT/scripts/build.pl", '--check'), 0, 'every example holds the code in src/ (if not: perl scripts/build.pl)';
for my $path (glob "$ROOT/example/*.o-o.html") {
    my $name = OO::Document::name_of($path);
    my $doc  = load($path);
    is system('bash', '-n', $path), 0, "$name is valid bash";
    is_deeply [OO::Article::problems($doc->{article}, $doc->{contract})], [], "$name passes the check" if $doc->{meta}{kind} eq 'article';
    unlike $doc->{article}, qr/<img[^>]+src="(?!data:)/, "$name embeds every picture";
}
done_testing;
