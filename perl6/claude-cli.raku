#!/usr/bin/env raku
# abstraction-provenance: {"artifact_sha256": "dbf83d45d0b66d554e28630c9bd0f3641c4dc496649540d14d395b6e156c5494", "source_sha256": "a14498ce13cd2173723c59f53c62b8fee2daa9a666a53d60c43897e117dd9cf8", "target_language": "perl6"}
# claude-cli.js — portiert nach perl6
# Quelle: javascript, OpenClaw@gateway1:network/claude-cli.js
# Erzeugt: 2026-12-04 durch ABSTRACTIONS_MANAGER.py

# claude-cli.raku - Command-line interface for Claude AI agent
# 
# Usage:
#   raku claude-cli.raku "Your question here"
#   echo "Your question" | raku claude-cli.raku
#   raku claude-cli.raku --file prompt.txt
# 
# Environment:
#   ANTHROPIC_API_KEY - Required API key
#   CLAUDE_MODEL      - Optional model (default: claude-fable-5)

use v6.d;

constant MODEL = %*ENV<CLAUDE_MODEL> // 'claude-fable-5';

# Check API key
if !%*ENV<ANTHROPIC_API_KEY>:exists {
    $*ERR.say('Error: ANTHROPIC_API_KEY environment variable is required');
    exit 1;
}

# Parse arguments
my $prompt = '';
my @args = @*ARGS;

if @args.any eq '--file' or @args.any eq '-f' {
    my $file-index = @args.first(:k, { $_ eq '--file' or $_ eq '-f' });
    if $file-index === Nil {
        $*ERR.say('Error: No file specified');
        exit 1;
    }
    my $file-path = @args[$file-index + 1];
    if $file-path === Nil {
        $*ERR.say('Error: No file specified');
        exit 1;
    }
    if not $file-path.IO.f {
        $*ERR.say("Error: File '$file-path' does not exist");
        exit 1;
    }
    $prompt = $file-path.IO.slurp;
} elsif @args > 0 {
    $prompt = @args.join(' ');
} elsif not $*IN.is-tty {
    # Read from stdin
    $prompt = $*IN.slurp;
}

if $prompt.trim eq '' {
    $*ERR.say('Error: No prompt provided');
    $*ERR.say('Usage: claude-cli "your question"');
    exit 1;
}

# Make HTTP request to Anthropic API
my $api-url = 'https://api.anthropic.com/v1/messages';
my $api-key = %*ENV<ANTHROPIC_API_KEY>;

my $request-body = {
    model      => MODEL,
    max_tokens => 4096,
    messages   => [{ role => 'user', content => $prompt }]
};

my $response = try {
    my $http = HTTP::UserAgent.new;
    $http.timeout(60);
    my $req = HTTP::Request.new(
        POST => $api-url,
        headers => [
            'Content-Type'  => 'application/json',
            'x-api-key'     => $api-key,
            'anthropic-version' => '2023-06-01',
            'anthropic-dangerous-direct-browser-access' => 'true',
        ],
        content => $request-body.encode-json,
    );
    $http.request($req);
}

if $! {
    $*ERR.say('Error: Failed to connect to API: ' ~ $!.message);
    exit 1;
}

if $response.status != 200 {
    $*ERR.say('Error: API returned status ' ~ $response.status);
    $*ERR.say('Response: ' ~ $response.body);
    exit 1;
}

my $result = try { from-json($response.body) };
if $! {
    $*ERR.say('Error: Failed to parse JSON response: ' ~ $!.message);
    exit 1;
}

# Extract and print response text
my @content = $result.content;
my @text-parts = @content.grep({ $_.type eq 'text' }).map({ $_.text });
say @text-parts.join("\n");
