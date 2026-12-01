#!/usr/bin/env perl
# abstraction-provenance: {"artifact_sha256": "800bc409914e8e3e817098ad9ff210d21efe3078119113229ff19edd483865bb", "source_sha256": "a01dcf18c06d5aeb081cedf0088a13b316c08622615e4de86febe2deaee2596d", "target_language": "perl5"}
# check-no-register-http-handler.mjs — portiert nach perl5
# Quelle: javascript, workspace@local:skills/github-clones/openclaw/scripts/check-no-register-http-handler.mjs
# Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

use strict;
use warnings;
use File::Find;
use File::Spec;
use Cwd 'abs_path';
use JSON;

# Globale Variablen
my @sourceRoots = ("src", "extensions");

# Funktionen aus lib/callsite-guard.mjs und lib/ts-guard-utils.mjs simulieren

sub is_deprecated_register_http_handler_call {
    my ($expression) = @_;
    
    # Prüfe ob es sich um einen PropertyAccessExpression mit name "registerHttpHandler" handelt
    if (ref($expression) eq 'HASH' && 
        $expression->{type} eq 'PropertyAccessExpression' && 
        $expression->{name} eq 'registerHttpHandler') {
        return 1;
    }
    return 0;
}

sub collect_call_expression_lines {
    my ($content, $fileName) = @_;
    my @lines = ();
    
    # Parse TypeScript ähnliche Struktur - einfache Regex-basierte Suche
    my $line_num = 0;
    foreach my $line (split /\n/, $content) {
        $line_num++;
        
        # Suche nach registerHttpHandler( Aufrufen
        if ($line =~ /registerHttpHandler\s*\(/) {
            push @lines, $line_num;
        }
    }
    
    return \@lines;
}

sub find_deprecated_register_http_handler_lines {
    my ($content, $fileName) = @_;
    $fileName //= "source.ts";
    return collect_call_expression_lines($content, $fileName);
}

sub read_file {
    my ($file_path) = @_;
    open my $fh, '<', $file_path or die "Cannot open file $file_path: $!";
    local $/ = undef;
    my $content = <$fh>;
    close $fh;
    return $content;
}

sub process_files {
    my ($roots_ref, $find_call_lines_sub) = @_;
    my @files_with_issues = ();
    
    foreach my $root (@$roots_ref) {
        next unless -d $root;
        
        find(sub {
            return unless /\.ts$/;
            
            my $full_path = $File::Find::name;
            return if $full_path =~ /node_modules/;
            
            eval {
                my $content = read_file($full_path);
                my $lines = &$find_call_lines_sub($content, $full_path);
                
                if (@$lines > 0) {
                    push @files_with_issues, {
                        file => $full_path,
                        lines => $lines
                    };
                }
            };
            if ($@) {
                warn "Error processing $full_path: $@";
            }
        }, $root);
    }
    
    return \@files_with_issues;
}

sub print_results {
    my ($results_ref, $header, $footer) = @_;
    my $found_issues = 0;
    
    foreach my $issue (@$results_ref) {
        if (!$found_issues) {
            print "$header\n";
            $found_issues = 1;
        }
        
        print "File: $issue->{file}\n";
        print "  Lines: " . join(', ', @{$issue->{lines}}) . "\n\n";
    }
    
    if ($found_issues) {
        print "$footer\n";
        exit 1;
    }
}

sub main {
    my $header = "Found deprecated plugin API call registerHttpHandler(...):";
    my $footer = "Use registerHttpRoute({ path, auth, match, handler }) and registerPluginHttpRoute for dynamic webhook paths.";
    
    my $results = process_files(\@sourceRoots, \&find_deprecated_register_http_handler_lines);
    print_results($results, $header, $footer);
}

# Skript als Hauptprogramm ausführen
main() unless caller;

1;
