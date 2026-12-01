#!/usr/bin/perl
# abstraction-provenance: {"artifact_sha256": "031e38e746078cb0fae4fa4f83082d79b85c537fe5281f0eec64d0061f8b4021", "source_sha256": "51ab4d0a9d189c9eda9b410805bf753ea3df4406b70d58c8757e52b4551325b6", "target_language": "perl5"}
# docs-sync-publish.mjs — portiert nach perl5
# Quelle: javascript, workspace@local:skills/github-clones/openclaw/scripts/docs-sync-publish.mjs
# Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

use strict;
use warnings;
use utf8;
use File::Spec;
use File::Path qw(make_path);
use File::Copy;
use Cwd qw(abs_path);
use JSON;
use Encode qw(decode_utf8);

# Konstanten definieren
my $HERE = dirname(__FILE__);
my $ROOT = abs_path(File::Spec->catdir($HERE, '..'));
my $SOURCE_DOCS_DIR = File::Spec->catdir($ROOT, 'docs');
my $SOURCE_CONFIG_PATH = File::Spec->catfile($SOURCE_DOCS_DIR, 'docs.json');

my @GENERATED_LOCALES = (
    {
        language => 'zh-Hans',
        dir => 'zh-CN',
        navFile => 'zh-Hans-navigation.json',
        tmFile => 'zh-CN.tm.jsonl',
        navMode => 'overlay',
    },
    {
        language => 'ja',
        dir => 'ja-JP',
        navFile => 'ja-navigation.json',
        tmFile => 'ja-JP.tm.jsonl',
        navMode => 'clone-en',
    },
    {
        language => 'es',
        dir => 'es',
        navFile => 'es-navigation.json',
        tmFile => 'es.tm.jsonl',
        navMode => 'clone-en',
    },
    {
        language => 'pt-BR',
        dir => 'pt-BR',
        navFile => 'pt-BR-navigation.json',
        tmFile => 'pt-BR.tm.jsonl',
        navMode => 'clone-en',
    },
    {
        language => 'ko',
        dir => 'ko',
        navFile => 'ko-navigation.json',
        tmFile => 'ko.tm.jsonl',
        navMode => 'clone-en',
    },
    {
        language => 'de',
        dir => 'de',
        navFile => 'de-navigation.json',
        tmFile => 'de.tm.jsonl',
        navMode => 'clone-en',
    },
    {
        language => 'fr',
        dir => 'fr',
        navFile => 'fr-navigation.json',
        tmFile => 'fr.tm.jsonl',
        navMode => 'clone-en',
    },
    {
        language => 'ar',
        dir => 'ar',
        navFile => 'ar-navigation.json',
        tmFile => 'ar.tm.jsonl',
        navMode => 'clone-en',
    },
    {
        language => 'it',
        dir => 'it',
        navFile => 'it-navigation.json',
        tmFile => 'it.tm.jsonl',
        navMode => 'clone-en',
    },
    {
        language => 'tr',
        dir => 'tr',
        navFile => 'tr-navigation.json',
        tmFile => 'tr.tm.jsonl',
        navMode => 'clone-en',
    },
    {
        language => 'uk',
        dir => 'uk',
        navFile => 'uk-navigation.json',
        tmFile => 'uk.tm.jsonl',
        navMode => 'clone-en',
    },
    {
        language => 'id',
        dir => 'id',
        navFile => 'id-navigation.json',
        tmFile => 'id.tm.jsonl',
        navMode => 'clone-en',
    },
    {
        language => 'pl',
        dir => 'pl',
        navFile => 'pl-navigation.json',
        tmFile => 'pl.tm.jsonl',
        navMode => 'clone-en',
    },
);

sub dirname {
    my ($path) = @_;
    $path =~ s/\/[^\/]*$//;
    return $path;
}

