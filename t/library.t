use strict; use warnings; use utf8; use FindBin; use lib "$FindBin::Bin/lib"; use Test::More; use Helper;

my $folder = library();
my $index = "$folder/index.o-o.html";
my ($code, $output) = run_doc($index, []);
like load($index)->{article}, qr/No documents found/, 'an empty library says how to start';

($code, $output) = run_doc($index, ['--new', 'AT&T "Q3" / Results / and | outlook']);
is $code, 0, '--new creates and fills a document' or diag $output;
my $doc = load("$folder/at-t-q3.o-o.html");
is $doc->{meta}{title}, 'AT&T "Q3"', 'with its title';
is $doc->{contract}{identity}{scope}, 'Results / and | outlook', 'and its whole scope';
is $doc->{meta}{version}, 1, 'and a first version';
like load($index)->{article}, qr{<a class="card" href="at-t-q3\.o-o\.html">\s*<span class="card-title">AT&amp;T &quot;Q3&quot;</span>}, 'and the index lists it, escaped';
($code, $output) = run_doc($index, ['--new', 'AT&T "Q3"']);
is $code, 1, 'an existing document is not overwritten';
($code, $output) = run_doc($index, ['--new', '!!!']);
like $output, qr/at least one letter/, 'a title must give a file name';
($code, $output) = run_doc($index, ['--new', 'Doomed'], FAKE => 'error');
is $code, 1, 'when the first update fails, --new says so';
like load($index)->{article}, qr/Doomed/, 'and the empty document is still listed';
($code, $output) = run_doc($index, ['--new'], input => "Asked/x\n\nCooks\n\n1.25\n");
$doc = load("$folder/asked-x.o-o.html");
is_deeply [$doc->{contract}{identity}{audience}, $doc->{contract}{identity}{scope}, $doc->{contract}{budget}{max_cost_usd}], ['Cooks', 'Asked/x', 1.25], '--new asks and keeps the answers';

$folder = library();
$index = "$folder/index.o-o.html";
article_file($folder, $_) for qw(One Two Three);
article_file($folder, 'Fresh', OO::Update::today());
($code, $output) = run_doc($index, ['--update-all', '--model', 'opus'], FAKE_LOG => "$folder/log");
is $code, 0, '--update-all succeeds' or diag $output;
my @calls = split /\x1e/, slurp("$folder/log");
is @calls, 3, 'every stale document is updated, and no fresh one';
is scalar(grep { /--model\x1fopus$/ } @calls), 3, 'with the model that was asked for';

$folder = library();
article_file($folder, $_) for qw(One Two);
spew("$folder/broken.o-o.html", 'hello');
spew("$folder/one.o-o.html", slurp("$folder/one.o-o.html") =~ s/"max_cost_usd": 3/"max_cost_usd": 0.01/r =~ s/sprintf\('%.2f', \$job\{budget\}\)/die "no\\n"/r);
($code, $output) = run_doc("$folder/index.o-o.html", ['--update-all']);
is $code, 1, 'one failed update makes the command fail';
like $output, qr/these updates failed: one\.o-o\.html/, 'and is named';
is load("$folder/two.o-o.html")->{meta}{version}, 2, 'but the other documents are updated';
like $output, qr/Skipping broken\.o-o\.html/, 'and a file that cannot be read is named';

$folder = library();
article_file($folder, $_) for qw(One Two);
my $one = load("$folder/one.o-o.html");
$one->{css} .= "/* new */\n";
OO::Document::write_file("$folder/one.o-o.html", $one);
spew("$folder/oo.css", ':root { --accent: red; }');
($code, $output) = run_doc("$folder/one.o-o.html", ['--sync']);
is $code, 0, '--sync succeeds' or diag $output;
for my $name (qw(index one two)) {
    my $synced = load("$folder/$name.o-o.html");
    like $synced->{css}, qr{/\* new \*/}, "$name has the shared styles";
    is $synced->{custom_css}, ":root { --accent: red; }\n", "$name has oo.css";
}
is load("$folder/two.o-o.html")->{meta}{title}, 'Two', 'content is untouched';
unlink "$folder/oo.css";
run_doc("$folder/two.o-o.html", ['--sync']);
is load("$folder/one.o-o.html")->{custom_css}, undef, 'without oo.css, the custom styles go away';

for my $file ("$folder/index.o-o.html", "$folder/one.o-o.html") {
    ($code, $output) = run_doc($file, ['--help']);
    is $code, 0, '--help works';
    like $output, qr/Usage: bash (index|one)\.o-o\.html/, 'and names the file';
}
done_testing;
