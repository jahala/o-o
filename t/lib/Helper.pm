# Shared by all tests: the modules, a throwaway library, and a way to run documents.
package Helper;
use strict; use warnings; use utf8;
use Cwd (); use Encode (); use Exporter 'import'; use File::Basename (); use File::Copy (); use File::Temp (); use Test::More ();
our @EXPORT = qw($ROOT library article_file run_doc load slurp spew $ARTICLE);

our $ROOT = Cwd::abs_path(File::Basename::dirname(__FILE__) . '/../..');
require $_ for grep { !/main\.pl$/ } sort glob "$ROOT/src/tool/*.pl";
binmode $_, ':encoding(UTF-8)' for \*STDOUT, \*STDERR, map { Test::More->builder->$_ } qw(output failure_output todo_output);

our $ARTICLE = <<'HTML';
<h2>Overview</h2>
<p>First claim [s1].</p>
<h2>Key Details</h2>
<p>Second claim [s2].</p>
<h2>Recent Developments</h2>
<ul><li>Third [s1]</li></ul>
<h2 id="references">References</h2>
<ol>
<li><a href="https://example.com/1">One</a></li>
<li><a href="https://example.com/2">Two</a></li>
</ol>
HTML

# A folder holding only an index, built from the current source.
sub library {
    my $folder = File::Temp::tempdir('oo-test-XXXXXX', TMPDIR => 1, CLEANUP => 1);
    File::Copy::copy("$ROOT/example/index.o-o.html", "$folder/index.o-o.html") or die $!;
    return Cwd::abs_path($folder);
}

# An article in $folder that was last updated on $as_of (default: long ago).
sub article_file {
    my ($folder, $title, $as_of) = @_;
    my $path = OO::Library::create("$folder/index.o-o.html", title => $title);
    my $doc  = OO::Document::load($path);
    @{ $doc->{meta} }{qw(version as_of)} = (1, $as_of // '2000-01-01');
    $doc->{article} = OO::Article::for_page($ARTICLE);
    OO::Document::write_file($path, $doc);
    return $path;
}

# Runs a document with the stand-in agent. Returns (exit code, output).
sub run_doc {
    my ($path, $arguments, %env) = @_;
    my $input = delete $env{input};
    local @ENV{ keys %env, 'PATH' } = (values %env, "$ROOT/t/bin:$ENV{PATH}");
    my $stdin = '/dev/null';
    my $file;
    if (defined $input) { $file = File::Temp->new; print {$file} $input; close $file; $stdin = $file->filename }
    my $pid = open my $out, '-|';
    if (!$pid) {
        open STDIN, '<', $stdin; open STDERR, '>&', \*STDOUT;
        exec 'bash', $path, map { Encode::encode('UTF-8', $_) } @$arguments;
    }
    my $text = do { local $/; Encode::decode('UTF-8', scalar(<$out>) // '') };
    close $out;
    return ($? >> 8, $text);
}

sub load  { return OO::Document::load($_[0]) }
sub slurp { return OO::Document::read_file($_[0]) }
sub spew  { my ($path, $text) = @_; open my $out, '>:encoding(UTF-8)', $path or die $!; print {$out} $text; close $out }
1;