sub parse_args {
    my (@argv) = @_;
    my %args = (
        target => '',
        sourceRepo => '',
        sourceSha => '',
    );

    for (my $index = 0; $index < @argv; $index++) {
        my $part = $argv[$index];
        if ($part eq '--target') {
            $args{target} = $argv[$index + 1] // '';
            $index++;
        } elsif ($part eq '--source-repo') {
            $args{sourceRepo} = $argv[$index + 1] // '';
            $index++;
        } elsif ($part eq '--source-sha') {
            $args{sourceSha} = $argv[$index + 1] // '';
            $index++;
        } else {
            die "unknown arg: $part\n";
        }
    }

    if (!$args{target}) {
        die "missing --target\n";
    }

    return \%args;
}

sub run_cmd {
    my ($command, $args_ref, $options_ref) = @_;
    $options_ref //= {};

    my @cmd_parts = ($command, @$args_ref);
    system(@cmd_parts) == 0 or die "Command failed: $command\n";
}

sub ensure_dir {
    my ($dir_path) = @_;
    make_path($dir_path) or die "Failed to create directory $dir_path: $!\n";
}

sub read_json {
    my ($file_path) = @_;
    open(my $fh, '<:encoding(UTF-8)', $file_path) or die "Cannot open $file_path: $!\n";
    local $/;
    my $content = <$fh>;
    close($fh);
    my $json = JSON->new->utf8;
    return $json->decode($content);
}

sub write_json {
    my ($file_path, $value) = @_;
    my $dir_name = dirname($file_path);
    ensure_dir($dir_name);
    my $json = JSON->new->utf8->pretty->canonical;
    my $content = $json->encode($value) . "\n";
    open(my $fh, '>:encoding(UTF-8)', $file_path) or die "Cannot write to $file_path: $!\n";
    print $fh $content;
    close($fh);
}

sub prefix_locale_page {
    my ($entry, $locale_dir) = @_;

    if (ref($entry) eq '') {
        return "$locale_dir/$entry";
    } elsif (ref($entry) eq 'ARRAY') {
        my @result;
        for my $item (@$entry) {
            push @result, prefix_locale_page($item, $locale_dir);
        }
        return \@result;
    } elsif (ref($entry) ne 'HASH') {
        return $entry;
    }

    my %clone = %$entry;
    if (exists $clone{page} && ref($clone{page}) eq '') {
        $clone{page} = "$locale_dir/$clone{page}";
    }
    if (exists $clone{pages} && ref($clone{pages}) eq 'ARRAY') {
        my @pages;
        for my $item (@{$clone{pages}}) {
            push @pages, prefix_locale_page($item, $locale_dir);
        }
        $clone{pages} = \@pages;
    }
    return \%clone;
}

sub clone_english_language_nav {
    my ($english_nav, $locale) = @_;

    if (!$english_nav) {
        die "docs/docs.json is missing navigation.languages.en\n";
    }

    my %result = %$english_nav;
    $result{language} = $locale->{language};

    if (exists $result{tabs} && ref($result{tabs}) eq 'ARRAY') {
        my @tabs;
        for my $tab (@{$result{tabs}}) {
            my %tab_clone = %$tab;
            if (exists $tab_clone{pages} && ref($tab_clone{pages}) eq 'ARRAY') {
                my @pages;
                for my $entry (@{$tab_clone{pages}}) {
                    push @pages, prefix_locale_page($entry, $locale->{dir});
                }
                $tab_clone{pages} = \@pages;
            }
            if (exists $tab_clone{groups} && ref($tab_clone{groups}) eq 'ARRAY') {
                my @groups;
                for my $group (@{$tab_clone{groups}}) {
                    my %group_clone = %$group;
                    if (exists $group_clone{pages} && ref($group_clone{pages}) eq 'ARRAY') {
                        my @pages;
                        for my $entry (@{$group_clone{pages}}) {
                            push @pages, prefix_locale_page($entry, $locale->{dir});
                        }
                        $group_clone{pages} = \@pages;
                    }
                    push @groups, \%group_clone;
                }
                $tab_clone{groups} = \@groups;
            }
            push @tabs, \%tab_clone;
        }
        $result{tabs} = \@tabs;
    }

    return \%result;
}

