#!/usr/bin/env raku
# abstraction-provenance: {"artifact_sha256": "c20c7ce5106bf90ae52c05fca74702229d2aa0e36223e6ff0abe63a810516fdc", "source_sha256": "7434e7c15cfe10e1fe7ca6ae3d5c90b97676c2406bffe4c136681d81534dc3f1", "target_language": "perl6"}
# ios-configure-signing.sh — portiert nach perl6
# Quelle: shell, Manager: ios-configure-signing.sh
# Erzeugt: 2027-01-02 durch ABSTRACTIONS_MANAGER.py

sub env-or-empty(Str:D $key --> Str) {
    (%*ENV{$key} // '').Str
}

sub strip-trailing-newlines(Str:D $value --> Str) {
    $value.subst(/\n+$/, '')
}

sub sanitize-identifier-segment(Str:D $input --> Str) {
    my $result = '';
    my $previous-invalid = False;

    for $input.lc.comb -> $character {
        my $codepoint = $character.ord;
        if ($codepoint >= 97 && $codepoint <= 122)
            || ($codepoint >= 48 && $codepoint <= 57) {
            $result ~= $character;
            $previous-invalid = False;
        } else {
            unless $previous-invalid {
                $result ~= '-';
                $previous-invalid = True;
            }
        }
    }

    while $result.chars && $result.substr(0, 1) eq '-' {
        $result = $result.substr(1);
    }
    while $result.chars && $result.substr($result.chars - 1, 1) eq '-' {
        $result = $result.substr(0, $result.chars - 1);
    }

    $result.chars ?? $result !! 'local'
}

sub normalize-bundle-id(Str:D $input --> Str) {
    my $result = '';
    my $previous-invalid = False;

    for $input.lc.comb -> $character {
        my $codepoint = $character.ord;
        if ($codepoint >= 97 && $codepoint <= 122)
            || ($codepoint >= 48 && $codepoint <= 57)
            || $character eq '.'
            || $character eq '-' {
            if !($character eq '.' && $result.chars
                && $result.substr($result.chars - 1, 1) eq '.') {
                $result ~= $character;
            }
            $previous-invalid = False;
        } else {
            unless $previous-invalid {
                $result ~= '-';
                $previous-invalid = True;
            }
        }
    }

    while $result.chars && $result.substr(0, 1) eq '-' {
        $result = $result.substr(1);
    }
    while $result.chars
        && $result.substr($result.chars - 1, 1) ~~ /<[.-]>/ {
        $result = $result.substr(0, $result.chars - 1);
    }

    $result.chars ?? $result !! 'ai.openclaw.ios.test.local'
}

sub MAIN(*@args) {
    my @ignored-args = @*ARGS;

    my $root-dir = $*PROGRAM.IO.parent.parent.absolute;
    my $ios-dir = $root-dir.add('apps').add('ios');
    my $team-id-script = $root-dir.add('scripts').add('ios-team-id.sh');
    my $local-signing-file = $ios-dir.add('.local-signing.xcconfig');

    unless $team-id-script.x {
        note "ERROR: Missing team detection helper: {$team-id-script}";
        exit 1;
    }

    my $team-id = '';
    my $team-detection-succeeded = False;

    try {
        my $process = run $team-id-script.Str, :out, :err;
        $team-id = strip-trailing-newlines($process.out.slurp);
        $process.err.slurp;
        $team-detection-succeeded = $process.exitcode == 0;

        CATCH {
            default {
                $team-detection-succeeded = False;
            }
        }
    }

    unless $team-detection-succeeded {
        if env-or-empty('IOS_SIGNING_REQUIRED') eq '1' {
            try {
                run $team-id-script.Str;
                CATCH {
                    default {
                    }
                }
            }
            exit 1;
        }

        note 'WARN: Unable to detect an Apple Team ID; keeping existing iOS signing override (if any).';
        exit 0;
    }

    my $identity-source = env-or-empty('OPENCLAW_IOS_BUNDLE_SUFFIX');
    unless $identity-source.chars {
        $identity-source = env-or-empty('USER');
        unless $identity-source.chars {
            try {
                my $process = run 'id', '-un', :out, :err;
                my $output = $process.out.slurp;
                $process.err.slurp;
                $identity-source = strip-trailing-newlines($output)
                    if $process.exitcode == 0;

                CATCH {
                    default {
                    }
                }
            }
        }
        my $team-segment = sanitize-identifier-segment($team-id);
        $identity-source = "{$identity-source}-{$team-segment}";
    }
    my $bundle-suffix = sanitize-identifier-segment($identity-source);

    my $bundle-base = env-or-empty('OPENCLAW_IOS_APP_BUNDLE_ID');
    unless $bundle-base.chars {
        $bundle-base = env-or-empty('OPENCLAW_IOS_BUNDLE_ID_BASE');
    }
    unless $bundle-base.chars {
        $bundle-base = "ai.openclaw.ios.test.{$bundle-suffix}";
    }
    $bundle-base = normalize-bundle-id($bundle-base);

    my $share-bundle-id = env-or-empty('OPENCLAW_IOS_SHARE_BUNDLE_ID');
    $share-bundle-id = "{$bundle-base}.share" unless $share-bundle-id.chars;

    my $activity-widget-bundle-id = env-or-empty('OPENCLAW_IOS_ACTIVITY_WIDGET_BUNDLE_ID');
    $activity-widget-bundle-id = "{$bundle-base}.activitywidget"
        unless $activity-widget-bundle-id.chars;

    my $watch-app-bundle-id = env-or-empty('OPENCLAW_IOS_WATCH_APP_BUNDLE_ID');
    $watch-app-bundle-id = "{$bundle-base}.watchkitapp"
        unless $watch-app-bundle-id.chars;

    my $watch-extension-bundle-id = env-or-empty('OPENCLAW_IOS_WATCH_EXTENSION_BUNDLE_ID');
    $watch-extension-bundle-id = "{$watch-app-bundle-id}.extension"
        unless $watch-extension-bundle-id.chars;

    my $code-sign-style = env-or-empty('OPENCLAW_IOS_CODE_SIGN_STYLE');
    $code-sign-style = 'Automatic' unless $code-sign-style.chars;

    my $app-profile = env-or-empty('OPENCLAW_IOS_APP_PROFILE');
    my $share-profile = env-or-empty('OPENCLAW_IOS_SHARE_PROFILE');
    my $watch-app-profile = env-or-empty('OPENCLAW_IOS_WATCH_APP_PROFILE');
    my $watch-extension-profile = env-or-empty('OPENCLAW_IOS_WATCH_EXTENSION_PROFILE');

    my $tmpdir = env-or-empty('TMPDIR');
    $tmpdir = '/tmp' unless $tmpdir.chars;

    my $tmp-file = '';
    my $mktemp-succeeded = False;
    try {
        my $process = run 'mktemp', "{$tmpdir}/openclaw-ios-signing.XXXXXX", :out;
        $tmp-file = strip-trailing-newlines($process.out.slurp);
        $mktemp-succeeded = $process.exitcode == 0;

        CATCH {
            default {
                $mktemp-succeeded = False;
            }
        }
    }
    exit 1 unless $mktemp-succeeded;

    my $content = "// Auto-generated by scripts/ios-configure-signing.sh.\n"
        ~ "// This file is local-only and should not be committed.\n"
        ~ "// Override values with env vars if needed:\n"
        ~ "// OPENCLAW_IOS_APP_BUNDLE_ID / OPENCLAW_IOS_BUNDLE_ID_BASE\n"
        ~ "// OPENCLAW_IOS_SHARE_BUNDLE_ID / OPENCLAW_IOS_ACTIVITY_WIDGET_BUNDLE_ID\n"
        ~ "// OPENCLAW_IOS_WATCH_APP_BUNDLE_ID / OPENCLAW_IOS_WATCH_EXTENSION_BUNDLE_ID\n"
        ~ "// OPENCLAW_IOS_CODE_SIGN_STYLE / OPENCLAW_IOS_APP_PROFILE / OPENCLAW_IOS_SHARE_PROFILE\n"
        ~ "// OPENCLAW_IOS_WATCH_APP_PROFILE / OPENCLAW_IOS_WATCH_EXTENSION_PROFILE\n"
        ~ "OPENCLAW_CODE_SIGN_STYLE = {$code-sign-style}\n"
        ~ "OPENCLAW_DEVELOPMENT_TEAM = {$team-id}\n"
        ~ "// Keep legacy key for compatibility with older signing config paths.\n"
        ~ "OPENCLAW_IOS_SELECTED_TEAM = {$team-id}\n"
        ~ "OPENCLAW_APP_BUNDLE_ID = {$bundle-base}\n"
        ~ "OPENCLAW_SHARE_BUNDLE_ID = {$share-bundle-id}\n"
        ~ "OPENCLAW_ACTIVITY_WIDGET_BUNDLE_ID = {$activity-widget-bundle-id}\n"
        ~ "OPENCLAW_WATCH_APP_BUNDLE_ID = {$watch-app-bundle-id}\n"
        ~ "OPENCLAW_WATCH_EXTENSION_BUNDLE_ID = {$watch-extension-bundle-id}\n"
        ~ "OPENCLAW_APP_PROFILE = {$app-profile}\n"
        ~ "OPENCLAW_SHARE_PROFILE = {$share-profile}\n"
        ~ "OPENCLAW_WATCH_APP_PROFILE = {$watch-app-profile}\n"
        ~ "OPENCLAW_WATCH_EXTENSION_PROFILE = {$watch-extension-profile}\n";

    $tmp-file.IO.spurt($content);

    my $same-content = False;
    if $local-signing-file.f {
        my @new-bytes = $tmp-file.IO.slurp(:bin).list;
        my @old-bytes = $local-signing-file.slurp(:bin).list;
        $same-content = @new-bytes eqv @old-bytes;
    }

    if $same-content {
        my $process = run 'rm', '-f', $tmp-file;
        exit 1 unless $process.exitcode == 0;
        say "iOS signing config already up to date: team={$team-id} app={$bundle-base}";
        exit 0;
    }

    my $move-process = run 'mv', $tmp-file, $local-signing-file.Str;
    exit 1 unless $move-process.exitcode == 0;

    say "Configured iOS signing: team={$team-id} app={$bundle-base}";
}
