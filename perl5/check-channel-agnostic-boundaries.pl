#!/usr/bin/perl
# abstraction-provenance: {"artifact_sha256": "541aa93d607c3e619a0c0a5af5e5956480e6607456eba91599dcfb04387a7a7f", "source_sha256": "a2afe873e78fca9f7a9bf66785f17d7cad24c6285fd2c0dc6c6bb2abf1e375fa", "target_language": "perl5"}
# check-channel-agnostic-boundaries.mjs — portiert nach perl5
# Quelle: javascript, workspace@local:skills/github-clones/openclaw/scripts/check-channel-agnostic-boundaries.mjs
# Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

use strict;
use warnings;
use File::Find;
use File::Spec;
use Cwd qw(abs_path);
use JSON;

# Helper functions to mimic JavaScript behavior
sub resolve_repo_root {
    my ($script_path) = @_;
    my $dir = $script_path;
    while ($dir ne '/') {
        if (-d "$dir/.git") {
            return $dir;
        }
        $dir = dirname($dir);
    }
    return '/';
}

sub dirname {
    my ($path) = @_;
    $path =~ s/\/[^\/]*$//;
    return $path || '/';
}

sub basename {
    my ($path) = @_;
    $path =~ s/.*\///;
    return $path;
}

sub collect_typescript_files {
    my ($source_path, $options) = @_;
    my @files;
    if (! -e $source_path) {
        return @files if $options->{ignore_missing};
        die "Path not found: $source_path\n";
    }
    if (-f $source_path && $source_path =~ /\.ts$/) {
        push @files, $source_path;
    } elsif (-d $source_path) {
        find(sub {
            return unless /\.ts$/;
            push @files, $File::Find::name;
        }, $source_path);
    }
    return @files;
}

sub to_line {
    my ($content_ref, $pos) = @_;
    my @lines = split /\n/, $$content_ref;
    my $current_pos = 0;
    for my $i (0 .. $#lines) {
        $current_pos += length($lines[$i]) + 1; # +1 for newline
        return $i + 1 if $pos < $current_pos;
    }
    return scalar(@lines);
}

sub get_property_name_text {
    my ($node) = @_;
    # Simplified property name extraction
    if ($node->{name}->{kind} eq 'Identifier') {
        return $node->{name}->{text};
    } elsif ($node->{name}->{kind} eq 'StringLiteral') {
        return $node->{name}->{text};
    }
    return undef;
}

# Configuration variables
my $repo_root = resolve_repo_root(__FILE__);

my @acp_core_protected_sources = (
    File::Spec->catfile($repo_root, "src", "acp"),
    File::Spec->catfile($repo_root, "src", "agents", "acp-spawn.ts"),
    File::Spec->catfile($repo_root, "src", "auto-reply", "reply", "commands-acp"),
    File::Spec->catfile($repo_root, "src", "infra", "outbound", "conversation-id.ts"),
);

my @channel_core_protected_sources = (
    File::Spec->catfile($repo_root, "src", "channels", "thread-bindings-policy.ts"),
    File::Spec->catfile($repo_root, "src", "channels", "thread-bindings-messages.ts"),
);

my @acp_user_facing_text_sources = (
    File::Spec->catfile($repo_root, "src", "auto-reply", "reply", "commands-acp"),
);

my @system_mark_literal_guard_sources = (
    File::Spec->catfile($repo_root, "src", "auto-reply", "reply", "commands-acp"),
    File::Spec->catfile($repo_root, "src", "auto-reply", "reply", "dispatch-acp.ts"),
    File::Spec->catfile($repo_root, "src", "auto-reply", "reply", "directive-handling.shared.ts"),
    File::Spec->catfile($repo_root, "src", "channels", "thread-bindings-messages.ts"),
);

my @channel_ids = qw(
    bluebubbles
    discord
    googlechat
    imessage
    irc
    line
    matrix
    msteams
    signal
    slack
    telegram
    web
    whatsapp
    zalo
    zalouser
);

my %channel_id_set = map { $_ => 1 } @channel_ids;
my $channel_segment_re = qr/(^|[._\/-])(?:@{[join '|', @channel_ids]})([._\/-]|$)/;
my %comparison_operators = map { $_ => 1 } qw(=== !== == !=);

my %allowed_violations = ();

# Helper functions
sub is_channels_property_access {
    my ($node) = @_;
    if ($node->{kind} eq 'PropertyAccessExpression') {
        return $node->{name}{text} eq 'channels';
    }
    if ($node->{kind} eq 'ElementAccessExpression' && $node->{argumentExpression}{kind} eq 'StringLiteral') {
        return $node->{argumentExpression}{text} eq 'channels';
    }
    return 0;
}

