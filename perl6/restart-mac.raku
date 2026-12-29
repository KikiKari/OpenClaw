#!/usr/bin/env raku
# abstraction-provenance: {"artifact_sha256": "5ae44831e158d0660828c4f2d06ea6354a734766b4f7e56876a413c374b75675", "source_sha256": "fbf046d1988d19407db864ee85d468151b410a1dc1cab4374f1f8119c6fb9897", "target_language": "perl6"}
# restart-mac.sh — portiert nach perl6
# Quelle: shell, workspace@local:skills/github-clones/openclaw/scripts/restart-mac.sh
# Erzeugt: 2026-12-29 durch ABSTRACTIONS_MANAGER.py

# Reset OpenClaw like Trimmy: kill running instances, rebuild, repackage, relaunch, verify.

my $program = $*PROGRAM.resolve;
my $ROOT_DIR = $program.parent.parent.Str;
my $HOME_DIR = %*ENV<H​​OME> // %*ENV<HOME> // '';
if $HOME_DIR eq '' {
    note 'ERROR: HOME is not set';
    exit 1;
}

my $APP_BUNDLE = %*ENV<OPENCLAW_APP_BUNDLE> // '';
my $APP_PROCESS_PATTERN = 'OpenClaw.app/Contents/MacOS/OpenClaw';
my $DEBUG_PROCESS_PATTERN = "$ROOT_DIR/apps/macos/.build/debug/OpenClaw";
my $LOCAL_PROCESS_PATTERN = "$ROOT_DIR/apps/macos/.build-local/debug/OpenClaw";
my $RELEASE_PROCESS_PATTERN = "$ROOT_DIR/apps/macos/.build/release/OpenClaw";
my $LAUNCH_AGENT = "$HOME_DIR/Library/LaunchAgents/ai.openclaw.mac.plist";
my $LOCK_KEY = '';
my $lock-hash = Proc::Async.new('shasum', '-a', '256');
my $hash-output = '';
$lock-hash.stdout.tap(-> $chunk { $hash-output ~= $chunk });
my $hash-promise = $lock-hash.start;
my $root-hash-proc = Proc::Async.new('printf', '%s', $ROOT_DIR);
my $root-hash-output = '';
$root-hash-proc.stdout.tap(-> $chunk { $root-hash-output ~= $chunk });
await $root-hash-proc.start;
my $sha-proc = Proc::Async.new('shasum', '-a', '256');
$sha-proc.stdin.print($root-hash-output);
$sha-proc.stdin.close;
my $sha-output = '';
$sha-proc.stdout.tap(-> $chunk { $sha-output ~= $chunk });
await $sha-proc.start;
$LOCK_KEY = $sha-output.substr(0, 8);

my $TMP_DIR = %*ENV<TMPDIR> // '/tmp';
my $LOCK_DIR = "$TMP_DIR/openclaw-restart-$LOCK_KEY";
my $LOCK_PID_FILE = "$LOCK_DIR/pid";
my $WAIT_FOR_LOCK = 0;
my $LOG_PATH = %*ENV<OPENCLAW_RESTART_LOG> // '/tmp/openclaw-restart.log';
my $NO_SIGN = 0;
my $SIGN = 0;
my $AUTO_DETECT_SIGNING = 1;
my $GATEWAY_WAIT_SECONDS = %*ENV<OPENCLAW_GATEWAY_WAIT_SECONDS> // '0';
my $LAUNCHAGENT_DISABLE_MARKER = "$HOME_DIR/.openclaw/disable-launchagent";
my $ATTACH_ONLY = 1;
my $LAST_OUTPUT = '';
my $LOG_READY = False;
my $LOCK_ACQUIRED = False;

sub log(Str $message) {
    say $message;
    $*OUT.flush;
    if $LOG_READY {
        my $fh = $LOG_PATH.IO.open(:a);
        $fh.print("$message\n");
        $fh.close;
    }
}

sub fail(Str $message) {
    log("ERROR: $message");
    cleanup();
    exit 1;
}

