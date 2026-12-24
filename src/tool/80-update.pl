# One update of one document: copy the parts the agent may change into a
# folder, let it work there, check the result, and only then save the document.
package OO::Update {
    use strict; use warnings; use utf8;
    use File::Path ();
    use File::Temp ();
    use POSIX ();
    use Time::Local ();

    my %AGENTS = (claude => \&_run_claude);

    sub today { return POSIX::strftime('%Y-%m-%d', localtime) }

    sub is_stale {
        my ($meta, $today) = @_;
        my ($then, $now) = map { _day_number($_) } $meta->{as_of}, $today;
        return !defined $then || $now - $then >= $meta->{update_every_days};
    }

    sub _day_number {
        my ($date) = @_;
        my ($year, $month, $day) = ($date || '') =~ /^(\d{4})-(\d\d)-(\d\d)$/ or return undef;
        return eval { Time::Local::timegm(0, 0, 0, $day, $month - 1, $year) / 86400 };
    }

    # Options: agent, model. Returns the changelog entry; dies with the document untouched.
    sub run {
        my ($path, %option) = @_;
        my $agent = $AGENTS{ $option{agent} } or die "unknown agent '$option{agent}'. Available: " . join(', ', sort keys %AGENTS) . "\n";
        my $doc    = OO::Document::load($path);
        my $folder = File::Temp::tempdir('oo-update-XXXXXX', TMPDIR => 1);
        my $entry  = eval { _work($path, $doc, $folder, $agent, $option{model}) };
        my $error  = $@;
        my $finished = -e "$folder/summary.txt";
        # Finished but rejected work was paid for. Keep it for a person to look at.
        if ($entry || !$finished) { File::Path::remove_tree($folder) }
        else                      { chomp $error; $error .= "\nThe agent's work is kept in $folder\n" }
        die $error unless $entry;
        return $entry;
    }

    sub _work {
        my ($path, $doc, $folder, $agent, $model) = @_;
        my $contract = $doc->{contract};
        my $is_new   = !$doc->{meta}{version};
        my ($article, $embedded) = OO::Images::extract($is_new ? '' : OO::Article::for_agent($doc->{article}), $folder);
        _write("$folder/article.html", $article);
        _write("$folder/sources.json", OO::Json::encode($doc->{sources}));

        my $started = time;
        my $budget  = $contract->{budget}{max_cost_usd};
        my $deny    = $contract->{research}{source_policy}{deny_domains} || [];
        my %job     = (folder => $folder, model => $model, deny_domains => $deny);
        my $run     = $agent->(%job, prompt => OO::Prompt::update($doc, today()), budget => $budget);
        my ($result, @problems) = _collect($folder, $contract);

        # One chance to correct a mistake, within the same budget.
        my $left = $budget - $run->{cost_usd};
        if (@problems && !$run->{out_of_budget} && $left >= 0.05) {
            print 'o-o: The check found ' . @problems . " problem(s). Asking the agent to fix them...\n";
            my $cost = $run->{cost_usd};
            $run = $agent->(%job, prompt => OO::Prompt::repair(@problems), budget => $left, resume => $run->{session_id});
            $run->{cost_usd} += $cost;
            ($result, @problems) = _collect($folder, $contract);
        }
        if (@problems) {
            my $cause = $run->{out_of_budget} ? sprintf('the budget of $%.2f ran out before the update was finished', $budget) : 'the update did not pass the check';
            die "$cause:\n" . join('', map { "  - $_\n" } @problems) . "The document is unchanged.\n";
        }

        my ($html, $warnings) = OO::Images::embed($result->{article}, $folder, $embedded, $contract->{images}, \&OO::Images::download);
        print "o-o: $_\n" for @$warnings;

        # The contract may have been edited while the agent worked, so save into
        # the file as it is now. If another update got there first, keep that one.
        my $current = OO::Document::load($path);
        die "another update finished first. The document keeps that one.\n" if $current->{meta}{version} != $doc->{meta}{version};
        my $entry = {
            version   => $doc->{meta}{version} + 1,
            timestamp => POSIX::strftime('%Y-%m-%dT%H:%M:%SZ', gmtime),
            summary   => $result->{summary},
            model     => $run->{model},
            cost_usd  => sprintf('%.2f', $run->{cost_usd}),
            seconds   => time - $started,
        };
        $current->{article} = OO::Article::for_page($html);
        $current->{sources} = $result->{sources};
        $current->{meta}{version} = $entry->{version};
        $current->{meta}{as_of}   = today();
        push @{ $current->{changelog}{entries} }, $entry;
        OO::Document::write_file($path, $current);
        return $entry;
    }

    # Reads back what the agent wrote, with a list of what is wrong with it.
    sub _collect {
        my ($folder, $contract) = @_;
        my %result;
        my ($article, $sources, $summary) = map { -f "$folder/$_" && !-l "$folder/$_" ? OO::Document::read_file("$folder/$_") : '' } qw(article.html sources.json summary.txt);
        s/^\s+|\s+$//g for $article, $summary;
        my @problems = OO::Article::problems($article, $contract);
        $result{sources} = eval { OO::Json::decode($sources) };
        push @problems, 'sources.json must be a JSON object with the lists "sources" and "facts"'
            unless ref $result{sources} eq 'HASH' && ref $result{sources}{sources} eq 'ARRAY' && ref $result{sources}{facts} eq 'ARRAY';
        push @problems, 'summary.txt is missing or empty' unless length $summary;
        @result{qw(article summary)} = ($article, $summary);
        return (\%result, @problems);
    }

    # The agent reads untrusted web pages. It gets no shell, no files outside
    # its folder, and none of the settings or servers of whoever runs this.
    sub _run_claude {
        my (%job) = @_;
        grep { -x "$_/claude" } split /:/, $ENV{PATH}
            or die "the 'claude' command was not found. Install it from https://docs.anthropic.com/en/docs/claude-code\n";
        my @command = (
            'claude', '-p', Encode::encode('UTF-8', $job{prompt}),
            '--restricted', '--strict-mcp-config', '--permission-mode', 'dontAsk',
            '--tools', 'Read,Edit,Write,WebSearch,WebFetch',
            '--allowed-tools', 'WebSearch', 'WebFetch', 'Read(./**)', 'Edit(./**)',
            '--output-format', 'json',
            '--max-budget-usd', sprintf('%.2f', $job{budget}),
        );
        push @command, '--disallowed-tools', map { ("WebFetch(domain:$_)", "WebFetch(domain:*.$_)") } @{ $job{deny_domains} } if @{ $job{deny_domains} };
        push @command, '--model',  $job{model}  if $job{model};
        push @command, '--resume', $job{resume} if $job{resume};

        my $pid = open my $out, '-|';
        die "cannot start the agent: $!\n" unless defined $pid;
        if (!$pid) {
            # claude would otherwise read whatever is waiting on our own input.
            open STDIN, '<', '/dev/null';
            chdir $job{folder} and exec { $command[0] } @command;
            POSIX::_exit(127);
        }
        my $reply = eval { local $/; <$out> };
        if (my $stopped = $@) {
            # Closing $out waits for the agent, which would go on spending.
            kill TERM => $pid;
            die $stopped;
        }
        close $out;
        my $report = eval { OO::Json::decode(Encode::decode('UTF-8', $reply // '')) };
        die "the agent stopped without a report (exit code " . ($? >> 8) . ")\n" unless ref $report eq 'HASH';
        my $out_of_budget = ($report->{subtype} // '') eq 'error_max_budget_usd';
        die 'the agent failed: ' . ($report->{result} || $report->{subtype} || 'no reason given') . "\n" if $report->{is_error} && !$out_of_budget;

        my $usage = $report->{modelUsage} || {};
        my ($lead) = sort { ($usage->{$b}{costUSD} || 0) <=> ($usage->{$a}{costUSD} || 0) } sort keys %$usage;
        return { cost_usd => $report->{total_cost_usd} || 0, session_id => $report->{session_id}, model => $lead, out_of_budget => $out_of_budget };
    }

    sub _write {
        my ($path, $text) = @_;
        open my $out, '>:raw', $path or die "cannot write $path: $!\n";
        print {$out} Encode::encode('UTF-8', $text);
        close $out or die "cannot write $path: $!\n";
    }
}
1;
