#!/usr/bin/env raku
# abstraction-provenance: {"artifact_sha256": "217b2266a97489284024193f5830e099ee7abf61ec8ffbfd9a8a97d18f32c17c", "source_sha256": "38476e9a299fa7e2f81820028a4b70ddb0e2fc16410a97cd30c4d688dca56843", "target_language": "perl6"}
# claude-cli.js — portiert nach perl6
# Quelle: javascript, OpenClaw@gateway2:tools/claude-cli.js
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
#   CLAUDE_MODEL      - Optional model (default: claude-haiku-4-5)

use v6.d;

my $MODEL = %*ENV<CLAUDE_MODEL> // 'claude-haiku-4-5';

# Check API key
if !%*ENV<ANTHROPIC_API_KEY>:exists {
    $*ERR.say('Error: ANTHROPIC_API_KEY environment variable is required');
    exit 1;
}

my $api-key = %*ENV<ANTHROPIC_API_KEY>;

# Parse arguments
my $prompt = '';
my @args = @*ARGS;

if @args.any eq '--file' or @args.any eq '-f' {
    my $file-index = @args.first-index({ $_ eq '--file' or $_ eq '-f' });
    my $file-path = @args[$file-index + 1];
    if !defined($file-path) {
        $*ERR.say('Error: No file specified');
        exit 1;
    }
    if !$file-path.IO.f {
        $*ERR.say("Error: File '$file-path' does not exist");
        exit 1;
    }
    $prompt = $file-path.IO.slurp;
} elsif @args > 0 {
    $prompt = @args.join(' ');
} elsif !$*IN.is-terminal {
    # Read from stdin
    $prompt = $*IN.slurp;
}

if $prompt.trim eq '' {
    $*ERR.say('Error: No prompt provided');
    $*ERR.say('Usage: claude-cli "your question"');
    exit 1;
}

# Make HTTP request to Anthropic API
my $url = 'https://api.anthropic.com/v1/messages';
my $request-body = {
    model      => $MODEL,
    max_tokens => 4096,
    messages   => [{ role => 'user', content => $prompt }]
}.to-json;

my $response = try {
    my $ua = HTTP::UserAgent.new;
    $ua.timeout(120);
    $ua.headers.content-type('application/json');
    $ua.headers.x-api-key($api-key);
    $ua.headers.x-stainless-lang('raku');
    $ua.headers.x-stainless-pkg-version('1.0.0');
    $ua.headers.user-agent('claude-cli/1.0 raku');
    
    $ua.post($url, :$request-body);
};

if $! {
    $*ERR.say('Error: ' ~ $!.message);
    exit 1;
}

if $response.status != 200 {
    $*ERR.say('Error: API request failed with status ' ~ $response.status);
    $*ERR.say('Response: ' ~ $response.body);
    exit 1;
}

my $data = from-json($response.body);

# Extract and print response text
my @text-content = $data<content>.grep({ $_<type> eq 'text' }).map({ $_<text> });
say @text-content.join("\n");
