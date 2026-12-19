#!/usr/bin/perl
# abstraction-provenance: {"artifact_sha256": "4f907a5d38fb842894fa79092dd234875eb4e57f0b22a29a26456d14a25ed0f2", "source_sha256": "750f50436323d094eecc918e91795662dc9139f5561f750cb00dcb3b12a775bc", "target_language": "perl5"}
# test_android_recovery.cjs — portiert nach perl5
# Quelle: javascript, Projects@TikTok-Live-Companion:plugin-source/scripts/test_android_recovery.cjs
# auch in: Projects@TikTok-Live-Companion-Android:plugin-source/scripts/test_android_recovery.cjs
# Erzeugt: 2026-12-18 durch ABSTRACTIONS_MANAGER.py

use strict;
use warnings;
use File::Basename;
use File::Spec;
use JSON::PP;
use Test::More;

# Helper to simulate Node.js path.resolve
sub path_resolve {
    my ($base, @parts) = @_;
    my $path = $base;
    for my $part (@parts) {
        $path = File::Spec->catdir($path, $part) if $part ne '';
    }
    return $path;
}

# Helper to read file contents
sub read_file {
    my ($file) = @_;
    open my $fh, '<:encoding(UTF-8)', $file or die "Cannot open $file: $!";
    local $/;
    my $content = <$fh>;
    close $fh;
    return $content;
}

# Helper to compare file contents
sub files_identical {
    my ($file1, $file2) = @_;
    return read_file($file1) eq read_file($file2);
}

# Setup function
sub setup {
    my ($ios) = @_;
    $ios //= 0;

    my $now = 10000;
    my $plays = 0;
    my $seq = 0;
    my %timers;
    my @intervals;
    my %listeners;
    my @events;

    # Video object
    my %video = (
        clientWidth  => 100,
        clientHeight => 100,
        currentTime  => 1,
        paused       => 0,
        ended        => 0,
        readyState   => 4,
        dataset      => {},
        textTracks   => [],
    );

    # Add addEventListener to video
    $video{addEventListener} = sub {
        my ($self, $n, $f) = @_;
        $listeners{$n} = $f;
    };

    # Root object
    my %root = (
        location => {
            origin   => 'https://www.tiktok.com',
            pathname => '/@creator/live',
        },
        crypto => {
            randomUUID => sub {
                $seq++;
                return sprintf('11111111-1111-1111-1111-%012d', $seq);
            },
        },
        Date => {
            now => sub { return $now; },
        },
        document => {
            addEventListener => sub {
                my ($self, $n, $f) = @_;
                $listeners{$n} = $f;
            },
            scripts => [],
            body => {
                innerText => '',
            },
            querySelectorAll => sub {
                my ($self, $s) = @_;
                return $s eq 'video' ? [\%video] : [];
            },
            querySelector => sub { return undef; },
        },
        tlcBridge => {
            postMessage => sub {
                my ($self, $s) = @_;
                push @events, decode_json($s);
            },
        },
        addEventListener => sub {
            my ($self, $n, $f) = @_;
            $listeners{$n} = $f;
        },
        postMessage => sub {
            my ($self, $m) = @_;
            push @events, $m;
        },
        setInterval => sub {
            my ($self, $f) = @_;
            push @intervals, $f;
            return scalar(@intervals);
        },
        clearInterval => sub {},
        setTimeout => sub {
            my ($self, $f, $ms) = @_;
            $seq++;
            $timers{$seq} = { f => $f, at => $now + $ms };
            return $seq;
        },
        clearTimeout => sub {
            my ($self, $id) = @_;
            delete $timers{$id};
        },
    );

    $root{top} = \%root;

    # Simulate vm.runInNewContext
    if ($ios) {
        delete $root{tlcBridge};
        $root{webkit} = {
            messageHandlers => {
                tlcBridge => {
                    postMessage => sub {
                        my ($self, $m) = @_;
                        push @events, $m;
                    },
                },
            },
        };
    }

    # Determine raw directory
    my $raw_dir = $ENV{TLC_ANDROID_ROOT} // path_resolve(dirname(__FILE__), '..', '..');
    $raw_dir = path_resolve($raw_dir, 'mobile', 'android', 'app', 'src', 'main', 'res', 'raw');

    # Load and execute android_recovery.js
    my $script_path = path_resolve($raw_dir, 'android_recovery.js');
    my $script = read_file($script_path);

    # Execute script in context of %root
    # We simulate this by temporarily setting global variables and eval
    {
        no strict 'refs';
        # Set up global variables
        for my $key (keys %root) {
            *{$key} = \$root{$key} if ref($root{$key}) eq 'HASH';
        }
        # For functions, we need to store them differently
        # Since Perl doesn't have first-class functions in the same way,
        # we'll use a stash-based approach
        for my $key (keys %root) {
            if (ref($root{$key}) eq 'CODE') {
                *{$key} = $root{$key};
            } elsif (ref($root{$key}) eq 'HASH') {
                # Create a package variable for the hash
                my $var_name = 'root::' . $key;
                no strict 'refs';
                *{$var_name} = \$root{$key};
            }
        }
    }

    # Simulate vm.runInNewContext by eval in a safe package
    {
        package VMContext;
        use strict;
        use warnings;
        # Import root variables
        for my $key (keys %root) {
            if (ref($root{$key}) eq 'HASH') {
                no strict 'refs';
                *{"VMContext::${key}"} = \$root{$key};
            } elsif (ref($root{$key}) eq 'CODE') {
                no strict 'refs';
                *{"VMContext::${key}"} = $root{$key};
            } else {
                no strict 'refs';
                *{"VMContext::${key}"} = \$root{$key};
            }
        }
        # Execute the script
        eval $script;
        die "Error executing script: $@" if $@;
    }

    # Helper to dispatch events
    my $dispatch = sub {
        my ($data) = @_;
        my $source = {};
        my $origin = $root{location}{origin};
        my $event_data = {
            source => "tiktok-live-companion",
            %{$data},
        };
        if (exists $listeners{message}) {
            $listeners{message}->({
                source => $source,
                origin => $origin,
                data   => $event_data,
            });
        }
    };

    # Helper to get plays
    my $get_plays = sub { return $plays; };

    # Helper to tick time forward
    my $tick = sub {
        my ($ms) = @_;
        $now += $ms;
        # Run intervals
        for my $f (@intervals) {
            $f->();
        }
        # Run timers
        my @expired;
        for my $id (keys %timers) {
            if ($timers{$id}{at} <= $now) {
                push @expired, $id;
            }
        }
        for my $id (@expired) {
            my $timer = delete $timers{$id};
            $timer->{f}->();
        }
    };

    # Get API reference
    my $api;
    {
        no strict 'refs';
        $api = \%{"VMContext::TLC_MOBILE_RECOVERY"};
    }

    return {
        dispatch => $dispatch,
        root     => \%root,
        video    => \%video,
        events   => \@events,
        timers   => \%timers,
        plays    => $get_plays,
        tick     => $tick,
        api      => $api,
    };
}

