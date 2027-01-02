#!/usr/bin/env perl
# abstraction-provenance: {"artifact_sha256": "5a2ccd4ee4a3d728fa2684614649d609e2217c4fdc70c7b79a7ef18d6007863a", "source_sha256": "d91713a900200e3773a7b2c425144709a475cdd54c2f600ae9e5b91cc6ada258", "target_language": "perl5"}
# padding.py — portiert nach perl5
# Quelle: python, Manager: padding.py
# Erzeugt: 2027-01-02 durch ABSTRACTIONS_MANAGER.py

use strict;
use warnings;

use Getopt::Long;
use Exception::Class;

our $VERSION = '0.01';

our $EXPAND = 0;
our $STYLE  = '';

our $TEST = 'Hello';
our $PAD = [ 2, 4 ];

our $OUT;

sub print_test
{
    my ($test, $pad, $style, $expand) = @_;

    my $pad_len = scalar(@$pad);
    my $pad = '';
    for my $i ( 0 .. $pad_len - 1 )
    {
        $pad .= ' ' x $pad->[$i];
    }

    my $text = $test;
    if ( $expand )
    {
        my $max = $pad_len;
        for my $i ( 0 .. $pad_len - 1 )
        {
            $max = $pad->[$i] if $pad->[$i] > $max;
        }
        $text = $text . ' ' x ( $max - length($text) );
    }

    my $out = '';
    for my $i ( 0 .. $pad_len - 1 )
    {
        $out .= ' ' x $pad->[$i];
    }
    $out .= $text;
    for my $i ( reverse 0 .. $pad_len - 1 )
    {
        $out .= ' ' x $pad->[$i];
    }

    return $out;
}

sub main
{
    my $test = shift;
    my $pad = shift;
    my $style = shift;
    my $expand = shift;

    my $out = print_test($test, $pad, $style, $expand);
    print $out;
}

main();