sub execute(@args, Bool :$quiet = False --> Int) {
    $LAST_OUTPUT = '';
    my $proc = Proc::Async.new(|@args);
    $proc.stdout.tap(-> $chunk {
        $LAST_OUTPUT ~= $chunk;
        unless $quiet {
            $*OUT.print($chunk);
            $*OUT.flush;
            if $LOG_READY {
                my $fh = $LOG_PATH.IO.open(:a);
                $fh.print($chunk);
                $fh.close;
            }
        }
    });
    $proc.stderr.tap(-> $chunk {
        $LAST_OUTPUT ~= $chunk;
        unless $quiet {
            $*ERR.print($chunk);
            $*ERR.flush;
            if $LOG_READY {
                my $fh = $LOG_PATH.IO.open(:a);
                $fh.print($chunk);
                $fh.close;
            }
        }
    });
    my $status;
    try {
        $status = await $proc.start;
        CATCH {
            default {
                return 127;
            }
        }
    }
    return $status.defined ?? ($status.exitcode // 1) !! 1;
}

sub run-step(Str $label, *@cmd) {
    log("==> $label");
    my $status = execute(@cmd);
    fail("$label failed") if $status != 0;
}

sub shell-quote(Str $text --> Str) {
    "'" ~ $text.subst("'", "'\"'\"'", :g) ~ "'";
}

sub cleanup() {
    if $LOCK_DIR.IO.d {
        execute(['rm', '-rf', $LOCK_DIR], :quiet);
    }
    $LOCK_ACQUIRED = False;
}

sub acquire-lock() {
    loop {
        my $created = False;
        try {
            $LOCK_DIR.IO.mkdir;
            $created = True;
            CATCH { default { } }
        }
        if $created {
            $LOCK_PID_FILE.IO.spurt("$*PID\n");
            $LOCK_ACQUIRED = True;
            return;
        }

        my $existing-pid = '';
        if $LOCK_PID_FILE.IO.f {
            $existing-pid = $LOCK_PID_FILE.IO.slurp.trim;
        }

        if $existing-pid ~~ /^\d+$/ && execute(['kill', '-0', $existing-pid], :quiet) == 0 {
            if $WAIT_FOR_LOCK == 1 {
                log("==> Another restart is running (pid $existing-pid); waiting...");
                while execute(['kill', '-0', $existing-pid], :quiet) == 0 {
                    sleep 1;
                }
                next;
            }
            log("==> Another restart is running (pid $existing-pid); re-run with --wait.");
            exit 0;
        }

        execute(['rm', '-rf', $LOCK_DIR], :quiet);
    }
}

sub check-signing-keys(--> Bool) {
    my $status = execute(
        ['security', 'find-identity', '-p', 'codesigning', '-v'],
        :quiet
    );
    return $status == 0
        && $LAST_OUTPUT ~~ /'Developer ID Application' | 'Apple Distribution' | 'Apple Development'/;
}

sub is-running(Str $pattern, Bool :$exact = False --> Bool) {
    my @args = $exact
        ?? ['pgrep', '-x', $pattern]
        !! ['pgrep', '-f', $pattern];
    return execute(@args, :quiet) == 0;
}

sub kill-all-openclaw() {
    for ^10 {
        execute(['pkill', '-f', $APP_PROCESS_PATTERN], :quiet);
        execute(['pkill', '-f', $DEBUG_PROCESS_PATTERN], :quiet);
        execute(['pkill', '-f', $LOCAL_PROCESS_PATTERN], :quiet);
        execute(['pkill', '-f', $RELEASE_PROCESS_PATTERN], :quiet);
        execute(['pkill', '-x', 'OpenClaw'], :quiet);

        unless is-running($APP_PROCESS_PATTERN)
            || is-running($DEBUG_PROCESS_PATTERN)
            || is-running($LOCAL_PROCESS_PATTERN)
            || is-running($RELEASE_PROCESS_PATTERN)
            || is-running('OpenClaw', :exact) {
            return;
        }
        sleep 0.3;
    }
}

sub stop-launch-agent() {
    execute(['launchctl', 'bootout', "gui/%*ENV<UID>/ai.openclaw.mac"], :quiet);
}

for @*ARGS -> $arg {
    given $arg {
        when '--wait' | '-w' { $WAIT_FOR_LOCK = 1 }
        when '--no-sign' { $NO_SIGN = 1; $AUTO_DETECT_SIGNING = 0 }
        when '--sign' { $SIGN = 1; $AUTO_DETECT_SIGNING = 0 }
        when '--attach-only' { $ATTACH_ONLY = 1 }
        when '--no-attach-only' { $ATTACH_ONLY = 0 }
        when '--help' | '-h' {
            my $basename = $program.basename;
            log("Usage: $basename [--wait] [--no-sign] [--sign] [--attach-only|--no-attach-only]");
            log('  --wait    Wait for other restart to complete instead of exiting');
            log('  --no-sign Force no code signing (fastest for development)');
            log('  --sign    Force code signing (will fail if no signing key available)');
            log('  --attach-only    Launch app with --attach-only (skip launchd install)');
            log('  --no-attach-only Launch app without attach-only override');
            log('');
            log('Env:');
            log('  OPENCLAW_GATEWAY_WAIT_SECONDS=0  Wait time before gateway port check (unsigned only)');
            log('');
            log('Unsigned recovery:');
            log('  node openclaw.mjs daemon install --force --runtime node');
            log('  node openclaw.mjs daemon restart');
            log('');
            log('Reset unsigned overrides:');
            log('  rm ~/.openclaw/disable-launchagent');
            log('');
            log('Default behavior: Auto-detect signing keys, fallback to --no-sign if none found');
            exit 0;
        }
        default { }
    }
}

fail('Cannot use --sign and --no-sign together') if $NO_SIGN == 1 && $SIGN == 1;

execute(['mkdir', '-p', $LOG_PATH.IO.parent.Str], :quiet);
execute(['rm', '-f', $LOG_PATH], :quiet);
$LOG_PATH.IO.spurt('');
$LOG_READY = True;
log("==> Log: $LOG_PATH");
log('==> Using --no-sign (unsigned flow enabled)') if $NO_SIGN == 1;
log('==> Using --attach-only (skip launchd install)') if $ATTACH_ONLY == 1;

acquire-lock();

# 1) Kill all running instances first.
log('==> Killing existing OpenClaw instances');
kill-all-openclaw();
stop-launch-agent();

# Bundle Gateway-hosted Canvas A2UI assets.
run-step(
    'bundle canvas a2ui',
    'bash', '-lc',
    'cd ' ~ shell-quote($ROOT_DIR) ~ ' && pnpm canvas:a2ui:bundle'
);

# 2) Rebuild into the same path the packager consumes (.build).
run-step(
    'clean build cache',
    'bash', '-lc',
    'cd ' ~ shell-quote("$ROOT_DIR/apps/macos") ~ ' && rm -rf .build .build-swift .swiftpm 2>/dev/null || true'
);
run-step(
    'swift build',
    'bash', '-lc',
    'cd ' ~ shell-quote("$ROOT_DIR/apps/macos") ~ ' && swift build -q --product OpenClaw'
);

if $AUTO_DETECT_SIGNING == 1 {
    if check-signing-keys() {
        log('==> Signing keys detected, will code sign');
        $SIGN = 1;
    } else {
        log('==> No signing keys found, will skip code signing (--no-sign)');
        $NO_SIGN = 1;
    }
}

if $NO_SIGN == 1 {
    %*ENV<ALLOW_ADHOC_SIGNING> = '1';
    %*ENV<SIGN_IDENTITY> = '-';
    execute(['mkdir', '-p', "$HOME_DIR/.openclaw"], :quiet);
    run-step('disable launchagent writes', '/usr/bin/touch', $LAUNCHAGENT_DISABLE_MARKER);
} elsif $SIGN == 1 {
    fail('No signing identity found. Use --no-sign or install a signing key.')
        unless check-signing-keys();
    %*ENV<ALLOW_ADHOC_SIGNING>:delete;
    %*ENV<SIGN_IDENTITY>:delete;
}

# 3) Package app (no embedded gateway).
my $skip-tsc = %*ENV<SKIP_TSC> // '1';
run-step(
    'package app',
    'bash', '-lc',
    'cd ' ~ shell-quote($ROOT_DIR) ~ ' && SKIP_TSC=' ~ shell-quote($skip-tsc)
        ~ ' ' ~ shell-quote("$ROOT_DIR/scripts/package-mac-app.sh")
);

sub choose-app-bundle() {
    if $APP_BUNDLE ne '' && $APP_BUNDLE.IO.d {
        return;
    }

    if '/Applications/OpenClaw.app'.IO.d {
        $APP_BUNDLE = '/Applications/OpenClaw.app';
        return;
    }

    if "$ROOT_DIR/dist/OpenClaw.app".IO.d {
        $APP_BUNDLE = "$ROOT_DIR/dist/OpenClaw.app";
        unless "$APP_BUNDLE/Contents/Frameworks/Sparkle.framework".IO.d {
            fail('dist/OpenClaw.app missing Sparkle after packaging');
        }
        return;
    }

    fail('App bundle not found. Set OPENCLAW_APP_BUNDLE to your installed OpenClaw.app');
}

choose-app-bundle();

# When signed, clear any previous launchagent override marker.
if $NO_SIGN != 1 && $ATTACH_ONLY != 1 && $LAUNCHAGENT_DISABLE_MARKER.IO.f {
    run-step('clear launchagent disable marker', '/bin/rm', '-f', $LAUNCHAGENT_DISABLE_MARKER);
}

# When unsigned, ensure the gateway LaunchAgent targets the repo CLI (before the app launches).
# This reduces noisy "could not connect" errors during app startup.
if $NO_SIGN == 1 && $ATTACH_ONLY != 1 {
    run-step(
        'install gateway launch agent (unsigned)',
        'bash', '-lc',
        'cd ' ~ shell-quote($ROOT_DIR) ~ ' && node openclaw.mjs daemon install --force --runtime node'
    );
    run-step(
        'restart gateway daemon (unsigned)',
        'bash', '-lc',
        'cd ' ~ shell-quote($ROOT_DIR) ~ ' && node openclaw.mjs daemon restart'
    );
    if $GATEWAY_WAIT_SECONDS.Int > 0 {
        run-step('wait for gateway (unsigned)', 'sleep', $GATEWAY_WAIT_SECONDS);
    }

    my $node-script = q:to/NODE/;
const fs = require("node:fs");
const path = require("node:path");
try {
  const raw = fs.readFileSync(path.join(process.env.HOME, ".openclaw", "openclaw.json"), "utf8");
  const cfg = JSON.parse(raw);
  const port = cfg && cfg.gateway && typeof cfg.gateway.port === "number" ? cfg.gateway.port : 18789;
  process.stdout.write(String(port));
} catch {
  process.stdout.write("18789");
}
NODE
    ;
    execute(['node', '-e', $node-script], :quiet);
    my $GATEWAY_PORT = $LAST_OUTPUT.trim;
    run-step(
        "verify gateway port $GATEWAY_PORT (unsigned)",
        'bash', '-lc',
        "lsof -iTCP:$GATEWAY_PORT -sTCP:LISTEN | head -n 5 || true"
    );
}

my @ATTACH_ONLY_ARGS;
if $ATTACH_ONLY == 1 {
    @ATTACH_ONLY_ARGS = ['--args', '--attach-only'];
}

# 4) Launch the installed app in the foreground so the menu bar extra appears.
# LaunchServices can inherit a huge environment from this shell (secrets, prompt vars, etc.).
# That can cause launchd spawn failures and is undesirable for a GUI app anyway.
my $user-name = %*ENV<USER>;
if !$user-name.defined || $user-name eq '' {
    execute(['id', '-un'], :quiet);
    $user-name = $LAST_OUTPUT.trim;
}
my $log-name = %*ENV<LOGNAME>;
if !$log-name.defined || $log-name eq '' {
    $log-name = $user-name;
}
my $lang = %*ENV<LANG> // 'en_US.UTF-8';

run-step(
    'launch app',
    'env', '-i',
    "HOME=$HOME_DIR",
    "USER=$user-name",
    "LOGNAME=$log-name",
    "TMPDIR=$TMP_DIR",
    'PATH=/usr/bin:/bin:/usr/sbin:/sbin',
    "LANG=$lang",
    '/usr/bin/open',
    $APP_BUNDLE,
    |@ATTACH_ONLY_ARGS
);

# 5) Verify the app is alive.
sleep 1.5;
if is-running($APP_PROCESS_PATTERN) {
    log('OK: OpenClaw is running.');
} else {
    fail("App exited immediately. Check $LOG_PATH or Console.app (User Reports).");
}

if $NO_SIGN == 1 && $ATTACH_ONLY != 1 {
    run-step(
        'show gateway launch agent args (unsigned)',
        'bash', '-lc',
        '/usr/bin/plutil -p '
            ~ shell-quote("$HOME_DIR/Library/LaunchAgents/ai.openclaw.gateway.plist")
            ~ ' | head -n 40 || true'
    );
}

cleanup();