# Helper to compare file contents
sub assert_files_identical {
    my ($file1, $file2, $desc) = @_;
    $desc //= "Files are identical";
    my $content1 = read_file($file1);
    my $content2 = read_file($file2);
    is($content1, $content2, $desc);
}

# Test 1: player recovery waits configured interval once and never touches navigation
{
    my $s = setup();
    $s->{api}{command}->('set-auto-reconnect', { enabled => 1, delaySeconds => 3 });
    $s->{api}{recover}->('stalled');
    is(scalar(keys %{$s->{timers}}), 1, 'One timer set after recover');
    $s->{tick}->(2999);
    is($s->{plays}->(), 0, 'No plays after 2999ms');
    $s->{tick}->(1);
    is($s->{plays}->(), 1, 'One play after 3000ms');
    is($s->{root}{location}{pathname}, '/@creator/live', 'Location pathname unchanged');
}

# Test 2: user pause and VLC cancel pending recovery
{
    for my $cmd ('pause', 'set-vlc-active') {
        my $s = setup();
        $s->{api}{command}->('set-auto-reconnect', { enabled => 1 });
        $s->{api}{recover}->('stalled');
        $s->{api}{command}->($cmd, { active => 1 });
        $s->{tick}->(4000);
        is($s->{plays}->(), 0, "No plays after $cmd command");
    }
}

# Test 3: media progress cancels attempt without replacing media
{
    my $s = setup();
    $s->{api}{command}->('set-auto-reconnect', { enabled => 1 });
    $s->{api}{recover}->('waiting');
    $s->{video}{currentTime} = 2;
    $s->{tick}->(3000);
    is($s->{plays}->(), 0, 'No plays after media progress');
}

