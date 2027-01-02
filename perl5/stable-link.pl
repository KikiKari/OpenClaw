#!/usr/bin/perl
# abstraction-provenance: {"artifact_sha256": "0777682047c244c9a0edd17c619505c0b6b5a9c03c816f829872750698c730fc", "source_sha256": "5303d16be9ab19b5c3a401f4b0f13e29f996cffe171a921482cee70561984e6e", "target_language": "perl5"}
# stable-link.js — portiert nach perl5
# Quelle: javascript, Manager: stable-link.js
# Erzeugt: 2027-01-02 durch ABSTRACTIONS_MANAGER.py

use strict;
use warnings;
use Getopt::Long;
use File::Path qw(make_path);
use Exception::Class (
    'StableLink::Error' => {
        description => 'Error in stable-link processing',
    },
);

my $HTML_BASE_URL = "https://docs.twisted.org/en/stable/api/";

my $pathname;
my $html_file;
my $base_url = $HTML_BASE_URL;
GetOptions(
    'pathname=s' => \$pathname,
    'html=s'     => \$html_file,
    'base-url=s' => \$base_url,
) or die "Usage: $0 --pathname=PATH [--html=FILE] [--base-url=URL]\n";

die "Missing --pathname\n" unless defined $pathname;

my $html;
if (defined $html_file) {
    open my $fh, '<', $html_file or die "Cannot open $html_file: $!";
    local $/;
    $html = <$fh>;
    close $fh;
} else {
    local $/;
    $html = <STDIN>;
}

# If the documentation isn't stable or latest, insert a stable link
if (index($pathname, '/stable/') == -1 && index($pathname, '/latest/') == -1) {
    # Give the user a link to this page, but in the stable version of the docs.
    my $url = $pathname;
    my $filename = substr($url, rindex($url, '/') + 1);
    # And make it visible
    $html = modify_element_by_id($html, 'current-docs-container', sub {
        my ($tag) = @_;
        return set_style_display_block($tag);
    });
    $html = modify_element_by_id($html, 'current-docs-link', sub {
        my ($tag) = @_;
        return set_href($tag, $base_url . $filename);
    });
}

print $html;

sub modify_element_by_id {
    my ($html, $id, $callback) = @_;
    my $found = 0;
    my $result = $html;
    my $pattern = qr{
        <
        ([a-zA-Z][a-zA-Z0-9]*)
        \b
        (?:
            [^>]*
            \bid\s*=\s*["']\Q$id\E["']
            [^>]*
        )
        >
    }x;
    if ($result =~ $pattern) {
        my $tag = $&;
        my $new_tag = $callback->($tag);
        $result =~ s/\Q$tag\E/$new_tag/;
        $found = 1;
    }
    unless ($found) {
        StableLink::Error->throw("Element with id '$id' not found");
    }
    return $result;
}

sub set_href {
    my ($tag, $href) = @_;
    if ($tag =~ /\bhref\s*=\s*(["'])(.*?)\1/s) {
        $tag =~ s/\bhref\s*=\s*(["']).*?\1/href="$href"/s;
    } else {
        $tag =~ s/(\s*>)$/ href="$href"$1/;
    }
    return $tag;
}

sub set_style_display_block {
    my ($tag) = @_;
    my $style;
    if ($tag =~ /\bstyle\s*=\s*(["'])(.*?)\1/s) {
        $style = $2;
        $style =~ s/(?:^|;)\s*display\s*:\s*[^;]*//g;
        $style =~ s/^\s*;\s*//;
        $style =~ s/\s*;\s*$//;
        if ($style ne '') {
            $style .= '; ';
        }
        $style .= 'display: block';
        $tag =~ s/\bstyle\s*=\s*(["']).*?\1/style="$style"/s;
    } else {
        $tag =~ s/(\s*>)$/ style="display: block"$1/;
    }
    return $tag;
}
