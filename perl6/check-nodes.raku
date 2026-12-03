#!/usr/bin/env raku
# abstraction-provenance: {"artifact_sha256": "eaf4732395462ac4d7a675866514fc69675c909781bf68be9dd48c624067b882", "source_sha256": "51f5b34ff6f398ed9eaabc321590a420a098ce02aa3fd8372b46d7bad8523c19", "target_language": "perl6"}
# check-nodes.ps1 — portiert nach perl6
# Quelle: powershell, OpenClaw@main:examples/check-nodes.ps1
# Erzeugt: 2026-12-03 durch ABSTRACTIONS_MANAGER.py

sub MAIN(*@nodes, Int :$timeout-seconds = 5) {
    @nodes = ('http://localhost:8080', 'http://localhost:8081') if @nodes == 0;

    for @nodes -> Str $node {
        try {
            CATCH {
                default { say "\e[31mFAIL $node -> {.message}\e[0m" }
            }
            my $status = http-get("$node/health", :timeout($timeout-seconds));
            say "\e[32mOK   $node -> $status\e[0m";
        }
    }
}

sub http-get(Str $url, Int :$timeout = 5 --> Int) {
    $url ~~ /^ 'http://' $<host>=[ <-[:/]>+ ] [ ':' $<port>=\d+ ]? [ $<path>=[ '/' \N* ] ]? $/
        or die "Invalid URL: $url";
    my $host = ~$<host>;
    my Int $port = $<port> ?? +$<port> !! 80;
    my Str $path = $<path> // '/';

    my $connect = IO::Socket::Async.connect(:$host, :$port);
    await Promise.anyof($connect, Promise.in($timeout));

    given $connect.status {
        when Kept   { }
        when Broken { die "Unable to connect to the remote server ({ $connect.cause.message })" }
        default     { die "The operation has timed out" }
    }
    my $socket = $connect.result;

    $socket.print("GET $path HTTP/1.1\r\nHost: $host\r\nConnection: close\r\nUser-Agent: check-nodes\r\n\r\n");

    my Str $response = await socket-contents($socket, :$timeout);
    $socket.close;

    my @lines = $response.split("\r\n");
    my @status-line = @lines[0].split(' ');
    @status-line[0] eq 'HTTP/1.0' | 'HTTP/1.1'
        or die "Unable to parse response from server";
    my Int $status-code = +@status-line[1];
    my Str $reason = @status-line[2..^Inf].join(' ');

    $status-code < 400
        or die "The remote server returned an error: ($status-code) $reason.";
    return $status-code;
}

sub socket-contents($socket, Int :$timeout --> Str) {
    my $buf = '';
    my $done = Promise.new;
    my $lock = Lock::Async.new;
    $socket.Supply.tap(
        -> $chunk { $lock.protect({ $buf ~= $chunk.decode('latin-1') }) },
        :done({ $done.keep }),
    );
    await Promise.anyof($done, Promise.in($timeout));
    $done.status == Kept
        or die "The operation has timed out";
    return $buf;
}
