#!/usr/bin/perl
# abstraction-provenance: {"artifact_sha256": "e95fd9990e0a54d6132a3b3098f627ad8d8a924bd1877229e0e0ea1493858f9e", "source_sha256": "5826d57477404d40d10bccd3a144f22f3f46ce4897073fa71d1d3868edfe8719", "target_language": "perl5"}
# format-generated-module.mjs — portiert nach perl5
# Quelle: javascript, workspace@local:skills/github-clones/openclaw/scripts/lib/format-generated-module.mjs
# Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

use strict;
use warnings;
use File::Temp qw(tempdir);
use File::Spec;
use Cwd qw(abs_path);
use IPC::Run3;

sub formatGeneratedModule {
    my ($source, $options) = @_;
    my $repoRoot = $options->{repoRoot};
    my $outputPath = $options->{outputPath};
    my $errorLabel = $options->{errorLabel};

    my $resolvedRepoRoot = abs_path($repoRoot);
    my $relativePath = File::Spec->abs2rel($outputPath, $resolvedRepoRoot);
    my $resolvedOutputPath = File::Spec->rel2abs($relativePath, $resolvedRepoRoot);

    my $directFormatterPath = File::Spec->catfile($resolvedRepoRoot, "node_modules", ".bin", "oxfmt");
    my $useDirectFormatter = ($^O ne "MSWin32") && (-e $directFormatterPath);
    my $command = $useDirectFormatter ? $directFormatterPath : "pnpm";

    my $tempDir = tempdir("openclaw-generated-format-XXXXXX", CLEANUP => 1, TMPDIR => 1);
    my ($volume, $directories, $filename) = File::Spec->splitpath($resolvedOutputPath);
    my $tempOutputPath = File::Spec->catfile($tempDir, $filename);

    eval {
        open(my $fh, '>', $tempOutputPath) or die "Could not open file '$tempOutputPath' $!";
        print $fh $source;
        close $fh;

        my @args;
        if ($useDirectFormatter) {
            @args = ("--write", $tempOutputPath);
        } else {
            @args = ("exec", "oxfmt", "--write", $tempOutputPath);
        }

        my ($stdout, $stderr, $exit_code);
        if ($^O eq "MSWin32") {
            run3([$command, @args], undef, \$stdout, \$stderr);
            $exit_code = $? >> 8;
        } else {
            run3([$command, @args], undef, \$stdout, \$stderr);
            $exit_code = $?;
        }

        if ($exit_code != 0) {
            my $details = $stderr || $stdout || "unknown formatter failure";
            chomp($details);
            die "failed to format generated $errorLabel: $details";
        }

        open(my $in, '<', $tempOutputPath) or die "Could not open file '$tempOutputPath' $!";
        my $content = do { local $/; <$in> };
        close($in);
        return $content;
    };
    if ($@) {
        die $@;
    }
}
1;