sub read_string_literal {
    my ($node) = @_;
    if ($node->{kind} eq 'StringLiteral') {
        return $node->{text};
    }
    if ($node->{kind} eq 'NoSubstitutionTemplateLiteral') {
        return $node->{text};
    }
    return undef;
}

sub is_channel_literal_node {
    my ($node) = @_;
    my $text = read_string_literal($node);
    return $text ? exists $channel_id_set{$text} : 0;
}

sub matches_channel_module_specifier {
    my ($specifier) = @_;
    $specifier =~ s/\\/\//g;
    return $specifier =~ /$channel_segment_re/;
}

my $user_facing_channel_name_re = qr/\b(?:discord|telegram|slack|signal|imessage|whatsapp|google\s*chat|irc|line|zalo|matrix|msteams|bluebubbles)\b/i;
my $system_mark_literal = "⚙️";

sub is_module_specifier_string_node {
    my ($node) = @_;
    my $parent = $node->{parent};
    if ($parent->{kind} eq 'ImportDeclaration' || $parent->{kind} eq 'ExportDeclaration') {
        return 1;
    }
    return (
        $parent->{kind} eq 'CallExpression' &&
        $parent->{expression}{kind} eq 'ImportKeyword' &&
        $parent->{arguments}[0] == $node
    );
}

