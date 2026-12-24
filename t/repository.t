# Rules about the repository itself.
use strict; use warnings; use utf8; use FindBin; use lib "$FindBin::Bin/lib"; use Test::More; use Helper;

# GitHub's terms allow Actions only to develop and test the software itself, so
# no workflow may write articles, run on a timer, or hold an AI provider's key.
for my $path (glob "$ROOT/.github/workflows/*") {
    my $text = slurp($path);
    unlike $text, qr/^\s*schedule\s*:|\bcron\b/m, "$path does not run on a timer";
    unlike $text, qr/secrets\.|claude|--update-all|_API_KEY/i, "$path runs no agent and holds no secret";
    unlike $text, qr/uses:\s*\S+@(?![0-9a-f]{40}\b)/, "$path pins every action to a commit";
}

# The stand-in agent accepts anything. The real one must know every option we use.
SKIP: {
    skip 'claude is not installed here', 1 unless grep { -x "$_/claude" } split /:/, $ENV{PATH};
    my $help = qx{claude --help};
    my %used = map { $_ => 1 } slurp("$ROOT/src/tool/80-update.pl") =~ /'(--[a-z-]+)'/g;
    is_deeply [grep { $help !~ /\Q$_\E\b/ } sort keys %used], [], 'claude knows every option: ' . join(' ', sort keys %used);
}
done_testing;
