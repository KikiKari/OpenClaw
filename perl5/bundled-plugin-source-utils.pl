#!/usr/bin/perl
# abstraction-provenance: {"artifact_sha256": "b95465560026ab83abcfbeb91bdbb914e65a1169b0ceeea91c837b91aaad3330", "source_sha256": "2d35fb0177cdd721585255bbae6415badcc488d34a5deef965207b8fd1e561ad", "target_language": "perl5"}
# bundled-plugin-source-utils.mjs — portiert nach perl5
# Quelle: javascript, workspace@local:skills/github-clones/openclaw/scripts/lib/bundled-plugin-source-utils.mjs
# Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

use strict;
use warnings;
use Cwd qw(abs_path);
use File::Spec;
use JSON;

sub read_if_exists {
    my ($file_path) = @_;
    eval {
        open my $fh, '<:encoding(UTF-8)', $file_path or die "Cannot open $file_path: $!";
        my $content = do { local $/; <$fh> };
        close $fh;
        return $content;
    };
    return undef if $@;
}

sub collect_bundled_plugin_sources {
    my (%params) = @_;
    my $repo_root = $params{repoRoot} ? abs_path($params{repoRoot}) : abs_path('.');
    my $extensions_root = File::Spec->catdir($repo_root, 'extensions');
    
    unless (-d $extensions_root) {
        return [];
    }
    
    my $require_package_json = $params{requirePackageJson} // 0;
    my @entries;
    
    opendir(my $dh, $extensions_root) or die "Cannot opendir $extensions_root: $!";
    my @dirs = grep { -d File::Spec->catdir($extensions_root, $_) } readdir($dh);
    closedir $dh;
    
    for my $dir_name (sort @dirs) {
        my $plugin_dir = File::Spec->catdir($extensions_root, $dir_name);
        my $manifest_path = File::Spec->catfile($plugin_dir, 'openclaw.plugin.json');
        my $package_json_path = File::Spec->catfile($plugin_dir, 'package.json');
        
        unless (-f $manifest_path) {
            next;
        }
        
        if ($require_package_json && !-f $package_json_path) {
            next;
        }
        
        my $manifest_content = read_if_exists($manifest_path);
        my $manifest = $manifest_content ? decode_json($manifest_content) : undef;
        
        my %entry = (
            dirName => $dir_name,
            pluginDir => $plugin_dir,
            manifestPath => $manifest_path,
            manifest => $manifest
        );
        
        if (-f $package_json_path) {
            my $package_json_content = read_if_exists($package_json_path);
            $entry{packageJsonPath} = $package_json_path;
            $entry{packageJson} = $package_json_content ? decode_json($package_json_content) : undef;
        }
        
        push @entries, \%entry;
    }
    
    return \@entries;
}

1;
