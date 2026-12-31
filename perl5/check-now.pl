#!/usr/bin/env perl
# abstraction-provenance: {"artifact_sha256": "3c5b502aec798ca3c889e4abbf11adff2dbe88fbcb2f1a84232fcfcdb94116c1", "source_sha256": "aba9e4133d8c25ec468afdd7084ad0ebd41e058279a5f476f96412f6ab86f87f", "target_language": "perl5"}
# check-now.js — portiert nach perl5
# Quelle: javascript, Manager: check-now.js
# Erzeugt: 2026-12-31 durch ABSTRACTIONS_MANAGER.py

use strict;
use warnings;

use utf8;
use Encode;
use Getopt::Long;
use constant {
    DEFAULT_USERNAME => 'example_creator',
};

# @deprecated Legacy API probe. Not a canonical Live-status signal.
# See /home/openclaw/.openclaw/workspace/TIKTOK-CURRENT.md.

our $username = shift @ARGV;
$username //= DEFAULT_USERNAME;
$username =~ s/^\@+//;

sub main
{
    my $username = shift @_;

    my $connection = WebcastPushConnection->new($username);

    my $url = get_stream_url($connection);

    if ($url)
    {
        print "FLV_URL: $url->{flv_url} || NOT_FOUND\n";
        print "HLS_URL: $url->{hls_url} || NOT_FOUND\n";
        print "RTMP_URL: $url->{rtmp_url} || NOT_FOUND\n";
    }
    else
    {
        print "OFFLINE\n";
    }

    exit 0;
}

sub get_stream_url
{
    my ($connection) = @_;

    my $state = $connection->get_room_info();

    if ($state->{is_live} && $state->{stream_url})
    {
        return $state->{stream_url};
    }
    else
    {
        return undef;
    }
}

main($username);
