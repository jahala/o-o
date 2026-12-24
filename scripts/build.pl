#!/usr/bin/env perl
# Puts the code in src/ into every document in example/.
#   perl scripts/build.pl           write the documents that differ
#   perl scripts/build.pl --check   write nothing; exit 1 if a document differs
use strict; use warnings; use utf8;
use FindBin ();

my $root  = "$FindBin::Bin/..";
my $check = @ARGV && $ARGV[0] eq '--check';
my @modules = sort glob "$root/src/tool/*.pl";
require $_ for grep { !/main\.pl$/ } @modules;

my %code = (
    program => join('', map { OO::Document::read_file($_) } @modules),
    css     => OO::Document::read_file("$root/src/page/style.css"),
    js      => OO::Document::read_file("$root/src/page/app.js"),
);

my $different = 0;
for my $path (sort glob "$root/example/*.o-o.html") {
    my $name = OO::Document::name_of($path);
    my $doc  = OO::Document::load($path);
    @$doc{keys %code} = values %code;
    next if OO::Document::render($doc, $name) eq OO::Document::read_file($path);
    $different++;
    print $check ? "out of date: $name\n" : "built: $name\n";
    OO::Document::write_file($path, $doc) unless $check;
}
exit($check && $different ? 1 : 0);
