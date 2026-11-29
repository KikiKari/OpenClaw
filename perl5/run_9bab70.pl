#!/usr/bin/env perl
# abstraction-provenance: {"artifact_sha256": "d98e1669c868cb563b042d399257eda77eb16beddee6699a16f3679f9209e1c3", "source_sha256": "9bab70cc20775da1defcfadbbbef9ceb0f983a51d1a3988a76a20843d64c8471", "target_language": "perl5"}
# run.sh — portiert nach perl5
# Quelle: shell, workspace@local:skills/github-clones/openclaw/scripts/docker/install-sh-nonroot/run.sh
# Erzeugt: 2026-11-29 durch ABSTRACTIONS_MANAGER.py

use strict;
use warnings;
use Cwd qw(abs_path);
use File::Basename qw(dirname);
use IPC::Run3 qw(run3);

my $INSTALL_URL = $ENV{OPENCLAW_INSTALL_URL} // 'https://openclaw.bot/install.sh';
my $DEFAULT_PACKAGE = 'openclaw';
my $PACKAGE_NAME = $ENV{OPENCLAW_INSTALL_PACKAGE} // $DEFAULT_PACKAGE;
my $SCRIPT_DIR = dirname(abs_path($0));

# Source cli-verify.sh equivalent
do "$SCRIPT_DIR/../install-sh-common/cli-verify.pl";
die "Could not load cli-verify.pl: $@" if $@;

print "==> Pre-flight: ensure git absent\n";
if (which('git')) {
    print STDERR "git is present unexpectedly\n";
    exit 1;
}

print "==> Pre-flight: ensure supported Node is already present\n";
my $node_version_check = <<'NODE_CODE';
const version = process.versions.node.split(".").map(Number);
const ok =
  version.length >= 2 &&
  (version[0] > 22 || (version[0] === 22 && version[1] >= 16));
if (!ok) {
  process.stderr.write(`unsupported node ${process.versions.node}\n`);
  process.exit(1);
}
NODE_CODE

run3(['node', '-e', $node_version_check], \undef, \undef, \my $stderr);
die "Node version check failed: $stderr" if $stderr;

die "npm not found" unless which('npm');

print "==> Run installer (non-root user)\n";
my $curl_cmd = ['curl', '-fsSL', $INSTALL_URL];
my $bash_cmd = ['bash'];
my ($installer_output, $installer_error);
run3($curl_cmd, \undef, \$installer_output);
run3($bash_cmd, \$installer_output, \undef, \$installer_error);
die "Installer failed: $installer_error" if $installer_error;

# Ensure PATH picks up user npm prefix
$ENV{PATH} = "$ENV{HOME}/.npm-global/bin:$ENV{PATH}";

print "==> Verify git installed\n";
die "git not found after installation" unless which('git');

my $EXPECTED_VERSION = $ENV{OPENCLAW_INSTALL_EXPECT_VERSION} // '';
my $LATEST_VERSION;
if ($EXPECTED_VERSION ne '') {
    $LATEST_VERSION = $EXPECTED_VERSION;
} else {
    $LATEST_VERSION = quiet_npm_view($PACKAGE_NAME, 'version');
}

print "==> Verify CLI installed\n";
verify_installed_cli($PACKAGE_NAME, $LATEST_VERSION);

print "OK\n";

# Helper functions
sub which {
    my ($cmd) = @_;
    for my $dir (split /:/, $ENV{PATH}) {
        return 1 if -x "$dir/$cmd";
    }
    return 0;
}

sub quiet_npm_view {
    my ($package, $field) = @_;
    my ($stdout, $stderr);
    run3(['npm', 'view', $package, $field], \undef, \$stdout, \$stderr);
    chomp $stdout;
    return $stdout;
}