# Main scanning functions
sub find_channel_agnostic_boundary_violations {
    my ($content, $file_name, $options) = @_;
    $file_name //= "source.ts";
    $options //= {};

    my $check_module_specifiers = exists $options->{checkModuleSpecifiers} ? $options->{checkModuleSpecifiers} : 1;
    my $check_config_paths = exists $options->{checkConfigPaths} ? $options->{checkConfigPaths} : 1;
    my $check_channel_comparisons = exists $options->{checkChannelComparisons} ? $options->{checkChannelComparisons} : 1;
    my $check_channel_assignments = exists $options->{checkChannelAssignments} ? $options->{checkChannelAssignments} : 1;
    my $module_specifier_matcher = exists $options->{moduleSpecifierMatcher} ? $options->{moduleSpecifierMatcher} : \&matches_channel_module_specifier;

    # In Perl we can't parse TypeScript AST easily, so this is a simplified version
    # that uses regex-based pattern matching instead of actual AST traversal
    my @violations;

    # Check import declarations
    if ($check_module_specifiers) {
        while ($content =~ /import\s+.*?from\s+["'](.*?\.ts)["']/g) {
            my $specifier = $1;
            if ($module_specifier_matcher->($specifier)) {
                push @violations, {
                    line => to_line(\$content, pos($content)),
                    reason => "imports channel module \"$specifier\"",
                };
            }
        }
    }

    # Check export declarations
    if ($check_module_specifiers) {
        while ($content =~ /export\s+\*\s+from\s+["'](.*?\.ts)["']/g) {
            my $specifier = $1;
            if ($module_specifier_matcher->($specifier)) {
                push @violations, {
                    line => to_line(\$content, pos($content)),
                    reason => "re-exports channel module \"$specifier\"",
                };
            }
        }
    }

    # Check dynamic imports
    if ($check_module_specifiers) {
        while ($content =~ /import\(["'](.*?\.ts)["']\)/g) {
            my $specifier = $1;
            if ($module_specifier_matcher->($specifier)) {
                push @violations, {
                    line => to_line(\$content, pos($content)),
                    reason => "dynamically imports channel module \"$specifier\"",
                };
            }
        }
    }

    # Check property access expressions
    if ($check_config_paths) {
        for my $id (@channel_ids) {
            while ($content =~ /channels\.$id/g) {
                push @violations, {
                    line => to_line(\$content, pos($content)),
                    reason => "references config path \"channels.$id\"",
                };
            }
        }
    }

    # Check element access expressions
    if ($check_config_paths) {
        for my $id (@channel_ids) {
            while ($content =~ /channels\["$id"\]/g) {
                push @violations, {
                    line => to_line(\$content, pos($content)),
                    reason => "references config path \"channels[\"$id\"]\"",
                };
            }
        }
    }

    # Check binary expressions with channel literals
    if ($check_channel_comparisons) {
        for my $op (keys %comparison_operators) {
            for my $id (@channel_ids) {
                while ($content =~ /"[^"]*?"\s*$op\s*"$id"/g) {
                    my $match = substr($content, $-[0], $+[0] - $-[0]);
                    push @violations, {
                        line => to_line(\$content, pos($content)),
                        reason => "compares with channel id literal ($match)",
                    };
                }
                while ($content =~ /'$id'\s*$op\s*'[^']*'/g) {
                    my $match = substr($content, $-[0], $+[0] - $-[0]);
                    push @violations, {
                        line => to_line(\$content, pos($content)),
                        reason => "compares with channel id literal ($match)",
                    };
                }
            }
        }
    }

    # Check property assignments
    if ($check_channel_assignments) {
        for my $id (@channel_ids) {
            while ($content =~ /channel:\s*['"]$id['"]/g) {
                my $match = substr($content, $-[0], $+[0] - $-[0]);
                push @violations, {
                    line => to_line(\$content, pos($content)),
                    reason => "assigns channel id literal to \"channel\" ($match)",
                };
            }
        }
    }

    return @violations;
}

sub find_channel_core_reverse_dependency_violations {
    my ($content, $file_name) = @_;
    return find_channel_agnostic_boundary_violations($content, $file_name, {
        checkModuleSpecifiers => 1,
        checkConfigPaths => 0,
        checkChannelComparisons => 0,
        checkChannelAssignments => 0,
        moduleSpecifierMatcher => \&matches_channel_module_specifier,
    });
}

sub find_acp_user_facing_channel_name_violations {
    my ($content, $file_name) = @_;
    my @violations;
    
    while ($content =~ /(["']).*?\b(?:discord|telegram|slack|signal|imessage|whatsapp|google\s*chat|irc|line|zalo|matrix|msteams|bluebubbles)\b.*?\1/gi) {
        my $text = substr($content, $-[0], $+[0] - $-[0]);
        # Skip if it's part of an import/export statement
        my $pos = pos($content);
        my $before = substr($content, 0, $pos);
        next if $before =~ /import\s+.*?from\s+$text$/ || $before =~ /export\s+\*\s+from\s+$text$/;
        
        push @violations, {
            line => to_line(\$content, pos($content)),
            reason => "user-facing text references channel name (" . $text . ")",
        };
    }
    
    return @violations;
}

sub find_system_mark_literal_violations {
    my ($content, $file_name) = @_;
    my @violations;
    
    while ($content =~ /(["'])[^"']*⚙️[^"']*["']/g) {
        my $text = substr($content, $-[0], $+[0] - $-[0]);
        # Skip if it's part of an import/export statement
        my $pos = pos($content);
        my $before = substr($content, 0, $pos);
        next if $before =~ /import\s+.*?from\s+$text$/ || $before =~ /export\s+\*\s+from\s+$text$/;
        
        push @violations, {
            line => to_line(\$content, pos($content)),
            reason => "hardcoded system mark literal (" . $text . ")",
        };
    }
    
    return @violations;
}

# Rule sets definition
my @boundary_rule_sets = (
    {
        id => "acp-core",
        sources => \@acp_core_protected_sources,
        scan => sub { find_channel_agnostic_boundary_violations($_[0], $_[1]) },
    },
    {
        id => "channel-core-reverse-deps",
        sources => \@channel_core_protected_sources,
        scan => sub { find_channel_core_reverse_dependency_violations($_[0], $_[1]) },
    },
    {
        id => "acp-user-facing-text",
        sources => \@acp_user_facing_text_sources,
        scan => sub { find_acp_user_facing_channel_name_violations($_[0], $_[1]) },
    },
    {
        id => "system-mark-literal-usage",
        sources => \@system_mark_literal_guard_sources,
        scan => sub { find_system_mark_literal_violations($_[0], $_[1]) },
    },
);

# Main execution
sub main {
    my @violations;
    for my $rule_set (@boundary_rule_sets) {
        my @all_files;
        for my $source_path (@{$rule_set->{sources}}) {
            push @all_files, collect_typescript_files($source_path, { ignore_missing => 1 });
        }
        for my $file_path (@all_files) {
            my $relative_file = File::Spec->abs2rel($file_path, $repo_root);
            next if exists $allowed_violations{"$rule_set->{id}:$relative_file"} || 
                   exists $allowed_violations{$relative_file};
            
            open my $fh, '<', $file_path or die "Cannot open file $file_path: $!";
            my $content = do { local $/; <$fh> };
            close $fh;
            
            my @file_violations = $rule_set->{scan}->($content, $relative_file);
            for my $violation (@file_violations) {
                push @violations, "$rule_set->{id} $relative_file:$violation->{line}: $violation->{reason}";
            }
        }
    }

    if (@violations == 0) {
        return;
    }

    print STDERR "Found channel-specific references in channel-agnostic sources:\n";
    for my $violation (@violations) {
        print STDERR "- $violation\n";
    }
    print STDERR "Move channel-specific logic to channel adapters or add a justified allowlist entry.\n";
    exit 1;
}

main() if __FILE__ eq $0;
