# The command line: read the options, run one command, report in plain words.
package OO::Main {
    use strict; use warnings; use utf8;
    use Cwd ();
    use Encode ();
    use Getopt::Long ();

    # Command => [the kind of document it works on, or any; what runs].
    my %COMMANDS = (
        'help'       => ['any',     sub { print _help(@_) }],
        'sync'       => ['any',     \&_sync],
        'new'        => ['index',   \&_new],
        'update-all' => ['index',   \&_update_all],
        'rebuild'    => ['index',   \&_rebuild],
        'update'     => ['article', \&_update],
        'show'       => ['article', sub { my ($self, $doc) = @_; print "\n", OO::Contract::summary($doc), "\n" }],
        'set'        => ['article', _edit(\&OO::Contract::set,    'Set')],
        'add'        => ['article', _edit(\&OO::Contract::add,    'Added')],
        'remove'     => ['article', _edit(\&OO::Contract::remove, 'Removed')],
    );

    sub run {
        my ($file, @arguments) = @_;
        binmode $_, ':encoding(UTF-8)' for \*STDIN, \*STDOUT, \*STDERR;
        $| = 1;
        $SIG{INT} = $SIG{TERM} = sub { die "stopped\n" };
        my $done = eval { _dispatch(Cwd::abs_path($file), map { Encode::decode('UTF-8', $_) } @arguments); 1 };
        print STDERR "o-o: Error: $@" unless $done;
        return $done ? 0 : 1;
    }

    sub _dispatch {
        my ($self, @arguments) = @_;
        my %option = (agent => 'claude');
        my $mistake = '';
        my %edit = (set => [], add => [], remove => []);
        {
            local $SIG{__WARN__} = sub { $mistake .= $_[0] };
            Getopt::Long::Configure(qw(default no_auto_abbrev no_ignore_case no_permute));
            Getopt::Long::GetOptionsFromArray(\@arguments, \%option,
                'help|h', 'sync', 'update-all', 'show', 'new:s', 'force', 'agent=s', 'model=s',
                map { ("$_=s{2}" => $edit{$_}) } sort keys %edit);
        }
        chomp $mistake;
        die "$mistake (try --help)\n" if $mistake;
        die "unexpected argument: $arguments[0] (try --help)\n" if @arguments;
        for my $command (grep { @{ $edit{$_} } } sort keys %edit) {
            die "use --$command once at a time\n" if @{ $edit{$command} } > 2;
            $option{$command} = $edit{$command};
        }

        my $doc  = OO::Document::load($self);
        my $kind = $doc->{meta}{kind};
        my @asked = grep { exists $option{$_} } sort keys %COMMANDS;
        die 'use one command at a time: ' . join(', ', map { "--$_" } @asked) . "\n" if @asked > 1;
        my $command = $asked[0] || ($kind eq 'index' ? 'rebuild' : 'update');
        my ($wanted, $action) = @{ $COMMANDS{$command} };
        die "--$command works on an $wanted, and this file is an $kind\n" unless $wanted eq 'any' || $wanted eq $kind;
        $action->($self, $doc, \%option, $command);
    }

    sub _update {
        my ($self, $doc, $option) = @_;
        my $meta = $doc->{meta};
        if (!$option->{force} && !OO::Update::is_stale($meta, OO::Update::today())) {
            print "o-o: '$meta->{title}' is still fresh (updated $meta->{as_of}, updates every $meta->{update_every_days} days). Use --force to update anyway.\n";
            return;
        }
        printf "o-o: Updating '%s' via %s (budget: \$%.2f)...\n", $meta->{title}, $option->{agent}, $doc->{contract}{budget}{max_cost_usd};
        my $entry = OO::Update::run($self, agent => $option->{agent}, model => $option->{model});
        printf "o-o: Version %d is ready (\$%.2f, %d s). %s\n", @$entry{qw(version cost_usd seconds summary)};
    }

    sub _rebuild {
        my ($self) = @_;
        printf "o-o: Index updated with %d document(s).\n", OO::Library::rebuild($self);
    }

    sub _new {
        my ($self, $doc, $option) = @_;
        my %given;
        if ($option->{new} =~ /\S/) {
            @given{qw(title scope)} = split m{ / }, $option->{new}, 2;
        } else {
            $given{title}    = _ask('Title');
            $given{scope}    = _ask('Scope (what should this document cover?)', $given{title});
            $given{audience} = _ask('Audience', 'General readers');
            $given{tone}     = _ask('Tone', 'Informative, well-researched, accessible');
            $given{budget}   = _ask('Budget in US dollars', '3.00');
        }
        OO::Contract::check_field(budget => $given{budget}) if defined $given{budget};
        my $path = OO::Library::create($self, %given);
        print 'o-o: Created ' . Encode::decode('UTF-8', $path) . "\n";
        # Listed first, so the index shows the document even if its first update fails.
        _rebuild($self);
        _update($path, OO::Document::load($path), $option);
        _rebuild($self);
    }

    sub _ask {
        my ($question, $default) = @_;
        print "  $question", (defined $default ? " [$default]" : ''), ': ';
        my $answer = <STDIN>;
        $answer = '' unless defined $answer;
        $answer =~ s/^\s+|\s+$//g;
        return $answer if length $answer;
        return $default if defined $default;
        die "a title is required\n";
    }

    sub _update_all {
        my ($self, $doc, $option) = @_;
        my @passed_on = ('--agent', $option->{agent}, $option->{model} ? ('--model', $option->{model}) : ());
        my ($updated, $failed) = OO::Library::update_all($self, $option->{force}, @passed_on);
        _rebuild($self) if @$updated;
        print 'o-o: Updated ' . @$updated . " document(s).\n";
        die 'these updates failed: ' . join(', ', @$failed) . "\n" if @$failed;
    }

    sub _sync {
        my ($self) = @_;
        my ($synced, $failed) = OO::Library::sync($self);
        print 'o-o: Synced ' . @$synced . " file(s).\n";
        die "some files were not synced\n" if @$failed;
    }

    sub _edit {
        my ($change, $verb) = @_;
        return sub {
            my ($self, $doc, $option, $command) = @_;
            my ($name, $value) = @{ $option->{$command} };
            $change->($doc, $name, $value);
            OO::Document::write_file($self, $doc);
            print qq{o-o: $verb $name: "$value"\n};
        };
    }

    sub _help {
        my ($self, $doc) = @_;
        my $file = OO::Document::name_of($self);
        my $commands = $doc->{meta}{kind} eq 'index' ? <<'INDEX' : <<'ARTICLE';
Commands:
  (none)                          Rebuild the index
  --new                           Create a document (asks questions)
  --new "Title / scope"           Create a document (no questions)
  --update-all                    Update every stale document
INDEX
Commands:
  (none)                          Update this document if it is due
  --show                          Show what this document is about
  --set FIELD VALUE               Change a field: subject, scope, audience, tone,
                                  budget, update_every_days
  --add intent|section VALUE      Add a search or a required section
  --remove intent|section VALUE   Remove one
ARTICLE
        return <<"HELP";
o-o: self-updating living documents

Usage: bash $file [COMMAND] [OPTIONS]

$commands  --sync                          Give every document in this folder this file's
                                  styles and code, plus oo.css if there is one
  --help, -h                      Show this help

Options:
  --force                         Update even if not due yet
  --model NAME                    Use a specific model (e.g. opus, sonnet, haiku)
  --agent NAME                    Agent to use (default: claude)
HELP
    }
}
exit OO::Main::run($0, @ARGV);
