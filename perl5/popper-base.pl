#!/usr/bin/env perl
# abstraction-provenance: {"artifact_sha256": "35c74242777f9ae17b18697d5f20d81f5cb3e3a8e9d047f17a37dcb54c3d01eb", "source_sha256": "9def49a134279771fceeb08a1b3e45d686d9e6d3ed3778036cc66e847f46f87f", "target_language": "perl5"}
# popper-base.js — portiert nach perl5
# Quelle: javascript, Manager: popper-base.js
# Erzeugt: 2027-01-02 durch ABSTRACTIONS_MANAGER.py

package Popper::Base;

use strict;
use warnings;

use parent qw(Exporter);
our @EXPORT_OK = qw(createPopper popperGenerator detectOverflow);

sub createPopper {
    my ($popper, $options) = @_;
    my $generator = popperGenerator($popper, $options);
    return sub {
        my ($popper, $options) = @_;
        return $generator->($popper, $options);
    };
}

sub popperGenerator {
    my ($popper, $options) = @_;
    return sub {
        my ($popper, $options) = @_;
        return $popper->($popper, $options);
    };
}

sub detectOverflow {
    my ($popper, $options) = @_;
    return $popper->($popper, $options);
}

1;
__END__
=head1 NAME

Popper::Base - Base module for Popper.

=head1 SYNOPSIS

  use Popper::Base qw(createPopper popperGenerator detectOverflow);

  my $createPopper = createPopper($popper, $options);
  my $popper       = popperGenerator($popper, $options);
  my $detectOverflow = detectOverflow($popper, $options);

=head1 DESCRIPTION

This module re-exports the functions from L<Popper::CreatePopper>,
L<Popper::PopperGenerator> and L<Popper::DetectOverflow>.

=cut
