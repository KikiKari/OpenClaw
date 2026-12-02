#!/usr/bin/perl
# abstraction-provenance: {"artifact_sha256": "fc332997fa6b5b81a0ebf27ad8d9f5e588d088e5dd702a55f013a67c514e2d26", "source_sha256": "e290d06e27f18dbd9a54def6168fe32ba54f3cdb01ec2175510727f412ff6a70", "target_language": "perl5"}
# check-docs-i18n-glossary.mjs — portiert nach perl5
# Quelle: javascript, workspace@local:skills/github-clones/openclaw/scripts/check-docs-i18n-glossary.mjs
# Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

use strict;
use warnings;
use utf8;
use File::Spec;
use Cwd;
use JSON::PP;
use IPC::Run3;

binmode(STDOUT, ':encoding(UTF-8)');
binmode(STDERR, ':encoding(UTF-8)');

my $ROOT = getcwd();
my $GLOSSARY_PATH = File::Spec->catfile($ROOT, 'docs', '.i18n', 'glossary.zh-CN.json');
my $DOC_FILE_RE = qr{^docs/(?!zh-CN/).+\.(md|mdx)$}i;
my $LIST_ITEM_LINK_RE = qr{^\s*(?:[-*]|\d+\.)\s+\[([^\]]+)\]\((\/[^)]+)\)};
my $MAX_TITLE_WORDS = 8;
my $MAX_LABEL_WORDS = 6;
my $MAX_TERM_LENGTH = 80;

sub parse_args {
    my @argv = @_;
    my %args = (base => '', head => '');
    
    for (my $i = 0; $i < @argv; $i++) {
        if ($argv[$i] eq '--base') {
            $args{base} = $argv[$i + 1] // '';
            $i++;
            next;
        }
        if ($argv[$i] eq '--head') {
            $args{head} = $argv[$i + 1] // '';
            $i++;
        }
    }
    
    return %args;
}

sub run_git {
    my @args = @_;
    my ($stdout, $stderr);
    run3(['git', @args], \undef, \$stdout, \$stderr);
    if ($?) {
        die "git command failed: $stderr";
    }
    chomp $stdout;
    return $stdout;
}

sub resolve_base {
    my $explicit_base = shift;
    
    if ($explicit_base) {
        return $explicit_base;
    }
    
    my $env_base = $ENV{DOCS_I18N_GLOSSARY_BASE};
    if ($env_base && $env_base =~ /\S/) {
        $env_base =~ s/^\s+|\s+$//g;
        return $env_base if $env_base;
    }
    
    for my $candidate (qw(origin/main fork/main main)) {
        eval {
            return run_git('merge-base', $candidate, 'HEAD');
        };
        if ($@) {
            # Try the next candidate
        }
    }
    
    return '';
}

sub list_changed_docs {
    my ($base, $head) = @_;
    my @args = ('diff', '--name-only', '--diff-filter=ACMR', $base);
    push @args, $head if $head;
    push @args, '--', 'docs';
    
    my $output = run_git(@args);
    my @lines = split /\n/, $output;
    return grep { /$DOC_FILE_RE/ } map { s/^\s+|\s+$//gr } @lines;
}

sub load_glossary_sources {
    open my $fh, '<:encoding(UTF-8)', $GLOSSARY_PATH or die "Cannot open $GLOSSARY_PATH: $!";
    my $json_text = do { local $/; <$fh> };
    close $fh;
    
    my $json = JSON::PP->new;
    my $entries = $json->decode($json_text);
    
    my %sources;
    for my $entry (@$entries) {
        my $source = $entry->{source} // '';
        $source =~ s/^\s+|\s+$//g;
        $sources{$source} = 1 if $source;
    }
    return \%sources;
}

sub contains_latin {
    my $text = shift;
    return $text =~ /[A-Za-z]/;
}

sub word_count {
    my $text = shift;
    $text =~ s/^\s+|\s+$//g;
    return scalar grep { length } split /\s+/, $text;
}

sub unquote_scalar {
    my $raw = shift;
    my $value = $raw;
    $value =~ s/^\s+|\s+$//g;
    
    if (($value =~ /^".*"$/ || $value =~ /^'.*'$/) && length($value) >= 2) {
        $value = substr($value, 1, -1);
        $value =~ s/^\s+|\s+$//g;
    }
    return $value;
}

sub is_glossary_candidate {
    my ($term, $max_words) = @_;
    
    return 0 unless defined $term && length $term;
    return 0 unless contains_latin($term);
    return 0 if $term =~ /`/;
    return 0 if length($term) > $MAX_TERM_LENGTH;
    return word_count($term) <= $max_words;
}

sub read_git_file {
    my ($base, $rel_path) = @_;
    eval {
        return run_git('show', "$base:$rel_path");
    };
    return '' if $@;
}

sub extract_terms {
    my ($file, $text) = @_;
    my %terms;
    my @lines = split /\n/, $text;
    
    if (@lines && $lines[0] =~ /^\s*---\s*$/) {
        for my $index (1 .. $#lines) {
            my $line = $lines[$index];
            last if $line =~ /^\s*---\s*$/;
            
            if ($line =~ /^title:\s*(.+?)\s*$/) {
                my $title = unquote_scalar($1);
                if (is_glossary_candidate($title, $MAX_TITLE_WORDS)) {
                    $terms{$title} = {
                        file => $file,
                        line => $index + 1,
                        kind => 'title',
                        term => $title
                    };
                }
                last;
            }
        }
    }
    
    for my $index (0 .. $#lines) {
        if ($lines[$index] =~ /$LIST_ITEM_LINK_RE/) {
            my $label = $1;
            $label =~ s/^\s+|\s+$//g;
            
            next unless is_glossary_candidate($label, $MAX_LABEL_WORDS);
            next if exists $terms{$label};
            
            $terms{$label} = {
                file => $file,
                line => $index + 1,
                kind => 'link label',
                term => $label
            };
        }
    }
    
    return \%terms;
}

sub main {
    my %args = parse_args(@ARGV);
    my $base = resolve_base($args{base});
    
    if (!$base) {
        warn "docs:check-i18n-glossary: no merge base found; skipping glossary coverage check.\n";
        exit 0;
    }
    
    my @changed_docs = list_changed_docs($base, $args{head});
    exit 0 if !@changed_docs;
    
    my $glossary = load_glossary_sources();
    my @missing;
    
    for my $rel_path (@changed_docs) {
        my $abs_path = File::Spec->catfile($ROOT, $rel_path);
        next unless -f $abs_path;
        
        open my $fh, '<:encoding(UTF-8)', $abs_path or next;
        my $content = do { local $/; <$fh> };
        close $fh;
        
        my $current_terms = extract_terms($rel_path, $content);
        my $base_terms = extract_terms($rel_path, read_git_file($base, $rel_path));
        
        for my $term (keys %$current_terms) {
            next if exists $base_terms->{$term};
            next if exists $glossary->{$term};
            push @missing, $current_terms->{$term};
        }
    }
    
    exit 0 if !@missing;
    
    print STDERR "docs:check-i18n-glossary: missing zh-CN glossary entries for changed doc labels:\n";
    for my $match (@missing) {
        print STDERR "- $match->{file}:$match->{line} $match->{kind} \"$match->{term}\"\n";
    }
    print STDERR "\n";
    print STDERR "Add exact source terms to docs/.i18n/glossary.zh-CN.json before rerunning docs-i18n.\n";
    print STDERR "Checked changed English docs relative to $base.\n";
    exit 1;
}

main();
