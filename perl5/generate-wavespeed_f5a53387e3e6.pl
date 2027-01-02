#!/usr/bin/env perl
# abstraction-provenance: {"artifact_sha256": "163026bfb7e5026b712ef10f01bdbc68b32b7e8bb50d2490660aa6d329203db0", "source_sha256": "3fed8b6be2b9b8639b55bcaf18c09c0395ac005ab02c27f2dff26ca20b5d5825", "target_language": "perl5"}
# generate-wavespeed.mjs — portiert nach perl5
# Quelle: javascript, Onboarding@main:scripts/generate-wavespeed.mjs
# Erzeugt: 2027-01-02 durch ABSTRACTIONS_MANAGER.py

use strict;
use warnings;

use Cwd            qw(abs_path);
use File::Basename qw(basename dirname);
use File::Path     qw(make_path);
use File::Spec;
use HTTP::Tiny;
use JSON::PP       qw();
use MIME::Base64   qw(encode_base64);

my $key = $ENV{WAVESPEED_API_KEY};
die "WAVESPEED_API_KEY fehlt.\n" unless $key;

my $json = JSON::PP->new->utf8->pretty->indent_length(2)->space_before(0);

sub slurp {
    my ($path) = @_;
    open my $fh, '<:raw', $path or die "Kann $path nicht lesen: $!\n";
    my $content = do { local $/; <$fh> };
    close $fh or die "Kann $path nicht schliessen: $!\n";
    return defined $content ? $content : '';
}

sub spew {
    my ( $path, $bytes ) = @_;
    open my $fh, '>:raw', $path or die "Kann $path nicht schreiben: $!\n";
    print {$fh} $bytes;
    close $fh or die "Kann $path nicht schliessen: $!\n";
    return;
}

my $script_dir = dirname( abs_path($0) );
my $jobs_file     = File::Spec->catfile( $script_dir, File::Spec->updir, 'media-production', 'wavespeed-jobs.json' );
my $raw_dir       = File::Spec->catdir( $script_dir, File::Spec->updir, 'media-production', 'raw' );
my $public_dir    = File::Spec->catdir( $script_dir, File::Spec->updir, 'public', 'media' );
my $results_file  = File::Spec->catfile( $script_dir, File::Spec->updir, 'media-production', 'wavespeed-results.json' );

my $jobs = $json->decode( slurp($jobs_file) );
make_path($raw_dir);
make_path($public_dir);

my $log = eval { $json->decode( slurp($results_file) ) } // [];
die "Logdatei $results_file enthaelt kein gueltiges JSON: $@\n" if $@;

my $http = HTTP::Tiny->new( timeout => 60 );

sub log_entry {
    my ( $id, $request_id, $output ) = @_;
    return {
        id             => $id,
        requestId      => $request_id,
        model          => 'google/nano-banana-2/edit',
        resolution     => '4k',
        plannedCostUsd => 0.14,
        output         => $output,
    };
}

for my $job ( @{$jobs} ) {
    my $job_id      = $job->{id};
    my $raw_path    = File::Spec->catfile( $raw_dir,    "$job_id.png" );
    my $target_path = File::Spec->catfile( $public_dir, ( $job->{output} // '' ) . '.png' );

    my $already_generated = -e $raw_path;
    if ($already_generated) {
        if ( !grep { defined $_->{id} && $_->{id} eq $job_id } @{$log} ) {
            push @{$log}, log_entry( $job_id, 'completed-before-resume', basename($target_path) );
            spew( $results_file, $json->encode($log) );
        }
        print "Uebersprungen: $job_id ist bereits vorhanden.\n";
        next;
    }

    my @images;
    for my $image ( @{ $job->{images} // [] } ) {
        if ( $image =~ /^(?:https?:|data:)/ ) {
            push @images, $image;
        }
        else {
            my $bytes = slurp( File::Spec->catfile( $script_dir, File::Spec->updir, split( m{/}, $image ) ) );
            push @images, 'data:image/png;base64,' . encode_base64( $bytes, '' );
        }
    }

    my $submit_body = $json->encode( {
        prompt              => $job->{prompt},
        images              => \@images,
        aspect_ratio        => $job->{aspectRatio},
        resolution          => '4k',
        output_format       => 'png',
        enable_web_search   => JSON::PP::false,
        enable_image_search => JSON::PP::false,
        enable_sync_mode    => JSON::PP::false,
        enable_base64_output => JSON::PP::false,
    } );

    my $submit = $http->post(
        'https://api.wavespeed.ai/api/v3/google/nano-banana-2/edit',
        {
            headers => {
                Authorization => "Bearer $key",
                'Content-Type' => 'application/json',
            },
            content => $submit_body,
        },
    );
    if ( !$submit->{success} ) {
        die "WaveSpeed submit fehlgeschlagen: $submit->{status} $submit->{content}\n";
    }

    my $submitted = $json->decode( $submit->{content} );
    my $request_id = $submitted->{data}{id} // $submitted->{id};

    my $result;
    for my $attempt ( 0 .. 89 ) {
        sleep 4;
        my $poll = $http->get(
            "https://api.wavespeed.ai/api/v3/predictions/$request_id/result",
            { headers => { Authorization => "Bearer $key" } },
        );
        if ( !$poll->{success} ) {
            die "WaveSpeed submit fehlgeschlagen: $poll->{status} $poll->{content}\n";
        }
        $result = $json->decode( $poll->{content} );
        my $status = $result->{data}{status} // '';
        last if $status eq 'completed';
        die "WaveSpeed job fehlgeschlagen: $job_id\n" if $status eq 'failed';
    }

    my $outputs = $result->{data}{outputs};
    my $url = ( ref $outputs eq 'ARRAY' && @{$outputs} ) ? $outputs->[0] : undef;
    die "Kein Output fuer $job_id\n" unless defined $url;

    my $download = $http->get($url);
    die "Download fehlgeschlagen: $download->{status}\n" unless $download->{success};
    my $bytes = $download->{content};

    spew( $raw_path,    $bytes );
    spew( $target_path, $bytes );

    push @{$log}, log_entry( $job_id, $request_id, basename($target_path) );
    spew( $results_file, $json->encode($log) );
    print "Abgeschlossen: $job_id\n";
}

spew( $results_file, $json->encode($log) );
my $total = 0;
$total += $_->{plannedCostUsd} for @{$log};
printf "WaveSpeed abgeschlossen: %d Assets, geplante Basiskosten \$%.2f.\n", scalar @{$log}, $total;
