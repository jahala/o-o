use strict; use warnings; use utf8; use FindBin; use lib "$FindBin::Bin/lib"; use Test::More; use Helper;

my $folder = library();
my $home = library();    # an empty home: no real settings, no real log
mkdir "$folder/docs"; rename "$folder/index.o-o.html", "$folder/docs/index.o-o.html";
article_file("$folder/docs", $_) for qw(One Two);
mkdir "$folder/bin";
spew("$folder/bin/gh", qq{#!/bin/sh\necho "\$@" > "$folder/gh-was-called"\n}); chmod 0755, "$folder/bin/gh";

sub git { local $ENV{GIT_CONFIG_GLOBAL} = '/dev/null'; my $out = qx{cd '$folder/docs' && git $_[0] 2>&1}; die "git $_[0]: $out" if $?; return $out }
qx{git init -q --bare -b main '$folder/remote.git'};
git("init -q -b main . && git config user.name Test && git config user.email test\@example.com && git config commit.gpgsign false && git add . && git commit -qm start && git remote add origin '$folder/remote.git' && git push -q origin main");

sub scheduled {
    my ($arguments, %env) = @_;
    local %ENV = (%ENV, HOME => $home, OO_DOCS_DIR => "$folder/docs", OO_LOG => "$folder/log/update.log", OO_PATH => "$folder/bin:$ROOT/t/bin:$ENV{PATH}", GIT_CONFIG_GLOBAL => '/dev/null', %env);
    return system('bash', "$ROOT/scripts/scheduled-update.sh", @$arguments) >> 8;
}

is scheduled(['--pr']), 0, 'the scheduled update succeeds' or diag slurp("$folder/log/update.log");
my ($branch) = git('ls-remote --heads origin') =~ m{refs/heads/(oo/update-\S+)};
ok $branch, 'a branch is pushed';
is git("diff --name-only main $branch"), "index.o-o.html\none.o-o.html\ntwo.o-o.html\n", 'with the documents that changed';
like slurp("$folder/gh-was-called"), qr/pr create --base main --head \Q$branch\E/, 'and a pull request is opened';
is git('branch --show-current'), "main\n", 'the clone is back on main for the next run';

is scheduled([], FAKE => 'crash', OO_TARGET => 'one.o-o.html', OO_MODEL => 'opus', FAKE_LOG => "$folder/calls"), 1, 'a failed update gives a failed exit code';
like slurp("$folder/log/update.log"), qr/FAILED \(exit 1\)\n\z/, 'and the log ends with it';
like slurp("$folder/calls"), qr/--model\x1fopus/, 'OO_TARGET and OO_MODEL reach the agent';

spew("$folder/docs/stray.txt", 'x');
is scheduled(['--pr']), 1, 'a clone with other changes is left alone';
done_testing;
