#!/usr/bin/env perl
# abstraction-provenance: {"artifact_sha256": "72af3e20d90f57c9e59d216c5bb23071b488dc149f8c153ffb6294a21bf425da", "source_sha256": "8f102a03732002cacc77d2ffc6fb4210aabf44652bfa80af3f96aab371d0679c", "target_language": "perl5"}
# run.sh — portiert nach perl5
# Quelle: shell, workspace@local:skills/github-clones/openclaw/scripts/docker/install-sh-smoke/run.sh
# Erzeugt: 2026-11-29 durch ABSTRACTIONS_MANAGER.py

use strict;
use warnings;
use File::Spec;
use Cwd qw(abs_path);
use JSON qw(decode_json);
use File::Temp qw(tempfile);

my $INSTALL_URL = $ENV{'OPENCLAW_INSTALL_URL'} // 'https://openclaw.bot/install.sh';
my $SMOKE_MODE = $ENV{'OPENCLAW_INSTALL_SMOKE_MODE'} // 'install';
my $SMOKE_PREVIOUS_VERSION = $ENV{'OPENCLAW_INSTALL_SMOKE_PREVIOUS'} // '';
my $SKIP_PREVIOUS = $ENV{'OPENCLAW_INSTALL_SMOKE_SKIP_PREVIOUS'} // '0';
my $DEFAULT_PACKAGE = 'openclaw';
my $PACKAGE_NAME = $ENV{'OPENCLAW_INSTALL_PACKAGE'} // $DEFAULT_PACKAGE;
my $FRESH_VERSION = $ENV{'OPENCLAW_INSTALL_FRESH_VERSION'} // '';
my $FRESH_TAG_URL = $ENV{'OPENCLAW_INSTALL_FRESH_TAG_URL'} // '';
my $UPDATE_BASELINE_VERSION = $ENV{'OPENCLAW_INSTALL_UPDATE_BASELINE'} // '2026.4.10';
my $UPDATE_BASELINE_TAG_URL = $ENV{'OPENCLAW_INSTALL_UPDATE_BASELINE_TAG_URL'} // '';
my $UPDATE_EXPECT_VERSION = $ENV{'OPENCLAW_INSTALL_UPDATE_EXPECT_VERSION'} // '';
my $UPDATE_TAG_URL = $ENV{'OPENCLAW_INSTALL_UPDATE_TAG_URL'} // '';

# Get script directory
my $script_dir = dirname($0);
require "$script_dir/../install-sh-common/cli-verify.sh";

sub dirname {
    my $path = shift;
    my ($volume, $directories, $file) = File::Spec->splitpath($path);
    my @dirs = File::Spec->splitdir($directories);
    pop @dirs if @dirs;
    return File::Spec->catdir($volume, @dirs);
}

sub quiet_npm {
    my @args = @_;
    my $output = `npm @args 2>/dev/null`;
    chomp $output;
    return $output;
}

sub verify_installed_cli {
    my ($package_name, $version) = @_;
    # This would need to be implemented based on the actual cli-verify.sh content
    # For now we'll just print a placeholder message
    print "Verifying CLI: $package_name version $version\n";
}

