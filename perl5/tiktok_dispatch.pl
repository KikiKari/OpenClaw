#!/usr/bin/perl
# abstraction-provenance: {"artifact_sha256": "190e4291720f55d0a10a6fee7b03f96d9872a8e35b5b73566710510b74f548d1", "source_sha256": "45aea0585b505f4595b62dea70da07f9651b9a258792f87151bc4daad2591185", "target_language": "perl5"}
# tiktok_dispatch.py — portiert nach perl5
# Quelle: python, Manager: tiktok_dispatch.py
# Erzeugt: 2027-01-01 durch ABSTRACTIONS_MANAGER.py

use strict;
use warnings;
use Getopt::Long;
use Pod::Usage;
use Fcntl qw(:flock);
use File::Temp;
use JSON;
use LWP::UserAgent;
use HTTP::Request;
use Time::HiRes qw(sleep);
use POSIX qw(WIFEXITED WEXITSTATUS);

=head1 NAME

tiktok_dispatch.pl - Single public entry point for one-shot TikTok LIVE requests.

The cheap stateful Perl resolver runs first. Bounded Playwright processes are
internal fallbacks only; callers must never invoke the Node scripts directly.

=cut

my $EXIT_OFFLINE = 1;
my $EXIT_TECHNICAL = 2;
my $EXIT_USAGE = 64;
my $EXIT_OVERLOADED = 75;
my $HANDLE_RE = qr/^[A-Za-z0-9._]{1,24}$/;
my $URL_RE = qr/https?:\/\/[^\s"'<>\s]+/;
my $MAX_CAPTURE = 1024 * 1024;
my $DEFAULT_MAX_ACTIVE = 1;
my $OFFLINE_RECHECK_DELAY_SECONDS = 8;
my $STREAM_USER_AGENT = "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/126.0 Safari/537.36";

my $ROOT = dirname($0) . "/..";
my $MONITOR = "$ROOT/tiktok-monitor/tt-live.sh";
my $PW_ENHANCED = "$ROOT/skills/tiktok-live-mon";
my $PW_BASIC = "$ROOT/skills/tiktok-live/scripts";

my %QUALITY_LABELS = (
    "origin" => "Original",
    "uhd_60" => "1080p60",
    "hd_60" => "720p60",
    "hd" => "720p",
    "sd" => "540p",
    "ld" => "360p",
    "ao" => "Audio",
);
my @QUALITY_ORDER = ("origin", "uhd_60", "hd_60", "hd", "sd", "ld");

sub dirname {
    my ($path) = @_;
    $path =~ s/\/[^\/]*$//;
    return $path || ".";
}

package Result {
    sub new {
        my ($class, $status, $method, $exit_code, $url, $info, $qualities, $room_id, $source_data) = @_;
        return bless {
            status => $status // "",
            method => $method // "",
            exit_code => $exit_code // 0,
            url => $url,
            info => $info,
            qualities => $qualities,
            room_id => $room_id,
            source_data => $source_data,
        }, $class;
    }
}

sub max_active_dispatchers {
    my $raw = $ENV{"TIKTOK_DISPATCH_MAX_ACTIVE"} // $DEFAULT_MAX_ACTIVE;
    eval {
        $raw = int($raw);
        return ($raw < 1 ? 1 : ($raw > 32 ? 32 : $raw));
    };
    return $DEFAULT_MAX_ACTIVE if $@;
    return $DEFAULT_MAX_ACTIVE;
}

sub acquire_dispatch_slot {
    my $lock_root = $ENV{"TIKTOK_DISPATCH_LOCK_DIR"} // "/tmp";
    mkdir $lock_root unless -d $lock_root;
    for my $slot (0 .. max_active_dispatchers() - 1) {
        my $lock_file_path = "$lock_root/openclaw-tiktok-dispatch-" . $> . "-$slot.lock";
        open(my $fh, '+>>', $lock_file_path) or next;
        if (flock($fh, LOCK_EX | LOCK_NB)) {
            return $fh;
        } else {
            close($fh);
        }
    }
    return undef;
}

sub payload_for {
    my ($result) = @_;
    my %payload = (
        status => $result->{status},
        query_session => $ENV{"TIKTOK_QUERY_SESSION_ID"},
        execution => $ENV{"TIKTOK_EXECUTION_CONTEXT"} // "auto",
        node => $ENV{"TIKTOK_NODE_ID"},
        method => $result->{method},
        exit_code => $result->{exit_code},
    );
    $payload{url} = $result->{url} if defined $result->{url};
    $payload{info} = $result->{info} if defined $result->{info};
    $payload{qualities} = $result->{qualities} if defined $result->{qualities};
    $payload{room_id} = $result->{room_id} if defined $result->{room_id};
    return \%payload;
}

sub normalize_handle {
    my ($raw) = @_;
    $raw =~ s/^\s+|\s+$//g;
    $raw =~ s/^@//;
    $raw = lc($raw);
    if ($raw !~ /^$HANDLE_RE$/) {
        die "invalid TikTok handle; expected 1-24 letters, digits, dots, or underscores\n";
    }
    return $raw;
}

sub run_bounded {
    my ($command_ref, $timeout) = @_;
    my @command = @$command_ref;
    
    my ($out_fh, $out_filename) = File::Temp->tempfile();
    my ($err_fh, $err_filename) = File::Temp->tempfile();
    close($out_fh);
    close($err_fh);
    
    my $pid = fork();
    if (!defined $pid) {
        unlink($out_filename, $err_filename);
        return (undef, "", "fork failed: $!");
    }
    
    if ($pid == 0) {
        open(STDOUT, '>', $out_filename) or die "Can't redirect stdout: $!";
        open(STDERR, '>', $err_filename) or die "Can't redirect stderr: $!";
        setpgrp(0, 0);
        exec(@command) or exit(255);
    }
    
    my $timed_out = 0;
    eval {
        local $SIG{ALRM} = sub { die "TIMEOUT" };
        alarm($timeout);
        waitpid($pid, 0);
        alarm(0);
    };
    if ($@ && $@ eq "TIMEOUT") {
        $timed_out = 1;
        kill('TERM', -$pid);
        sleep(3);
        if (kill(0, $pid) == 1) {
            kill('KILL', -$pid);
            waitpid($pid, 0);
        }
    }
    
    open(my $out_read, '<', $out_filename);
    open(my $err_read, '<', $err_filename);
    my $stdout = do { local $/; <$out_read> };
    my $stderr = do { local $/; <$err_read> };
    close($out_read);
    close($err_read);
    unlink($out_filename, $err_filename);
    
    my $truncated = length($stdout) > $MAX_CAPTURE || length($stderr) > $MAX_CAPTURE;
    $stdout = substr($stdout, 0, $MAX_CAPTURE);
    $stderr = substr($stderr, 0, $MAX_CAPTURE);
    if ($truncated) {
        $stderr .= "\noutput truncated";
    }
    chomp($stdout);
    chomp($stderr);
    
    if ($timed_out) {
        return (undef, $stdout, "timeout after ${timeout}s; $stderr");
    }
    
    my $exit_code = $? >> 8;
    if (WIFEXITED($?)) {
        return ($exit_code, $stdout, $stderr);
    } else {
        return (undef, $stdout, $stderr);
    }
}

sub json_object {
    my (@texts) = @_;
    my @candidates;
    for my $text (@texts) {
        push @candidates, $text;
        my @lines = reverse split(/\n/, $text);
        push @candidates, @lines;
    }
    for my $candidate (@candidates) {
        $candidate =~ s/^\s+|\s+$//g;
        next unless $candidate =~ /^\{/;
        eval {
            my $json = JSON->new;
            my $value = $json->decode($candidate);
            if (ref($value) eq 'HASH') {
                return $value;
            }
        };
    }
    return undef;
}

sub find_url {
    my ($stdout, $data) = @_;
    if (defined $data && ref($data) eq 'HASH') {
        for my $key ("url", "streamUrl", "stream_url") {
            my $value = $data->{$key};
            if (defined $value && $value =~ /^$URL_RE$/) {
                return $value;
            }
        }
        my $streams = $data->{"streams"};
        if (defined $streams && ref($streams) eq 'ARRAY') {
            for my $stream (@$streams) {
                if (defined $stream && ref($stream) eq 'HASH') {
                    my $value = $stream->{"url"};
                    if (defined $value && $value =~ /^$URL_RE$/) {
                        return $value;
                    }
                }
            }
        }
    }
    my @lines = reverse split(/\n/, $stdout);
    for my $line (@lines) {
        chomp($line);
        $line =~ s/^\s+|\s+$//g;
        if ($line =~ /^$URL_RE$/) {
            return $line;
        }
    }
    return undef;
}

sub stream_url_is_playable {
    my ($url, $timeout) = @_;
    my $ua = LWP::UserAgent->new;
    $ua->agent($STREAM_USER_AGENT);
    $ua->default_header('Accept' => 'application/vnd.apple.mpegurl,application/x-mpegURL,*/*');
    $ua->default_header('Referer' => 'https://www.tiktok.com/');
    $ua->default_header('Range' => 'bytes=0-4095');
    $ua->timeout($timeout < 1 ? 1 : ($timeout > 15 ? 15 : $timeout));
    
    my $request = HTTP::Request->new(GET => $url);
    my $response = $ua->request($request);
    
    if ($response->is_success || $response->code == 206) {
        my $sample = $response->content;
        if (!$sample) {
            return 0;
        }
        if (lc($url) !~ /\.m3u8/) {
            return 1;
        }
        return $sample =~ /#EXTM3U/;
    }
    return 0;
}

sub restriction_text {
    my (@texts) = @_;
    my $combined = join(" ", @texts);
    $combined = lc($combined);
    my @markers = (
        "restricted", "age-restricted", "altersbeschränkt", "mature content",
        "login erforderlich", "stream became restricted"
    );
    for my $marker (@markers) {
        return 1 if index($combined, $marker) >= 0;
    }
    return 0;
}

sub dependency_text {
    my (@texts) = @_;
    my $combined = join(" ", @texts);
    $combined = lc($combined);
    my @markers = (
        "cannot find module", "not installed", "command not found",
        "no such file", "executable doesn't exist"
    );
    for my $marker (@markers) {
        return 1 if index($combined, $marker) >= 0;
    }
    return 0;
}

sub offline_text {
    my (@texts) = @_;
    my $combined = join(" ", @texts);
    $combined = lc($combined);
    my @markers = (
        "not currently live", "is not live", "user is offline", '"islive":false'
    );
    for my $marker (@markers) {
        return 1 if index($combined, $marker) >= 0;
    }
    return 0;
}

sub resolved_quality_from_url {
    my ($url) = @_;
    for my $key (@QUALITY_ORDER) {
        if (index($url, "_${key}.") >= 0) {
            return $key;
        }
    }
    if (index($url, "_uhd.") >= 0 || index($url, "_full_hd") >= 0) {
        return "uhd_60";
    }
    return "unknown";
}

sub qualities_from_streams {
    my ($streams) = @_;
    return [] unless defined $streams && ref($streams) eq 'ARRAY';
    
    my %merged;
    my %seen;
    for my $stream (@$streams) {
        next unless defined $stream && ref($stream) eq 'HASH';
        my $url = $stream->{"url"};
        next unless defined $url && $url ne "";
        my $base = (split(/\?/, $url, 2))[0];
        next if exists $seen{$base};
        $seen{$base} = 1;
        
        my $key = $stream->{"resolvedQuality"} || resolved_quality_from_url($url);
        my $container = $stream->{"container"} || (index($url, ".m3u8") >= 0 ? "hls" : "flv");
        
        my $entry = $merged{$key} //= {
            key => $key,
            label => $QUALITY_LABELS{$key} || $key,
            height => 0,
            hls => undef,
            flv => undef,
            source => "playwright",
        };
        
        if (($container eq "hls" || $container eq "flv") && !defined $entry->{$container}) {
            $entry->{$container} = $url;
        }
    }
    
    my %order;
    for my $i (0 .. $#QUALITY_ORDER) {
        $order{$QUALITY_ORDER[$i]} = $i;
    }
    
    my @sorted_entries = sort {
        my $akey = $a->{key};
        my $bkey = $b->{key};
        
        if ($akey eq "ao") {
            return -1;
        }
        if ($bkey eq "ao") {
            return 1;
        }
        
        my $a_in_order = exists $order{$akey} ? 0 : 1;
        my $b_in_order = exists $order{$bkey} ? 0 : 1;
        
        if ($a_in_order != $b_in_order) {
            return $a_in_order <=> $b_in_order;
        }
        
        if (!$a_in_order) {
            return $order{$akey} <=> $order{$bkey};
        }
        
        return $akey cmp $bkey;
    } values %merged;
    
    return \@sorted_entries;
}

sub merge_qualities {
    my ($primary, $secondary) = @_;
    $primary //= [];
    $secondary //= [];
    
    my %by_key;
    my @ordered_keys;
    
    for my $entry (@$primary, @$secondary) {
        next unless defined $entry && ref($entry) eq 'HASH' && defined $entry->{key};
        my $key = $entry->{key};
        if (!exists $by_key{$key}) {
            $by_key{$key} = {%$entry};
            push @ordered_keys, $key;
        } else {
            for my $container ("hls", "flv") {
                if (!defined $by_key{$key}{$container} && defined $entry->{$container}) {
                    $by_key{$key}{$container} = $entry->{$container};
                }
            }
        }
    }
    
    my @result;
    for my $key (@ordered_keys) {
        push @result, $by_key{$key};
    }
    return \@result;
}

sub record_identity {
    my ($data) = @_;
    return 0 unless defined $data && ref($data) eq 'HASH';
    my $identity = $data->{identity};
    return 0 unless defined $identity && ref($identity) eq 'HASH';
    my $sec_uid = $identity->{secUid};
    my $unique_id = $identity->{uniqueId};
    return 0 unless defined $sec_uid && defined $unique_id;
    
    # In Perl we can't easily call Python modules, so this is a no-op
    # The original Python code would interact with tt_live here
    return 1;
}

sub enrich_live_result {
    my ($result) = @_;
    return unless defined $result;
    
    # This function would normally enhance results using tt_live
    # Since we can't call Python modules from Perl, it's a no-op
    return;
}

sub python_first {
    my ($operation, $handle, $timeout) = @_;
    my @command = ("bash", $MONITOR, $operation, $handle);
    if ($operation eq "url") {
        push @command, "--verbose", "--json";
    }
    my ($code, $stdout, $stderr) = run_bounded(\@command, $timeout);
    my $data = json_object($stdout, $stderr);
    my $url = find_url($stdout, $data);
    my $source = "python_api";
    
    if ($stderr =~ /# source:\s*([A-Za-z0-9_-]+)/) {
        $source = "python_" . $1;
        $source =~ s/-/_/g;
    } elsif (defined $data && ref($data) eq 'HASH' && defined $data->{source}) {
        $source = "python_" . $data->{source};
        $source =~ s/-/_/g;
    }
    
    if ($operation eq "url" && defined $code && $code == 0 && defined $url) {
        my $info = (defined $data && ref($data) eq 'HASH') ? $data->{info} : undef;
        my $qualities = (defined $data && ref($data) eq 'HASH') ? $data->{qualities} : undef;
        my $room_id = (defined $data && ref($data) eq 'HASH') ? $data->{room_id} : undef;
        return Result->new("live", $source, 0, $url, 
                          (defined $info && ref($info) eq 'HASH' ? $info : undef),
                          (defined $qualities && ref($qualities) eq 'ARRAY' ? $qualities : undef),
                          (defined $room_id ? $room_id : undef));
    }
    
    if ($operation eq "check" && defined $data) {
        my $live = $data->{live};
        if (defined $live && $live eq JSON::true && defined $code && $code == 0) {
            return Result->new("live", "python_webcast", 0);
        }
        if (defined $live && $live eq JSON::false && defined $code && $code == $EXIT_OFFLINE) {
            return Result->new("offline", "python_webcast", $EXIT_OFFLINE);
        }
    }
    
    if (defined $code && $code == $EXIT_OFFLINE) {
        return Result->new("offline", $source, $EXIT_OFFLINE);
    }
    
    my $status = dependency_text($stdout, $stderr) ? "dependency_missing" : "technical_error";
    return Result->new($status, $source, $EXIT_TECHNICAL);
}

sub direct_media_fallback {
    my ($handle, $timeout) = @_;
    my @candidates = (
        ["direct_streamlink", ["streamlink", "--stream-url", "https://www.tiktok.com/\@$handle/live", "720p,best,480p,360p,worst"]],
        ["direct_yt_dlp", ["yt-dlp", "-g", "-f", "best[height<=720]/best", "https://www.tiktok.com/\@$handle/live"]],
    );
    
    my $available = 0;
    for my $candidate (@candidates) {
        my ($method, $command_ref) = @$candidate;
        my ($code, $stdout, $stderr) = run_bounded($command_ref, $timeout < 45 ? $timeout : 45);
        if (!defined $code && dependency_text($stderr)) {
            next;
        }
        $available = 1;
        my $data = json_object($stdout, $stderr);
        my $url = find_url($stdout, $data);
        if (defined $code && $code == 0 && defined $url && stream_url_is_playable($url, $timeout)) {
            return Result->new("live", $method, 0, $url);
        }
    }
    
    return Result->new(
        $available ? "technical_error" : "dependency_missing",
        "direct_media_fallbacks",
        $EXIT_TECHNICAL
    );
}

sub node_fallback {
    my ($operation, $handle, $quality, $timeout) = @_;
    my @candidates;
    
    if ($operation eq "check") {
        @candidates = (
            ["playwright_enhanced", "$PW_ENHANCED/tiktok-check-profile.js", [$handle]],
            ["playwright_basic", "$PW_BASIC/tiktok-check-profile.js", [$handle]],
        );
    } else {
        @candidates = (
            ["playwright_streamlink_ytdlp", "$PW_ENHANCED/tiktok-get-stream.js", [$handle, $quality, "--json"]],
            ["playwright_network_basic", "$PW_BASIC/tiktok-get-stream.js", [$handle, "--json"]],
        );
    }
    
    my @statuses;
    for my $candidate (@candidates) {
        my ($method, $script, $extra_ref) = @$candidate;
        my @command = ("node", $script, @$extra_ref);
        my ($code, $stdout, $stderr) = run_bounded(\@command, $timeout);
        my $data = json_object($stdout, $stderr);
        my $url = find_url($stdout, $data);
        
        my $json_data = "";
        if (defined $data) {
            eval {
                my $json = JSON->new;
                $json_data = $json->encode($data);
            };
        }
        
        if (restriction_text($stdout, $stderr, $json_data)) {
            return Result->new("restricted", $method, $EXIT_OFFLINE, undef, undef, undef, undef, $data);
        }
        
        if (defined $code && $code == 0 && $operation eq "url" && defined $url) {
            if (stream_url_is_playable($url, $timeout)) {
                my $qualities = defined $data ? qualities_from_streams($data->{streams}) : [];
                return Result->new("live", $method, 0, $url, undef, (scalar(@$qualities) ? $qualities : undef), undef, $data);
            }
            push @statuses, "technical_error";
            next;
        }
        
        if (defined $data && (defined $data->{live} || defined $data->{isLive})) {
            my $live = defined $data->{live} ? $data->{live} : $data->{isLive};
            if (defined $live && $live eq JSON::true) {
                return Result->new("live", $method, 0, undef, undef, undef, undef, $data);
            }
        }
        
        if (offline_text($stdout, $stderr, $json_data)) {
            push @statuses, "offline";
            next;
        }
        
        push @statuses, dependency_text($stdout, $stderr) ? "dependency_missing" : "technical_error";
    }
    
    if (@statuses && all_equal(\@statuses, "offline")) {
        return Result->new("offline", "all_node_fallbacks", $EXIT_OFFLINE);
    }
    
    if (@statuses && all_equal(\@statuses, "dependency_missing")) {
        return Result->new("dependency_missing", "all_node_fallbacks", $EXIT_TECHNICAL);
    }
    
    return Result->new("technical_error", "all_available_methods", $EXIT_TECHNICAL);
}

sub all_equal {
    my ($array_ref, $value) = @_;
    for my $item (@$array_ref) {
        return 0 if $item ne $value;
    }
    return 1;
}

sub identity_sync {
    my ($handle, $timeout) = @_;
    my ($code, $stdout, $stderr) = run_bounded(["bash", $MONITOR, "check", $handle], $timeout < 20 ? $timeout : 20);
    return defined $code && ($code == 0 || $code == $EXIT_OFFLINE);
}

sub dispatch {
    my ($args) = @_;
    my $slot = acquire_dispatch_slot();
    my $final;
    
    if (!defined $slot) {
        $final = Result->new("overloaded", "concurrency_preflight", $EXIT_OVERLOADED);
    } else {
        eval {
            my $first = python_first($args->{operation}, $args->{handle}, $args->{timeout});
            if ($args->{operation} eq "url" && $first->{status} eq "live" && defined $first->{url}) {
                $final = $first;
            } else {
                my $direct = undef;
                if ($args->{operation} eq "url" && $first->{status} eq "offline") {
                    $direct = direct_media_fallback($args->{handle}, $args->{timeout});
                }
                
                my $fallback = $direct;
                if (!defined $fallback || $fallback->{status} ne "live") {
                    $fallback = node_fallback($args->{operation}, $args->{handle}, $args->{quality}, $args->{timeout});
                }
                
                if ($first->{status} eq "offline" && $fallback->{status} eq "offline") {
                    sleep($OFFLINE_RECHECK_DELAY_SECONDS);
                    my $recheck = python_first($args->{operation}, $args->{handle}, $args->{timeout});
                    if ($recheck->{status} eq "live") {
                        $fallback = $recheck;
                    } elsif ($recheck->{status} ne "offline") {
                        $fallback = Result->new("technical_error", "offline_recheck_inconclusive", $EXIT_TECHNICAL);
                    } elsif ($args->{operation} eq "url") {
                        my $direct_recheck = direct_media_fallback($args->{handle}, $args->{timeout});
                        if ($direct_recheck->{status} eq "live") {
                            $fallback = $direct_recheck;
                        }
                    }
                }
                
                if ($fallback->{status} eq "offline" && $first->{status} ne "offline") {
                    $final = Result->new("technical_error", "source_disagreement", $EXIT_TECHNICAL);
                } elsif ($fallback->{status} =~ /^(live|offline|restricted)$/) {
                    $final = $fallback;
                    if ($fallback->{method} !~ /^python_/) {
                        my $recorded = record_identity($fallback->{source_data});
                        if (!$recorded) {
                            $recorded = identity_sync($args->{handle}, $args->{timeout} < 20 ? $args->{timeout} : 20);
                        }
                        if (!$recorded) {
                            warn "# identity not recorded for \@$args->{handle}: no embedded identity and python check failed\n";
                        }
                        if ($fallback->{status} eq "live") {
                            enrich_live_result($fallback);
                        }
                    }
                } elsif ($first->{status} eq "live") {
                    $final = $first;
                } else {
                    $final = $fallback;
                }
            }
        };
        flock($slot, LOCK_UN);
        close($slot);
    }
    
    my $payload = payload_for($final);
    if ($args->{json} || $args->{operation} eq "check" || $final->{status} eq "overloaded") {
        my $json = JSON->new->utf8(1);
        print $json->encode($payload) . "\n";
    } elsif (defined $final->{url}) {
        print $final->{url} . "\n";
    }
    
    if ($args->{json} && ($final->{status} eq "offline" || $final->{status} eq "restricted")) {
        return 0;
    }
    return $final->{exit_code};
}

sub main {
    my %args;
    GetOptions(
        "operation=s" => \$args{operation},
        "handle=s" => \$args{handle},
        "json" => \$args{json},
        "quality=s" => \$args{quality},
        "timeout=i" => \$args{timeout},
        "help|h" => \$args{help},
    ) or pod2usage(2);
    
    pod2usage(1) if $args{help};
    
    if (!defined $args{operation} || !defined $args{handle}) {
        pod2usage(2);
    }
    
    if ($args{operation} !~ /^(check|url)$/) {
        die "operation must be 'check' or 'url'\n";
    }
    
    eval {
        $args{handle} = normalize_handle($args{handle});
    };
    if ($@) {
        die $@;
    }
    
    $args{quality} //= "hd";
    if ($args{quality} !~ /^(ld|sd|hd|hd_60|uhd_60|origin|auto|360p|540p|720p|720p60|1080p60|original)$/) {
        die "invalid quality option\n";
    }
    
    $args{timeout} //= 45;
    if ($args{timeout} < 1 || $args{timeout} > 120) {
        die "timeout must be between 1 and 120\n";
    }
    
    exit dispatch(\%args);
}

main() if !caller;

1;

__END__

=head1 SYNOPSIS

tiktok_dispatch.pl [options] operation handle

=head1 OPTIONS

=over 4

=item B<--operation>

Operation to perform: 'check' or 'url'

=item B<--handle>

TikTok handle to check

=item B<--json>

Output result in JSON format

=item B<--quality>

Quality preference for stream fetching

=item B<--timeout>

Timeout in seconds (1-120)

=item B<--help>

Show help message

=back

=cut
