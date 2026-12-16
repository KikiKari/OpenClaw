#!/usr/bin/perl
# abstraction-provenance: {"artifact_sha256": "8f8be11e2c34a7ad2d4d3ca46e2b534a5b60691e474c6c018cefb347bc3e46e5", "source_sha256": "78c6b303733834ed5779c14a6e4cfb695efe1c572bc07ebb58f9b654f9916e12", "target_language": "perl5"}
# Update-ModelChains.ps1 — portiert nach perl5
# Quelle: powershell, recovered@original-attempt:287f05f5
# Erzeugt: 2026-12-16 durch ABSTRACTIONS_MANAGER.py

use strict;
use warnings;
use File::Basename;
use File::Path qw(make_path);
use File::Spec;
use LWP::UserAgent;
use Digest::SHA qw(sha256_hex);
use JSON::PP;
use Cwd qw(abs_path);
use File::Temp qw(tempfile);
use IPC::Open2;

# Run in an administrative PowerShell on the Windows Docker host.
# Updates both running containers.

my $revision = 'b75cb5653e29c7af7532473274d024e3f095a616';
my $expected = 'ee4e993a507eab9251d0daa7855adbaaf24e62a9636abf4dc78b1ccb4cca33ea';
my $directory = File::Spec->catdir($ENV{LOCALAPPDATA} // die 'LOCALAPPDATA not set', 'AbstractionManager', 'model-chains');

make_path($directory, { mode => 0755 });

my $updater = File::Spec->catfile($directory, 'update-model-chains.py');

# Download updater script
my $url = "https://raw.githubusercontent.com/KikiKari/OpenClaw/$revision/abstraction-manager/container/update-model-chains.py";
my $ua = LWP::UserAgent->new;
my $response = $ua->get($url, ':content' => \my $content);
die "Failed to download $url: " . $response->status_line unless $response->is_success;

open my $fh, '>', $updater or die "Cannot write $updater: $!";
binmode $fh;
print $fh $content;
close $fh;

# Verify checksum
open $fh, '<:raw', $updater or die "Cannot read $updater: $!";
my $sha = Digest::SHA->new(256);
$sha->addfile($fh);
close $fh;
my $actual = $sha->hexdigest;
die 'Updater checksum mismatch.' unless lc($actual) eq lc($expected);

sub run_docker {
    my (@args) = @_;
    my $cmd = 'docker ' . join(' ', map { shell_quote($_) } @args);
    my $output = '';
    my $pid = open2(my $out, my $err, $cmd) or die "Cannot run docker: $!";
    close $err;
    while (<$out>) {
        $output .= $_;
    }
    close $out;
    waitpid($pid, 0);
    my $exit = $? >> 8;
    die "Docker failed: $cmd (exit code $exit)" if $exit != 0;
    return $output;
}

sub shell_quote {
    my $arg = shift;
    $arg =~ s/"/\\"/g;
    return "\"$arg\"";
}

my @targets = ('openclaw-node', 'abstractions-manager');
my %containers;

foreach my $name (@targets) {
    my $inspect = run_docker('inspect', $name);
    my $decoded = decode_json($inspect);
    my $info = $decoded->[0];
    die "$name is not running. Start the existing container and rerun." unless $info->{State}{Running};

    my $python_cmd = run_docker('exec', $name, 'sh', '-c', 'command -v python3 || command -v python');
    chomp(my $python = (split /\n/, $python_cmd)[0]);
    $python =~ s/^\s+|\s+$//g;
    die "No Python in $name; nothing has been changed." unless $python;

    $containers{$name} = {
        Info     => $info,
        Python   => $python,
    };

    run_docker('cp', $updater, "${name}:/tmp/update-model-chains.py");

    # Validate both containers before changing either one.
    my $validate_out = run_docker('exec', '--user', '0', $name, $containers{$name}{Python}, '/tmp/update-model-chains.py');
    print $validate_out;
}

foreach my $name (@targets) {
    my $info     = $containers{$name}{Info};
    my $python   = $containers{$name}{Python};

    # Stage atomic file replacements now; loaded Python modules remain in memory.
    # Restart is separately guarded below, so a long manager cycle never blocks installation.
    my $apply_out = run_docker('exec', '--user', '0', $name, $python, '/tmp/update-model-chains.py', '--apply');
    print $apply_out;

    my $report_path = File::Spec->catfile($directory, "$name-models.json");
    run_docker('cp', "${name}:/tmp/abstraction-model-update.json", $report_path);

    open my $report_fh, '<', $report_path or die "Cannot read $report_path: $!";
    local $/ = undef;
    my $report_json = <$report_fh>;
    close $report_fh;
    my $report = decode_json($report_json);

    my $build_dir = File::Spec->catdir($directory, "$name-image");
    make_path($build_dir, { mode => 0755 });

    my @dockerfile = ("FROM $info->{Image}");
    my $index = 0;

    foreach my $file (@$report) {
        if ($file->{backup}) {
            my $backup_path = File::Spec->catfile($directory, "$name-backup-$index.py");
            run_docker('cp', "${name}:$file->{backup}", $backup_path);
        }

        my $mounted = 0;
        my $mounts = $info->{Mounts} // [];
        for my $m (@$mounts) {
            my $dest = $m->{Destination};
            $dest =~ s|/$||;
            if ($file->{path} eq $dest || $file->{path} =~ /^\Q$dest\E\/?/) {
                $mounted = 1;
                last;
            }
        }

        unless ($mounted) {
            my $local_name = "model-$index.py";
            my $local_path = File::Spec->catfile($build_dir, $local_name);
            run_docker('cp', "${name}:$file->{path}", $local_path);

            my @copy_paths = ($local_name, $file->{path});
            my $json_copy = encode_json(\@copy_paths);
            push @dockerfile, "COPY --chown=$file->{uid}:$file->{gid} --chmod=$file->{mode} $json_copy";
        }
        $index++;
    }

    if (@dockerfile > 1) {
        my $image_tag = "local/${name}:model-chains-" . substr($expected, 0, 12);
        my $dockerfile_path = File::Spec->catfile($build_dir, 'Dockerfile');
        open my $df_fh, '>:encoding(UTF-8)', $dockerfile_path or die "Cannot write $dockerfile_path: $!";
        print $df_fh join("\n", @dockerfile) . "\n";
        close $df_fh;

        print run_docker('build', '--pull=false', '--tag', $image_tag, $build_dir);
        print "Image for future recreation: $image_tag\n";
        print "Use this image in the existing Compose/start configuration; current volume contents and container files are already updated.\n";
    }

    # Recheck before restart: a scheduler may have started work while the image was built.
    my $idle_out = run_docker('exec', '--user', '0', $name, $python, '/tmp/update-model-chains.py', '--idle');
    my $exit = $? >> 8;

    if ($exit == 0) {
        print run_docker('restart', '--timeout', '30', $name);
    } elsif ($exit == 3) {
        print "$name has active work; it will load the updated Python modules on its next worker/manager process. No restart performed.\n";
    } else {
        die "Could not recheck $name before restart (exit code $exit).";
    }

    print run_docker('exec', '--user', '0', $name, $python, '/tmp/update-model-chains.py');
}

foreach my $name (@targets) {
    print run_docker('exec', '--user', '0', $name, $containers{$name}{Python}, '/tmp/update-model-chains.py', '--smoke');
}

print "Reports: $directory\n";
print "No model weights were removed. The Windows Companion app was not modified.\n";
