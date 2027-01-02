#!/usr/bin/env perl
# abstraction-provenance: {"artifact_sha256": "052dbd7f152c4c575f0ec7ab60df8bc690481780250b44a484b991e6d4131385", "source_sha256": "4bd9deaf2c419cd71f786628a1c8659031971a4c02840c8abbec688da0b215f6", "target_language": "perl5"}
# enums.js — portiert nach perl5
# Quelle: javascript, Manager: enums.js
# Erzeugt: 2027-01-02 durch ABSTRACTIONS_MANAGER.py

use strict;
use warnings;

package Popper::Enums;

our $TOP = 'top';
our $BOTTOM = 'bottom';
our $RIGHT = 'right';
our $LEFT = 'left';
our $AUTO = 'auto';
our @BASE_PLACEMENTS = ($TOP, $BOTTOM, $RIGHT, $LEFT);
our $START = 'start';
our $END = 'end';
our $CLIPPING_PARENTS = 'clippingParents';
our $VIEWPORT = 'viewport';
our $POPPER = 'popper';
our $REFERENCE = 'reference';

our @VARIATION_PLACEMENTS = map {
    my $placement = $_;
    $placement . '-' . $START,
    $placement . '-' . $END,
} @BASE_PLACEMENTS;

our @PLACEMENTS = (@BASE_PLACEMENTS, $AUTO);
@PLACEMENTS = map {
    my $placement = $_;
    $placement,
    $placement . '-' . $START,
    $placement . '-' . $END,
} @PLACEMENTS;

# modifiers that need to read the DOM
our $BEFORE_READ = 'beforeRead';
our $READ = 'read';
our $AFTER_READ = 'afterRead';
# pure-logic modifiers
our $BEFORE_MAIN = 'beforeMain';
our $MAIN = 'main';
our $AFTER_MAIN = 'afterMain';
# modifier with the purpose to write to the DOM (or write into a framework state)
our $BEFORE_WRITE = 'beforeWrite';
our $WRITE = 'write';
our $AFTER_WRITE = 'afterWrite';
our @MODIFIER_PHASES = ($BEFORE_READ, $READ, $AFTER_READ, $BEFORE_MAIN, $MAIN, $AFTER_MAIN, $BEFORE_WRITE, $WRITE, $AFTER_WRITE);

sub afterMain { $MAIN; }
sub afterRead { $AFTER_READ; }
sub afterWrite { $AFTER_WRITE; }
sub auto { $AUTO; }
sub basePlacements { \@BASE_PLACEMENTS; }
sub beforeMain { $BEFORE_MAIN; }
sub beforeRead { $BEFORE_READ; }
sub beforeWrite { $BEFORE_WRITE; }
sub bottom { $BOTTOM; }
sub clippingParents { $CLIPPING_PARENTS; }
sub end { $END; }
sub left { $LEFT; }
sub main { $MAIN; }
sub modifierPhases { \@MODIFIER_PHASES; }
sub placements { \@PLACEMENTS; }
sub popper { $POPPER; }
sub read { $READ; }
sub reference { $REFERENCE; }
sub right { $RIGHT; }
sub start { $START; }
sub top { $TOP; }
sub variationPlacements { \@VARIATION_PLACEMENTS; }
sub viewport { $VIEWPORT; }
sub write { $WRITE; }

1;
__END__
=head1 NAME

Popper::Enums - shared constants for the Popper positioning library

=head1 DESCRIPTION

This module mirrors the exported constants of the original JavaScript
implementation.  The exported subroutines return the corresponding
scalar or array values.

=head1 SUBROUTINES

=over

=item afterMain

=item afterRead

=item afterWrite

=item auto

=item basePlacements

=item beforeMain

=item beforeRead

=item beforeWrite

=item bottom

=item clippingParents

=item end

=item left

=item main

=item modifierPhases

=item placements

=item popper

=item read

=item reference

=item right

=item start

=item top

=item variationPlacements

=item viewport

=item write

=back

=head1 SEE ALSO

L<https://popper.js.org/>
=cut