sub compose_locale_nav {
    my ($locale, $english_nav) = @_;

    if ($locale->{navMode} eq 'clone-en') {
        return clone_english_language_nav($english_nav, $locale);
    }
    my $nav_file_path = File::Spec->catfile($SOURCE_DOCS_DIR, '.i18n', $locale->{navFile});
    return read_json($nav_file_path);
}

sub compose_docs_config {
    my $source_config = read_json($SOURCE_CONFIG_PATH);
    my $languages = $source_config->{navigation}->{languages};

    if (ref($languages) ne 'ARRAY') {
        die "docs/docs.json is missing navigation.languages\n";
    }

    my $english_nav;
    for my $entry (@$languages) {
        if ($entry->{language} eq 'en') {
            $english_nav = $entry;
            last;
        }
    }

    my %generated_language_set;
    for my $entry (@GENERATED_LOCALES) {
        $generated_language_set{$entry->{language}} = 1;
    }

    my @without_generated;
    for my $entry (@$languages) {
        if (!exists $generated_language_set{$entry->{language}}) {
            push @without_generated, $entry;
        }
    }

    my $en_index = -1;
    for (my $i = 0; $i < @without_generated; $i++) {
        if ($without_generated[$i]->{language} eq 'en') {
            $en_index = $i;
            last;
        }
    }

    my @generated;
    for my $entry (@GENERATED_LOCALES) {
        push @generated, compose_locale_nav($entry, $english_nav);
    }

    if ($en_index == -1) {
        push @without_generated, @generated;
    } else {
        splice(@without_generated, $en_index + 1, 0, @generated);
    }

    my %result = %$source_config;
    $result{navigation}{languages} = \@without_generated;
    return \%result;
}

sub sync_docs_tree {
    my ($target_root) = @_;
    my $target_docs_dir = File::Spec->catdir($target_root, 'docs');
    ensure_dir($target_docs_dir);

    my @locale_filters;
    for my $entry (@GENERATED_LOCALES) {
        push @locale_filters, '--filter', "P $entry->{dir}/";
        push @locale_filters, '--filter', "P .i18n/$entry->{tmFile}";
        push @locale_filters, '--exclude', "$entry->{dir}/";
        push @locale_filters, '--exclude', ".i18n/$entry->{tmFile}";
    }

    my @rsync_args = (
        '-a',
        '--delete',
        '--filter',
        'P .i18n/README.md',
        '--exclude',
        '.i18n/README.md',
        @locale_filters,
        "$SOURCE_DOCS_DIR/",
        "$target_docs_dir/"
    );

    run_cmd('rsync', \@rsync_args);

    for my $locale (@GENERATED_LOCALES) {
        my $source_tm_path = File::Spec->catfile($SOURCE_DOCS_DIR, '.i18n', $locale->{tmFile});
        my $target_tm_path = File::Spec->catfile($target_docs_dir, '.i18n', $locale->{tmFile});
        if (!-e $target_tm_path && -e $source_tm_path) {
            my $dir_name = dirname($target_tm_path);
            ensure_dir($dir_name);
            copy($source_tm_path, $target_tm_path) or die "Copy failed: $!\n";
        }
    }

    my $config = compose_docs_config();
    write_json(File::Spec->catfile($target_docs_dir, 'docs.json'), $config);
}

sub write_sync_metadata {
    my ($target_root, $args) = @_;
    my %metadata = (
        repository => $args->{sourceRepo} // '',
        sha => $args->{sourceSha} // '',
        syncedAt => scalar(localtime()),
    );
    $metadata{syncedAt} =~ s/\s+/T/g;
    $metadata{syncedAt} .= 'Z';
    my $meta_dir = File::Spec->catdir($target_root, '.openclaw-sync');
    ensure_dir($meta_dir);
    write_json(File::Spec->catfile($meta_dir, 'source.json'), \%metadata);
}

sub main {
    my $args = parse_args(@ARGV);
    my $target_root = abs_path($args->{target});

    if (!-d $target_root) {
        die "target does not exist: $target_root\n";
    }

    sync_docs_tree($target_root);
    write_sync_metadata($target_root, $args);
}

main();
