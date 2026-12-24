use strict; use warnings; use utf8; use FindBin; use lib "$FindBin::Bin/lib"; use Test::More; use Helper;

my $contract = OO::Contract::default_for(title => 'T');
my $page = OO::Article::for_page($ARTICLE);
is OO::Article::for_page(OO::Article::for_agent($page)), $page, 'page form and agent form convert back and forth';
like $page, qr{<li>Third <a href="#s1" class="cite">\[s1\]</a></li>}, 'citations in lists are links';
like OO::Article::for_page('<table><tr><td>a [s2]</td></tr></table>'), qr/href="#s2"/, 'citations in tables are links';
is OO::Article::for_page('<code>[s1]</code><a title="[s1]" href="#x">[s1]</a>'), '<code>[s1]</code><a title="[s1]" href="#x">[s1]</a>', 'code, links and attributes are left alone';
like $page, qr{<li id="s2"><a href="https://example.com/2">}, 'references can be linked to';
is_deeply [map { $_->[1] } OO::Article::headings(OO::Article::for_page('<h2>A &amp; B</h2><h3>A &amp; B</h3><h2 class="x">Été</h2>'))],
    ['a-b', 'a-b-2', 'été'], 'headings without an id get a unique one';

is_deeply [OO::Article::problems($ARTICLE, $contract)], [], 'a good article has no problems';
my %bad = (
    'a missing section'     => [$ARTICLE =~ s/Key Details/Other/r,                     qr/"Key Details" has no/],
    'an unknown citation'   => [$ARTICLE =~ s/\[s2\]/[s9]/r,                           qr/\[s9\] is cited.* 2 entries/],
    'an unclosed tag'       => [$ARTICLE =~ s{</ul>}{}r,                               qr/<ul> is opened but not closed/],
    'an extra closing tag'  => ["$ARTICLE</div>",                                      qr/<div> is closed but not opened/],
    'a repeated id'         => [qq{$ARTICLE<p id="a"></p><p id="a"></p>},              qr/"a" is used twice/],
    'a script'              => ["$ARTICLE<ScRiPt >x</script>",                         qr/<script> is not allowed/],
    'an event handler'      => [qq{$ARTICLE<img src="a.png"\nonerror=alert(1)>},       qr/event handlers/],
    'a javascript link'     => [qq{$ARTICLE<a href="javascript:x">y</a>},              qr/only http/],
    'a hidden script link'  => [qq{$ARTICLE<a href=" java&#115;cript:x">y</a>},        qr/only http/],
    'an unquoted link'      => [qq{$ARTICLE<a href=javascript:x>y</a>},                qr/only http/],
    'a comment'             => ["$ARTICLE<!-- x -->",                                  qr/comments are not allowed/],
);
for my $name (sort keys %bad) {
    my ($html, $expected) = @{ $bad{$name} };
    my @problems = OO::Article::problems($html, $contract);
    like "@problems", $expected, "the check finds $name";
}
is_deeply [OO::Article::problems(qq{$ARTICLE<a href="https://x.com/online=1?on=2" title="based on=x">y</a><a href='#s1'>z</a>}, $contract)], [], 'ordinary links pass';

is OO::Article::excerpt('<p>One &amp; two three [s1] four</p>', 16), 'One &amp; two…', 'an excerpt ends at a whole word';
is OO::Article::excerpt('<h2>x</h2>', 16), '', 'no paragraph, no excerpt';
is OO::Article::slug('AT&T: Q3 / “Q4”'), 'at-t-q3-q4', 'slugs are plain';
done_testing;
