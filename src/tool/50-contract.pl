# The update contract: what a document is about and how it may be updated.
# These functions change the data they are given; the caller saves it.
package OO::Contract {
    use strict; use warnings; use utf8;

    my %FIELDS = (
        (map { $_ => { path => ['contract', 'identity', $_], valid => qr/\S/, expects => 'some text' } } qw(subject scope audience tone)),
        budget            => { path => [qw(contract budget max_cost_usd)], valid => qr/^(?=.*[1-9])\d+(\.\d+)?$/, expects => 'an amount in US dollars, such as 2.50' },
        update_every_days => { path => [qw(meta update_every_days)],       valid => qr/^[1-9]\d*$/,               expects => 'a whole number of days' },
    );
    my %LISTS = (intent => 'intents', section => 'required_sections');

    sub default_for {
        my (%given) = @_;
        my $year = 1900 + (localtime)[5];
        return {
            identity => {
                subject  => $given{title},
                scope    => $given{scope}    || $given{title},
                audience => $given{audience} || 'General readers',
                tone     => $given{tone}     || 'Informative, well-researched, accessible',
            },
            research => {
                intents           => ["$given{title} overview $year", "$given{title} recent developments", "$given{title} key facts history"],
                required_sections => ['Overview', 'Key Details', 'Recent Developments', 'References'],
                source_policy     => { prefer_domains => [], deny_domains => ['reddit.com', 'quora.com'] },
            },
            budget => { max_cost_usd => $given{budget} || '3.00' },
            images => {
                allow           => JSON::PP::true(),
                max_per_article => 8,
                max_file_kb     => 150,
                resize_max_px   => 800,
                prefer_sources  => ['official pages', 'wikimedia commons', 'press kits'],
                layout_guidance => 'fig-right for portraits/headshots, fig-full for diagrams/charts/group photos, fig-center for standalone photos, fig-left for logos/icons',
            },
        };
    }

    sub check_field {
        my ($key, $value) = @_;
        my $field = $FIELDS{$key} or die "unknown field '$key'. Settable: " . join(', ', sort keys %FIELDS) . "\n";
        die "$key must be $field->{expects}, not '$value'\n" unless $value =~ $field->{valid};
        return $field;
    }

    sub set {
        my ($doc, $key, $value) = @_;
        my @path = @{ check_field($key, $value)->{path} };
        my $last = pop @path;
        my $place = $doc;
        $place = $place->{$_} for @path;
        $place->{$last} = $value;
    }

    sub add {
        my ($doc, $kind, $value) = @_;
        my $list = _list($doc, $kind);
        die "the value must not be empty\n" unless $value =~ /\S/;
        die "that $kind is already there: $value\n" if grep { $_ eq $value } @$list;
        # References always closes an article.
        my $at = $kind eq 'section' && @$list && $list->[-1] eq 'References' ? $#$list : @$list;
        splice @$list, $at, 0, $value;
    }

    sub remove {
        my ($doc, $kind, $value) = @_;
        my $list = _list($doc, $kind);
        my @kept = grep { $_ ne $value } @$list;
        die "no such $kind: $value\n" if @kept == @$list;
        @$list = @kept;
    }

    sub _list {
        my ($doc, $kind) = @_;
        my $name = $LISTS{$kind} or die "unknown list '$kind'. Use: intent, section\n";
        return $doc->{contract}{research}{$name} ||= [];
    }

    sub summary {
        my ($doc) = @_;
        my ($meta, $contract) = @$doc{qw(meta contract)};
        my @lines = (
            ['Title',        $meta->{title}],
            ['Version',      $meta->{version}],
            ['Last updated', $meta->{as_of} || 'never'],
            ['Update every', "$meta->{update_every_days} days"],
            [],
            (map { [ucfirst $_, $contract->{identity}{$_}] } qw(subject scope audience tone)),
            ['Budget', sprintf '$%.2f', $contract->{budget}{max_cost_usd}],
        );
        my $text = join '', map { @$_ ? sprintf("  %-18s %s\n", "$_->[0]:", $_->[1] // '') : "\n" } @lines;
        for (['Research intents', 'intents'], ['Required sections', 'required_sections']) {
            my ($label, $name) = @$_;
            my @items = @{ $contract->{research}{$name} || [] } or next;
            $text .= "\n  $label:\n" . join '', map { "    - $_\n" } @items;
        }
        return $text;
    }
}
1;
