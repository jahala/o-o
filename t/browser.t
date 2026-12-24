# The page in a real browser. Each page gets a short script that uses it like a
# reader would and writes what it saw into the title.
use strict; use warnings; use utf8; use FindBin; use lib "$FindBin::Bin/lib"; use Test::More; use Helper;
use File::Temp ();

my ($chrome) = grep { -x } '/Applications/Google Chrome.app/Contents/MacOS/Google Chrome', map { my $d = $_; map { "$d/$_" } qw(google-chrome chromium) } split /:/, $ENV{PATH};
plan skip_all => 'Chrome is not installed' unless $chrome;
my $folder = File::Temp::tempdir('oo-test-XXXXXX', TMPDIR => 1, CLEANUP => 1);

sub chrome {
    my (@arguments) = @_;
    open my $out, '-|', 'sh', '-c', 'exec "$@" 2>/dev/null', 'sh', $chrome, '--headless', '--disable-gpu', '--no-sandbox', "--user-data-dir=$folder/profile", '--window-size=800,900', @arguments or die $!;
    local $/;
    my $text = Encode::decode('UTF-8', scalar(<$out>) // '');
    close $out;
    return $text;
}

sub visit {
    my ($name, $script, $change) = @_;
    my $doc = load("$ROOT/example/$name.o-o.html");
    $change->($doc) if $change;
    $doc->{js} .= "addEventListener('DOMContentLoaded', () => { let seen; try { seen = (() => { $script })(); } catch (e) { seen = String(e); } document.title = JSON.stringify(seen); });\n";
    OO::Document::write_file("$folder/$name.html", $doc);
    my $dom = chrome('--dump-dom', "file://$folder/$name.html");
    my ($title) = $dom =~ m{<title>(.*?)</title>}s;
    $title =~ s/&amp;/&/g; $title =~ s/&lt;/</g; $title =~ s/&gt;/>/g;
    return eval { OO::Json::decode($title) } || $title;
}

my $article = visit('ai-model-landscape', <<'JS', sub { $_[0]{article} .= '<img src="x" onerror="window.hacked = 1"><script>window.hacked = 1</script>' });
    const badge = document.querySelector('.version-badge'), panel = document.getElementById('contract-panel');
    const closed = panel.hidden; badge.click();
    const strip = document.querySelector('.toc-links');
    document.querySelector('#s3').scrollIntoView();
    return {
        mode: document.compatMode, stray: /OO_HTML|exec perl/.test(document.body.innerText), first: document.body.innerText.slice(0, 15),
        dead: [...document.querySelectorAll('a[href^="#"]')].filter((a) => !document.getElementById(decodeURIComponent(a.hash.slice(1)))).length,
        panel: [+closed, +panel.hidden, badge.getAttribute('aria-expanded')], scrolls: strip.scrollWidth > strip.clientWidth,
        clear: document.querySelector('#s3').getBoundingClientRect().top >= document.querySelector('nav.toc').getBoundingClientRect().bottom - 1,
        toggle: !!document.querySelector('.theme-toggle[aria-label]'), hacked: window.hacked === 1,
    };
JS
is $article->{mode}, 'CSS1Compat', 'the page is in standards mode';
is $article->{first}, '← Back to index', 'and starts with its own text';
ok !$article->{stray}, 'no code shows in the page';
is $article->{dead}, 0, 'every contents and citation link has a target';
is_deeply $article->{panel}, [1, 0, 'true'], 'the version button opens the contract';
ok $article->{scrolls}, 'all contents links can be reached on a narrow screen';
ok $article->{clear}, 'a citation target is not hidden under the contents bar';
ok $article->{toggle}, 'the theme button is there';
ok !$article->{hacked}, 'a script inside an article does not run';

my $library = visit('index', <<'JS');
    const input = document.getElementById('search-input'), shown = (s) => [...document.querySelectorAll(s)].filter((e) => !e.hidden).length;
    const type = (text) => { input.value = text; input.dispatchEvent(new Event('input')); return [shown('.card'), shown('#library tbody tr'), +!document.getElementById('no-results').hidden]; };
    const search = [type('costco'), type('zzzz'), type('')];
    const header = document.querySelectorAll('#library th')[1], sizes = () => [...document.querySelectorAll('#library tbody tr')].map((r) => +r.cells[1].dataset.sort);
    const sorted = (list) => list.every((n, i) => !i || list[i - 1] <= n);
    header.querySelector('button').click(); const up = sorted(sizes());
    header.querySelector('button').click(); const down = sorted(sizes().reverse());
    return { search, up, down, state: header.getAttribute('aria-sort') };
JS
is_deeply $library->{search}, [[1, 1, 0], [0, 0, 1], [8, 8, 0]], 'search filters, says when nothing matches, and clears';
ok $library->{up} && $library->{down}, 'size sorts as a number, both ways';
is $library->{state}, 'descending', 'and says so to screen readers';

chrome('--no-pdf-header-footer', "--print-to-pdf=$folder/page.pdf", "file://$ROOT/example/ai-model-landscape.o-o.html");
open my $pdf, '<:raw', "$folder/page.pdf" or die "no PDF was made: $!";
my $pages = () = do { local $/; <$pdf> } =~ m{/Type\s*/Page\b}g;
cmp_ok $pages, '>', 3, "the whole article prints ($pages pages)";
done_testing;
