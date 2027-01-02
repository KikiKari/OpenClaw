#!/usr/bin/env perl
# abstraction-provenance: {"artifact_sha256": "ee89678d81912c4e23abff473116736e9260dd68d027ff22dc8e008690fda761", "source_sha256": "fe5bd428e28324f46c3f6b345824cb635fe509b1beb72e9d75d41d955b52eb48", "target_language": "perl5"}
# html.py — portiert nach perl5
# Quelle: python, Manager: html.py
# Erzeugt: 2027-01-02 durch ABSTRACTIONS_MANAGER.py

use strict;
use warnings;
use File::Path qw(make_path);
use Getopt::Long;
use Exception::Class;

# Simulating the deprecated decorator logic and HTML generation helpers.
# Since we cannot use external modules like 'incremental' or 'twisted',
# we implement the core functionality using Perl's standard library.

sub PRE {
    my ($text) = @_;
    # HTML-escape the text manually as per Python's html.escape behavior for basic chars
    $text =~ s/&/\&amp;/g;
    $text =~ s/</\&lt;/g;
    $text =~ s/>/\&gt;/g;
    $text =~ s/"/\&quot;/g;
    $text =~ s/'/\&#39;/g;
    
    return "<pre>" . $text . "</pre>";
}

sub UL {
    my ($lst) = @_;
    my $io = ''; # Simulating StringIO by building a string
    
    $io .= "<ul>\n";
    for my $el (@$lst) {
        $io .= "<li> " . $el . "</li>\n";
    }
    $io .= "</ul>";
    
    return $io;
}

sub linkList {
    my ($lst) = @_;
    my $io = ''; # Simulating StringIO
    
    $io .= "<ul>\n";
    for my $pair (@$lst) {
        my ($href, $el) = @$pair;
        # Basic escaping for href and text content
        $href =~ s/"/\&quot;/g;
        $el =~ s/"/\&quot;/g;
        
        $io .= "<li> <a href=\"$href\">$el</a></li>\n";
    }
    $io .= "</ul>";
    
    return $io;
}

sub output {
    my ($func, @args) = @_;
    my %kw = @_;
    
    eval {
        # In Perl, we call the subroutine directly. 
        # We assume \$func is a reference to a code ref or a string name of a function in scope.
        # To match Python's behavior where func(*args) is called:
        if (ref($func) eq 'CODE') {
            $func->(@args, %kw);
        } else {
            # If it's a string, we try to call it as a function name if it exists in our scope or throw error.
            # For this translation, we assume the argument is a callable reference or handle gracefully.
            # Since Python allows passing any object that has __call__, here we just evaluate.
            # However, without a global registry, we can only call what's passed as a ref.
            # Let's assume for the sake of this translation that if it's not a code ref, 
            # we treat it as an error or try to eval (unsafe in production but matches dynamic nature).
            # A safer approach matching the "function" concept:
            die "Error calling $func: Function not found or not callable";
        }
    };
    
    if ($@) {
        print STDERR "Error calling $func:\n$@";
        return PRE("An error occurred.");
    }
}

# Exception class definition for consistency with the rule about Exception::Class
package MyException;
use base 'Exception::Class';

sub new {
    my ($class, %args) = @_;
    my $exc = Exception::Class->new(
        -message => $args{message},
        -stacktrace => 1,
    );
    return $exc;
}

# Main execution block to demonstrate usage if run directly
if (0) { # Disabled by default to prevent output unless explicitly needed for testing
    my @items = ("Item 1", "Item 2");
    print UL(\@items);
    
    my @links = [
        ["http://example.com", "Example"],
        ["http://perl.org", "Perl"]
    ];
    print linkList(\@links);
}
