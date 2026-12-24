use strict; use warnings; use utf8; use FindBin; use lib "$FindBin::Bin/lib"; use Test::More; use Helper;
use File::Temp ();

my $folder = library();
my $scratch = File::Temp::tempdir('oo-test-XXXXXX', TMPDIR => 1, CLEANUP => 1);
my $path = article_file($folder, 'Topic');
my $before = slurp($path);
my $number = 0;

sub update {
    my ($plan, %env) = @_;
    spew($path, $before);
    my $log = "$scratch/log-" . ++$number;
    my ($code, $output) = run_doc($path, delete $env{arguments} || [], FAKE => $plan, FAKE_LOG => $log, TMPDIR => $scratch, %env);
    my @calls = -e $log ? map { [split /\x1f/] } split /\x1e/, slurp($log) : ();
    return ($code, $output, \@calls);
}
sub leftovers { return [glob "$scratch/oo-update-*"] }

my ($code, $output, $calls) = update('good');
is $code, 0, 'an update succeeds' or diag $output;
my $doc = load($path);
is $doc->{meta}{version}, 2, 'the version goes up by one';
is $doc->{meta}{as_of}, OO::Update::today(), 'the date is today';
like $doc->{article}, qr/Fresh news <a href="#s1"/, 'the new article is in place';
is_deeply { %{ $doc->{changelog}{entries}[-1] }, timestamp => 0, seconds => 0 },
    { version => 2, summary => 'Added fresh news.', model => 'big', cost_usd => 0.25, timestamp => 0, seconds => 0 }, 'the changelog records the run';
is_deeply leftovers(), [], 'nothing is left in the temporary folder';
my ($where, $input, @arguments) = @{ $calls->[0] };
is $input, 0, 'the agent gets no input';
is_deeply [grep { $_ eq '--restricted' || $_ eq 'Read,Edit,Write,WebSearch,WebFetch' } @arguments], ['--restricted', 'Read,Edit,Write,WebSearch,WebFetch'], 'the agent has no shell and stays in its folder';
ok((grep { $_ eq 'WebFetch(domain:reddit.com)' } @arguments), 'denied sites are blocked, not just discouraged');

($code, $output, $calls) = update('good', arguments => ['--model', 'opus']);
is_deeply [@{ $calls->[0] }[-2, -1]], ['--model', 'opus'], '--model reaches the agent';

($code, $output, $calls) = update('bad good');
is $code, 0, 'a mistake can be corrected once';
is @$calls, 2, 'by a second call';
like join(' ', @{ $calls->[1] }), qr/\[s1\] is cited, but.*--resume s-1/s, 'that names the problem and continues the same session';
like join(' ', @{ $calls->[1] }), qr/--max-budget-usd 2\.75/, 'within what is left of the budget';
is load($path)->{changelog}{entries}[-1]{cost_usd}, 0.5, 'and both calls are counted';

for my $case (['bad bad', qr/did not pass the check/], ['over-budget', qr/budget of \$3\.00 ran out/], ['error', qr/the agent failed: Not logged in/], ['crash', qr/exit code 139/]) {
    my ($plan, $expected) = @$case;
    ($code, $output) = update($plan);
    is $code, 1, "'$plan' fails";
    like $output, $expected, 'says why';
    ok slurp($path) eq $before, 'and leaves the document untouched';
}
my $kept = leftovers();
is @$kept, 1, 'only finished work that was rejected is kept';
File::Path::remove_tree(@$kept);

($code, $output) = update('image');
is $code, 0, 'an update with pictures succeeds' or diag $output;
like load($path)->{article}, qr{<img src="data:image/svg\+xml;base64,}, 'a picture the agent drew is embedded';
unlike load($path)->{article}, qr{localhost|<figure></figure>}, 'an address that is not https is left out, with its figure';
like $output, qr{left out the image http://localhost/x\.png}, 'with a warning';

($code, $output) = update('good', FAKE_MEANWHILE => "bash '$path' --set scope 'Edited meanwhile' >/dev/null");
is load($path)->{contract}{identity}{scope}, 'Edited meanwhile', 'an edit made during the update is kept';
is load($path)->{meta}{version}, 2, 'together with the update';
($code, $output) = update('good', FAKE_MEANWHILE => "[ -e '$scratch/once' ] || { touch '$scratch/once'; FAKE_LOG= bash '$path' --force >/dev/null; }");
is $code, 1, 'when two updates overlap, the later one gives way';
is load($path)->{meta}{version}, 2, 'and the first one stands';

# An editor saves in place, while the run is still going. Nothing may be read from the new text.
($code, $output) = update('good', FAKE_MEANWHILE => "cp '$path' '$scratch/copy'; { cat '$scratch/copy'; echo 'touch $scratch/ran'; } > '$path'");
is $code, 0, 'an update survives the file changing under it' or diag $output;
ok !-e "$scratch/ran", 'and bash runs nothing from the changed file';

# Stopping an update must also stop the agent, or it goes on spending.
File::Path::remove_tree(@{ leftovers() });
spew($path, $before);
{
    local %ENV = (%ENV, PATH => "$ROOT/t/bin:$ENV{PATH}", FAKE => 'slow', TMPDIR => $scratch);
    my $run = fork // die $!;
    if (!$run) { open STDOUT, '>', "$scratch/stopped"; open STDERR, '>&', \*STDOUT; exec 'bash', $path }
    my ($note, $agent) = ('', 0);
    for (1 .. 300) { ($note) = glob "$scratch/oo-update-*/pid"; last if $note && ($agent = slurp($note)); select undef, undef, undef, 0.1 }
    ok $agent, 'the agent is running';
    my $started = time;
    kill TERM => $run;
    waitpid $run, 0;
    is $? >> 8, 1, 'a stopped update fails';
    cmp_ok time - $started, '<', 20, 'without waiting for the agent';
    ok !kill(0, $agent), 'the agent is stopped too';
    ok slurp($path) eq $before, 'the document is untouched';
    is_deeply leftovers(), [], 'and nothing is left behind';
}

my %due = ('2026-01-08' => 1, '2026-01-07' => 0, '2025-12-01' => 0);
is !!OO::Update::is_stale({ as_of => '2026-01-01', update_every_days => 7 }, $_), !!$due{$_}, "due on $_: $due{$_}" for sort keys %due;
ok OO::Update::is_stale({ as_of => '', update_every_days => 7 }, '2026-01-01'), 'a new document is due';
spew($path, $before =~ s/"as_of": "2000-01-01"/'"as_of": "' . OO::Update::today() . '"'/er);
($code, $output) = run_doc($path, [], FAKE => 'crash');
like $output, qr/still fresh/, 'a fresh document is skipped';
done_testing;
