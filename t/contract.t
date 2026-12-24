use strict; use warnings; use utf8; use FindBin; use lib "$FindBin::Bin/lib"; use Test::More; use Helper;

my $folder = library();
my $path = article_file($folder, 'Topic');
my $before = slurp($path);
my @awkward = ('it\'s "quoted"', 'a/b\\c $x @y ${z}', '</script>', 'é 日本', "two\nlines", '--model');
for my $value (@awkward) {
    my $doc = load($path);
    OO::Contract::set($doc, scope => $value);
    OO::Contract::add($doc, $_ => $value) for qw(intent section);
    OO::Document::write_file($path, $doc);
    my $contract = load($path)->{contract};
    is $contract->{identity}{scope}, $value, "the scope is stored as given: $value";
    is $contract->{research}{intents}[-1], $value, 'and the intent';
    is_deeply [@{ $contract->{research}{required_sections} }[-2, -1]], [$value, 'References'], 'and a new section goes before References';
    OO::Contract::remove($doc, $_ => $value) for qw(intent section);
    OO::Document::write_file($path, $doc);
}
for (['--set', 'scope', 'it\'s "é" $x --a/b'], ['--add', 'intent', '--model'], ['--remove', 'intent', '--model'], ['--set', 'scope', 'Topic']) {
    my ($code, $output) = run_doc($path, $_);
    is $code, 0, "@$_" or diag $output;
    is load($path)->{contract}{identity}{scope}, $_->[2], 'arguments arrive as typed' if $_->[1] eq 'scope';
}
ok slurp($path) eq $before, 'undoing every change gives back the same file';

for (['set', 'budget', 'lots'], ['set', 'budget', '0'], ['set', 'update_every_days', '1.5'], ['set', 'scope', ' '], ['set', 'nothing', 'x'],
     ['remove', 'intent', 'absent'], ['add', 'thing', 'x'], ['add', 'section', 'Overview']) {
    my ($command, @arguments) = @$_;
    ok !eval { OO::Contract->can($command)->(load($path), @arguments); 1 }, "refused: @$_";
}
for (['--set', 'budget', 'lots'], ['--set', 'scope'], ['--new', 'x'], ['--bogus'], ['stray'], ['--show', '--sync']) {
    my ($code, $output) = run_doc($path, $_);
    is $code, 1, "refused: @$_";
    like $output, qr/^o-o: Error: /, 'with a reason';
}
ok slurp($path) eq $before, 'a refused change leaves the file alone';

my $doc = load($path);
$doc->{meta}{version} = 2;
$doc->{changelog}{entries} = [map { { version => $_, summary => 'x' } } 1, 2, 12];
OO::Document::write_file($path, $doc);
my (undef, $shown) = run_doc($path, ['--show']);
like $shown, qr/^  Version: +2$/m, '--show prints one version, whatever the changelog holds (issue 14)';
done_testing;
