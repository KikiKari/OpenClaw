#!/usr/bin/perl
# abstraction-provenance: {"artifact_sha256": "6498ea9842610cb827a4673dfb856acd69eb514f578b3a505ee20d5c400200ba", "source_sha256": "bd1408a3d37597ed2c41b37fe2104f806ee5ea009396e16c58748eb01356bfb6", "target_language": "perl5"}
# tm.go — portiert nach perl5
# Quelle: go, workspace@local:skills/github-clones/openclaw/scripts/docs-i18n/tm.go
# Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

use strict;
use warnings;
use JSON qw(decode_json encode_json);
use File::Basename qw(dirname);
use File::Path qw(make_path);

package TMEntry {
    sub new {
        my ($class, $data) = @_;
        my $self = $data // {};
        bless $self, $class;
        return $self;
    }

    sub AUTOLOAD {
        my ($self, $value) = @_;
        our $AUTOLOAD;
        (my $field = $AUTOLOAD) =~ s/.*://;
        if (@_ == 2) {
            $self->{$field} = $value;
        }
        return $self->{$field};
    }

    sub DESTROY {}
}

package TranslationMemory {
    sub new {
        my ($class, $path) = @_;
        my $self = {
            path => $path,
            entries => {},
        };
        bless $self, $class;
        return $self;
    }

    sub LoadTranslationMemory {
        my ($class, $path) = @_;
        my $tm = $class->new($path);
        open my $fh, '<', $path or do {
            return $tm if $!{ENOENT};
            die "Cannot open $path: $!";
        };

        while (my $line = <$fh>) {
            chomp $line;
            next unless $line =~ /\S/;
            my $entry_data = eval { decode_json($line) };
            if ($@) {
                die "translation memory decode failed: $@";
            }
            my $entry = TMEntry->new($entry_data);
            if ($entry->CacheKey && defined $entry->Translated && $entry->Translated =~ /\S/) {
                $tm->{entries}{$entry->CacheKey} = $entry;
            }
        }
        close $fh;
        return $tm;
    }

    sub Get {
        my ($self, $cacheKey) = @_;
        my $entry = $self->{entries}{$cacheKey};
        return (undef, 0) unless $entry;
        return (undef, 0) unless defined $entry->Translated && $entry->Translated =~ /\S/;
        return ($entry, 1);
    }

    sub Put {
        my ($self, $entry) = @_;
        return unless $entry->CacheKey;
        $self->{entries}{$entry->CacheKey} = $entry;
    }

    sub Save {
        my ($self) = @_;
        return unless $self->{path};
        my $dir = dirname($self->{path});
        make_path($dir) or die "Failed to create directory $dir: $!" unless -d $dir;

        my $tmpPath = $self->{path} . ".tmp";
        open my $fh, '>', $tmpPath or die "Cannot create $tmpPath: $!";

        my @keys = sort keys %{$self->{entries}};
        for my $key (@keys) {
            my $entry = $self->{entries}{$key};
            my $payload = encode_json($entry);
            print $fh "$payload\n" or die "Write error: $!";
        }
        close $fh or die "Close error: $!";
        rename $tmpPath, $self->{path} or die "Rename failed: $!";
    }
}

1;