# Test 4: caption websocket activity expires independently from menu
{
    my $s = setup();
    $s->{dispatch}->({ type => "caption", caption => { contents => [{ lang => "de", text => "test" }] } });
    my @caption_events = grep { $_->{type} eq "caption-state" } @{$s->{events}};
    my $last_caption_event = $caption_events[-1];
    is($last_caption_event->{payload}{websocket}, 1, 'Websocket activity initially true');
    $s->{tick}->(16000);
    @caption_events = grep { $_->{type} eq "caption-state" } @{$s->{events}};
    $last_caption_event = $caption_events[-1];
    is($last_caption_event->{payload}{websocket}, 0, 'Websocket activity expired');
    is($last_caption_event->{payload}{activityTtlMs}, 15000, 'activityTtlMs is 15000');
}

# Test 5: Android uses byte-identical browser controller and protocol parser
{
    my $raw_dir = $ENV{TLC_ANDROID_ROOT} // path_resolve(dirname(__FILE__), '..', '..');
    $raw_dir = path_resolve($raw_dir, 'mobile', 'android', 'app', 'src', 'main', 'res', 'raw');

    my $browser_root = $ENV{TLC_BROWSER_ROOT} // path_resolve(dirname(__FILE__), '..', '..');
    $browser_root = path_resolve($browser_root, 'plugin-source', 'browser-extension');

    my @pairs = (
        ['hook_recovery.js', 'hook-recovery.js'],
        ['recovery_hook.js', 'hook.js'],
        ['proto_main.js', 'proto-main.js'],
    );

    for my $pair (@pairs) {
        my ($mobile, $browser) = @$pair;
        my $mobile_path = path_resolve($raw_dir, $mobile);
        my $browser_path = path_resolve($browser_root, $browser);
        assert_files_identical($mobile_path, $browser_path, "File $mobile matches $browser");
    }
}

# Test 6: iOS WebKit bridge receives correlated recovery observations
{
    my $s = setup(1);
    $s->{tick}->(1000);
    my $e = first { $_->{type} eq 'player-observation' } @{$s->{events}};
    ok($e, 'player-observation event exists');
    is($e->{payload}{frameKind}, 'top', 'frameKind is top');
    like($e->{payload}{documentId}, qr/^[a-f0-9-]{36}$/, 'documentId is UUID format');
    $s->{dispatch}->({ type => 'caption', caption => { text => 'ios-caption' } });
    my @caption_events = grep { $_->{type} eq 'caption' } @{$s->{events}};
    is($caption_events[-1]{payload}{text}, 'ios-caption', 'Caption text matches');
}

# Test 7: iOS and Android inject identical recovery implementations
{
    my $raw_dir = $ENV{TLC_ANDROID_ROOT} // path_resolve(dirname(__FILE__), '..', '..');
    $raw_dir = path_resolve($raw_dir, 'mobile', 'android', 'app', 'src', 'main', 'res', 'raw');

    my $ios_dir = $ENV{TLC_IOS_ROOT} // path_resolve(dirname(__FILE__), '..', '..');
    $ios_dir = path_resolve($ios_dir, 'mobile', 'ios', 'Resources');

    my @pairs = (
        ['android_recovery.js', 'mobile-recovery.js'],
        ['hook_recovery.js', 'hook-recovery.js'],
        ['recovery_hook.js', 'recovery-hook.js'],
        ['export_privacy.js', 'export-privacy.js'],
        ['proto_main.js', 'proto-main.js'],
        ['content_core.js', 'content-core.js'],
    );

    for my $pair (@pairs) {
        my ($a, $b) = @$pair;
        my $android_path = path_resolve($raw_dir, $a);
        my $ios_path = path_resolve($ios_dir, $b);
        assert_files_identical($android_path, $ios_path, "Android $a matches iOS $b");
    }
}

# Test 8: Connection off stops Companion chat delivery, on resumes without touching player
{
    for my $ios (0, 1) {
        my $s = setup($ios);
        $s->{api}{command}->('set-connection', { enabled => 0 });
        $s->{dispatch}->({ type => 'chat-message', chatMessage => { content => 'hidden from Companion' } });
        my @chat_events = grep { $_->{type} eq 'chat' } @{$s->{events}};
        is(scalar(@chat_events), 0, 'No chat events when connection disabled');
        $s->{api}{command}->('set-connection', { enabled => 1 });
        $s->{dispatch}->({ type => 'chat-message', chatMessage => { content => 'visible' } });
        @chat_events = grep { $_->{type} eq 'chat' } @{$s->{events}};
        is(scalar(@chat_events), 1, 'One chat event after connection re-enabled');
        is($s->{plays}->(), 0, 'No plays affected by connection toggle');
    }
}

done_testing();
