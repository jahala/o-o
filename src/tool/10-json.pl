# JSON as it is stored inside a document: stable key order, real numbers, and
# no "<", so a value can never close the <script> element that holds it.
package OO::Json {
    use strict; use warnings; use utf8;
    use JSON::PP ();

    my @KEY_ORDER = qw(
        kind title version as_of update_every_days document_count last_scan
        identity subject scope audience tone guidance
        research intents required_sections source_policy prefer_domains deny_domains
        budget max_cost_usd
        images allow max_per_article max_file_kb resize_max_px prefer_sources layout_guidance
        id url tier accessed note entries timestamp summary model cost_usd seconds
        sources facts
    );
    my %RANK; @RANK{@KEY_ORDER} = (0 .. $#KEY_ORDER);

    my %NUMERIC = map { $_ => 1 } qw(
        version update_every_days document_count max_cost_usd
        max_per_article max_file_kb resize_max_px cost_usd seconds
    );

    sub decode { my ($text) = @_; return JSON::PP->new->decode($text) }

    sub encode {
        my ($data) = @_;
        my $json = JSON::PP->new->indent->indent_length(2)->space_after->sort_by(sub {
            ($RANK{$JSON::PP::a} // 999) <=> ($RANK{$JSON::PP::b} // 999)
                or $JSON::PP::a cmp $JSON::PP::b;
        });
        my $text = $json->encode(_with_numbers($data));
        $text =~ s/</\\u003c/g;
        return $text;
    }

    # Perl turns a number into a string as soon as it is printed once.
    sub _with_numbers {
        my ($data) = @_;
        return [map { _with_numbers($_) } @$data] if ref $data eq 'ARRAY';
        return $data unless ref $data eq 'HASH';
        return { map {
            my $value = $data->{$_};
            $_ => $NUMERIC{$_} && defined $value && !ref $value ? $value + 0 : _with_numbers($value);
        } keys %$data };
    }
}
1;
