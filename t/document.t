use strict; use warnings; use utf8; use FindBin; use lib "$FindBin::Bin/lib"; use Test::More; use Helper;

my $folder = library();
my $path = article_file($folder, 'AT&T "Q3" | $HOME `id` <b>/\\ @x é');
my $doc = load($path);
is $doc->{meta}{title}, 'AT&T "Q3" | $HOME `id` <b>/\\ @x é', 'a title with every awkward character survives';
like slurp($path), qr{<title>AT&amp;T &quot;Q3&quot; \| \$HOME `id` &lt;b&gt;}, 'and is escaped in the page';
ok OO::Document::render(load($path), OO::Document::name_of($path)) eq slurp($path), 'reading and writing changes nothing';

# Text from the web must never run. Each of these lines once could, or would.
$doc->{article} = OO::Article::for_page("<p>x</p>\nOO_HTML\ntouch $folder/ran-bash\n<pre>\n#!/usr/bin/perl\nopen my \$f, '>', '$folder/ran-perl';\n__END__\n</pre>\nOO_HTML\0\ntouch $folder/ran-nul\n");
$doc->{contract}{identity}{scope} = "</script><script>alert(1)</script>\nOO_HTML\n";
OO::Document::write_file($path, $doc);
my ($code, $output) = run_doc($path, ['--show']);
is $code, 0, 'the document still runs';
unlike $output, qr/command not found|syntax error/, 'bash is silent';
is_deeply [glob "$folder/ran-*"], [], 'no article text ran as code';
is load($path)->{contract}{identity}{scope}, "</script><script>alert(1)</script>\nOO_HTML\n", 'data cannot close its script element';

eval { OO::Document::write_file($path, { %$doc, article => "a\nOO_HTML\nb" }) };
like $@, qr/would run as code/, 'the writer itself refuses text that would run';
eval { OO::Document::render({ %$doc, program => "print 1; # -" . "->\n" }, 'x') };
like $@, qr/show up in the page/, 'the writer refuses a program that would end its comment';
is_deeply [glob "$folder/*.tmp"], [], 'a refused write leaves nothing behind';

eval { OO::Document::parse("<!DOCTYPE html>\n<p>hello") };
like $@, qr/not an o-o document/, 'a file that is not a document is named as such';

my $json = OO::Json::encode({ version => 3, max_cost_usd => '0.50', summary => '12' });
is $json, qq({\n  "version": 3,\n  "max_cost_usd": 0.5,\n  "summary": "12"\n}\n), 'numbers stay numbers, text stays text';
my $version = 3; my $printed = "$version";
like OO::Json::encode({ version => $version }), qr/: 3\n/, 'also after a number was printed';
done_testing;
