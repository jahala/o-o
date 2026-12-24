# Work on a whole folder of documents. Only the folder itself, not subfolders.
package OO::Library {
    use strict; use warnings; use utf8;
    use File::Basename ();
    use POSIX ();

    sub siblings {
        my ($self) = @_;
        my $folder = File::Basename::dirname($self);
        opendir my $dir, $folder or die "cannot read $folder: $!\n";
        return map { "$folder/$_" } sort grep { /\.o-o\.html$/ && $_ ne File::Basename::basename($self) } readdir $dir;
    }

    # Returns [path, document] pairs, and names each file it cannot read.
    sub _articles {
        my ($self) = @_;
        my @articles;
        for my $path (siblings($self)) {
            my $doc = eval { OO::Document::load($path) };
            if (!$doc) { chomp(my $why = $@); print STDERR 'o-o: Skipping ' . OO::Document::name_of($path) . ": $why\n"; next }
            push @articles, [$path, $doc] if $doc->{meta}{kind} eq 'article';
        }
        return @articles;
    }

    sub rebuild {
        my ($self) = @_;
        my @entries = map {
            my ($path, $doc) = @$_;
            {
                file    => OO::Document::name_of($path),
                bytes   => -s $path,
                title   => $doc->{meta}{title},
                as_of   => $doc->{meta}{as_of} || '',
                version => $doc->{meta}{version},
                excerpt => $doc->{meta}{version} ? OO::Article::excerpt($doc->{article}, 160) : '',
            };
        } _articles($self);
        my $index = OO::Document::load($self);
        $index->{meta}{document_count} = @entries;
        $index->{meta}{last_scan} = POSIX::strftime('%Y-%m-%d %H:%M', localtime);
        ($index->{article} = OO::Page::listing(OO::Document::name_of($self), @entries)) =~ s/\n\z//;
        OO::Document::write_file($self, $index);
        return scalar @entries;
    }

    # Creates an unpopulated document beside $self and returns its path.
    sub create {
        my ($self, %given) = @_;
        my $slug = OO::Article::slug($given{title}) or die "the title needs at least one letter or digit\n";
        my $file = "$slug.o-o.html";
        my $path = File::Basename::dirname($self) . '/' . Encode::encode('UTF-8', $file);
        die "$file already exists\n" if -e $path;
        my $index = OO::Document::load($self);
        OO::Document::write_file($path, {
            (map { $_ => $index->{$_} } qw(css js program custom_css)),
            meta      => { kind => 'article', title => $given{title}, version => 0, as_of => '', update_every_days => 7 },
            contract  => OO::Contract::default_for(%given),
            sources   => { sources => [], facts => [] },
            changelog => { entries => [] },
            article   => OO::Page::stub($file),
        });
        return $path;
    }

    # Each document updates itself, so one failure leaves the others alone.
    # Returns the names that were updated and the names that failed.
    sub update_all {
        my ($self, $force, @options) = @_;
        my (@updated, @failed);
        for (_articles($self)) {
            my ($path, $doc) = @$_;
            my $name = OO::Document::name_of($path);
            if (!$force && !OO::Update::is_stale($doc->{meta}, OO::Update::today())) {
                print "o-o: $name is still fresh. Skipping.\n";
                next;
            }
            my $status = system 'bash', $path, '--force', @options;
            die "stopped\n" if $status & 127;
            push @{ $status ? \@failed : \@updated }, $name;
        }
        return (\@updated, \@failed);
    }

    # Gives every sibling this file's styles, script and program, plus oo.css if there is one.
    sub sync {
        my ($self) = @_;
        my $source = OO::Document::load($self);
        my $custom = File::Basename::dirname($self) . '/oo.css';
        $source->{custom_css} = -f $custom ? OO::Document::read_file($custom) =~ s/\n*\z/\n/r : undef;
        my (@synced, @failed);
        for my $path ($self, siblings($self)) {
            my $name = OO::Document::name_of($path);
            my $done = eval {
                my $doc = OO::Document::load($path);
                $doc->{$_} = $source->{$_} for qw(css js program custom_css);
                OO::Document::write_file($path, $doc);
                1;
            };
            print STDERR "o-o: Could not sync $name: $@" unless $done;
            push @{ $done ? \@synced : \@failed }, $name;
        }
        return (\@synced, \@failed);
    }
}
1;