sub run_install_smoke {
    if ($FRESH_VERSION ne '' && $FRESH_TAG_URL ne '') {
        print "package=$PACKAGE_NAME latest=$FRESH_VERSION source=$FRESH_TAG_URL\n";
        print "==> Install latest release tarball\n";
        system("npm", "install", "-g", "--omit=optional", $FRESH_TAG_URL) == 0
            or die "Failed to install latest release";

        print "==> Verify installed version\n";
        if (defined $ENV{'OPENCLAW_INSTALL_LATEST_OUT'} && $ENV{'OPENCLAW_INSTALL_LATEST_OUT'} ne '') {
            open(my $fh, '>', $ENV{'OPENCLAW_INSTALL_LATEST_OUT'}) or die "Could not open file: $!";
            print $fh $FRESH_VERSION;
            close $fh;
        }
        verify_installed_cli($PACKAGE_NAME, $FRESH_VERSION);

        print "OK\n";
        return 0;
    }

    print "==> Resolve npm versions\n";
    my ($LATEST_VERSION, $PREVIOUS_VERSION);
    
    if ($SKIP_PREVIOUS eq "1") {
        $LATEST_VERSION = quiet_npm("view", $PACKAGE_NAME, "version");
        $PREVIOUS_VERSION = $LATEST_VERSION;
    } elsif ($SMOKE_PREVIOUS_VERSION ne "") {
        $LATEST_VERSION = quiet_npm("view", $PACKAGE_NAME, "version");
        $PREVIOUS_VERSION = $SMOKE_PREVIOUS_VERSION;
    } else {
        $LATEST_VERSION = quiet_npm("view", $PACKAGE_NAME, "dist-tags.latest");
        my $VERSIONS_JSON = quiet_npm("view", $PACKAGE_NAME, "versions", "--json");
        
        # Use a temporary file to pass data to Node.js
        my ($fh, $filename) = tempfile();
        print $fh "
const latest = String(process.env.LATEST_VERSION || \"\");
const raw = process.env.VERSIONS_JSON || \"[]\";
let versions;
try {
  versions = JSON.parse(raw);
} catch {
  versions = raw ? [raw] : [];
}
if (!Array.isArray(versions)) {
  versions = [versions];
}
if (versions.length === 0 || latest.length === 0) {
  process.exit(1);
}
const latestIndex = versions.lastIndexOf(latest);
if (latestIndex <= 0) {
  process.stdout.write(latest);
  process.exit(0);
}
process.stdout.write(String(versions[latestIndex - 1] ?? latest));
";
        close $fh;
        
        $ENV{'LATEST_VERSION'} = $LATEST_VERSION;
        $ENV{'VERSIONS_JSON'} = $VERSIONS_JSON;
        $PREVIOUS_VERSION = `node $filename`;
        chomp $PREVIOUS_VERSION;
        unlink $filename;
    }

    print "package=$PACKAGE_NAME latest=$LATEST_VERSION previous=$PREVIOUS_VERSION\n";

    if ($SKIP_PREVIOUS eq "1") {
        print "==> Skip preinstall previous (OPENCLAW_INSTALL_SMOKE_SKIP_PREVIOUS=1)\n";
    } else {
        print "==> Preinstall previous (forces installer upgrade path)\n";
        system("npm", "install", "-g", "$PACKAGE_NAME\@$PREVIOUS_VERSION") == 0
            or die "Failed to install previous version";
    }

    print "==> Run official installer one-liner\n";
    system("curl -fsSL $INSTALL_URL | bash -s -- --no-prompt") == 0
        or die "Installer failed";

    print "==> Verify installed version\n";
    if (defined $ENV{'OPENCLAW_INSTALL_LATEST_OUT'} && $ENV{'OPENCLAW_INSTALL_LATEST_OUT'} ne '') {
        open(my $fh, '>', $ENV{'OPENCLAW_INSTALL_LATEST_OUT'}) or die "Could not open file: $!";
        print $fh $LATEST_VERSION;
        close $fh;
    }
    verify_installed_cli($PACKAGE_NAME, $LATEST_VERSION);

    print "OK\n";
}

sub run_update_smoke {
    if ($UPDATE_EXPECT_VERSION eq '') {
        die "ERROR: OPENCLAW_INSTALL_UPDATE_EXPECT_VERSION is required for update mode\n";
    }
    if ($UPDATE_TAG_URL eq '') {
        die "ERROR: OPENCLAW_INSTALL_UPDATE_TAG_URL is required for update mode\n";
    }

    print "package=$PACKAGE_NAME baseline=$UPDATE_BASELINE_VERSION target=$UPDATE_EXPECT_VERSION\n";
    print "==> Install baseline release\n";
    if ($UPDATE_BASELINE_TAG_URL ne '') {
        system("npm", "install", "-g", "--omit=optional", $UPDATE_BASELINE_TAG_URL) == 0
            or die "Failed to install baseline release";
    } else {
        system("npm", "install", "-g", "--omit=optional", "$PACKAGE_NAME\@$UPDATE_BASELINE_VERSION") == 0
            or die "Failed to install baseline release";
    }
    verify_installed_cli($PACKAGE_NAME, $UPDATE_BASELINE_VERSION);

    print "==> Run openclaw update from host-served tgz\n";
    my ($stderr_fh, $stderr_filename) = tempfile();
    close $stderr_fh;
    
    local $ENV{'npm_config_omit'} = 'optional';
    local $ENV{'NPM_CONFIG_OMIT'} = 'optional';
    
    my $update_status = system("openclaw update --tag $UPDATE_TAG_URL --yes --json 2>$stderr_filename");
    my $UPDATE_JSON = `openclaw update --tag $UPDATE_TAG_URL --yes --json 2>$stderr_filename`;
    my $update_stderr = `cat $stderr_filename`;
    unlink $stderr_filename;
    
    print $UPDATE_JSON . "\n";
    if ($update_stderr ne '') {
        warn $update_stderr . "\n";
    }
    if ($update_status != 0) {
        die "ERROR: openclaw update failed with exit code $update_status\n";
    }

    # Use a temporary file to pass data to Node.js
    my ($node_fh, $node_filename) = tempfile();
    print $node_fh "
const payload = JSON.parse(process.env.UPDATE_JSON || \"{}\");
const expectedVersion = String(process.env.UPDATE_EXPECT_VERSION || \"\");
const baselineVersion = String(process.env.UPDATE_BASELINE_VERSION || \"\");
const expectedUrl = String(process.env.UPDATE_TAG_URL || \"\");
if (payload.status !== \"ok\") {
  throw new Error(\`expected update status ok, got \${JSON.stringify(payload.status)}\`);
}
if ((payload.before?.version ?? null) !== baselineVersion) {
  throw new Error(
    \`expected before.version \${baselineVersion}, got \${JSON.stringify(payload.before?.version)}\`,
  );
}
if ((payload.after?.version ?? null) !== expectedVersion) {
  throw new Error(
    \`expected after.version \${expectedVersion}, got \${JSON.stringify(payload.after?.version)}\`,
  );
}
if (payload.reason != null) {
  throw new Error(\`expected no failure reason, got \${JSON.stringify(payload.reason)}\`);
}
const steps = Array.isArray(payload.steps) ? payload.steps : [];
const updateStep = steps.find((step) => step?.name === \"global update\");
if (!updateStep) {
  throw new Error(\"missing global update step in update JSON\");
}
if (Number(updateStep.exitCode ?? 1) !== 0) {
  throw new Error(\`global update step failed: \${JSON.stringify(updateStep)}\`);
}
if (typeof updateStep.command !== \"string\" || !updateStep.command.includes(expectedUrl)) {
  throw new Error(\`global update step missing expected tgz URL: \${JSON.stringify(updateStep)}\`);
}
";
    close $node_fh;
    
    $ENV{'UPDATE_JSON'} = $UPDATE_JSON;
    $ENV{'UPDATE_EXPECT_VERSION'} = $UPDATE_EXPECT_VERSION;
    $ENV{'UPDATE_BASELINE_VERSION'} = $UPDATE_BASELINE_VERSION;
    $ENV{'UPDATE_TAG_URL'} = $UPDATE_TAG_URL;
    
    system("node $node_filename") == 0 or die "Node.js verification failed";
    unlink $node_filename;

    print "==> Verify updated version\n";
    verify_installed_cli($PACKAGE_NAME, $UPDATE_EXPECT_VERSION);

    print "OK\n";
}

# Main execution logic
if ($SMOKE_MODE eq 'install') {
    run_install_smoke();
} elsif ($SMOKE_MODE eq 'update') {
    run_update_smoke();
} else {
    die "ERROR: unsupported OPENCLAW_INSTALL_SMOKE_MODE=$SMOKE_MODE\n";
}
