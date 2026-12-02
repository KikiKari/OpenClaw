#!/usr/bin/env perl
# abstraction-provenance: {"artifact_sha256": "089e97d5c8f644b52c6f78d00a83a5f852cd2a79903b618ea080ec8ca47d7340", "source_sha256": "96e8663e926f71c6b1a355b794bf7ff5344b02ff0653455b4248fc26545b5836", "target_language": "perl5"}
# OnboardingandProjects_canvablock.html — portiert nach perl5
# Quelle: html, Onboarding@main:docs/appendix/claude-cowork/OnboardingandProjects_canvablock.html
# Erzeugt: 2026-12-02 durch ABSTRACTIONS_MANAGER.py

use strict;
use warnings;
use HTML::TreeBuilder;
use HTML::Element;
use JSON;
use File::Basename;

my $filename = shift or die "Usage: $0 output_filename\n";

my $doc = HTML::TreeBuilder->new;
$doc->parse_file(__FILE__);

my $html_content = do {
    local $/;
    open my $fh, '<', __FILE__;
    <$fh>;
};

my ($html_part) = $html_content =~ /----- Beginn OnboardingandProjects_canvablock\.html -----(.*)----- Ende OnboardingandProjects_canvablock\.html -----/s;

open my $out, '>', $filename or die "Cannot open $filename: $!";
print $out $html_part;
close $out;

print "HTML content written to $filename\n";
