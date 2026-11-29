#!/usr/bin/env perl
# abstraction-provenance: {"artifact_sha256": "3b0d78da7f68b4317e420a6296a0d331f0792847778565346898116d34db5a8f", "source_sha256": "b31f1bce542d41c8328b88079d7d58fa9d018f246f3f05fa532df8fe4ef6e153", "target_language": "perl5"}
# sandbox-common-setup.sh — portiert nach perl5
# Quelle: shell, workspace@local:skills/github-clones/openclaw/scripts/sandbox-common-setup.sh
# Erzeugt: 2026-11-29 durch ABSTRACTIONS_MANAGER.py

use strict;
use warnings;
use IPC::Run3;

$ENV{BASE_IMAGE} //= 'openclaw-sandbox:bookworm-slim';
$ENV{TARGET_IMAGE} //= 'openclaw-sandbox-common:bookworm-slim';
$ENV{PACKAGES} //= 'curl wget jq coreutils grep nodejs npm python3 git ca-certificates golang-go rustc cargo unzip pkg-config libasound2-dev build-essential file';
$ENV{INSTALL_PNPM} //= '1';
$ENV{INSTALL_BUN} //= '1';
$ENV{BUN_INSTALL_DIR} //= '/opt/bun';
$ENV{INSTALL_BREW} //= '1';
$ENV{BREW_INSTALL_DIR} //= '/home/linuxbrew/.linuxbrew';
$ENV{FINAL_USER} //= 'sandbox';
$ENV{OPENCLAW_DOCKER_BUILD_USE_BUILDX} //= '0';
$ENV{OPENCLAW_DOCKER_BUILD_CACHE_FROM} //= '';
$ENV{OPENCLAW_DOCKER_BUILD_CACHE_TO} //= '';

my @inspect_cmd = ('docker', 'image', 'inspect', $ENV{BASE_IMAGE});
my ($inspect_out, $inspect_err);
eval {
    run3(\@inspect_cmd, \$inspect_out, \$inspect_err);
};
if ($@ || $? != 0) {
    print "Base image missing: $ENV{BASE_IMAGE}\n";
    print "Building base image via scripts/sandbox-setup.sh...\n";
    system('scripts/sandbox-setup.sh');
    die "Failed to execute scripts/sandbox-setup.sh" if $?;
}

print "Building $ENV{TARGET_IMAGE} with: $ENV{PACKAGES}\n";

my @build_cmd = ('docker', 'build');
if ($ENV{OPENCLAW_DOCKER_BUILD_USE_BUILDX} eq '1') {
    @build_cmd = ('docker', 'buildx', 'build', '--load');
    if (length($ENV{OPENCLAW_DOCKER_BUILD_CACHE_FROM}) > 0) {
        push @build_cmd, '--cache-from', $ENV{OPENCLAW_DOCKER_BUILD_CACHE_FROM};
    }
    if (length($ENV{OPENCLAW_DOCKER_BUILD_CACHE_TO}) > 0) {
        push @build_cmd, '--cache-to', $ENV{OPENCLAW_DOCKER_BUILD_CACHE_TO};
    }
}

push @build_cmd,
    '-t', $ENV{TARGET_IMAGE},
    '-f', 'Dockerfile.sandbox-common',
    '--build-arg', "BASE_IMAGE=$ENV{BASE_IMAGE}",
    '--build-arg', "PACKAGES=$ENV{PACKAGES}",
    '--build-arg', "INSTALL_PNPM=$ENV{INSTALL_PNPM}",
    '--build-arg', "INSTALL_BUN=$ENV{INSTALL_BUN}",
    '--build-arg', "BUN_INSTALL_DIR=$ENV{BUN_INSTALL_DIR}",
    '--build-arg', "INSTALL_BREW=$ENV{INSTALL_BREW}",
    '--build-arg', "BREW_INSTALL_DIR=$ENV{BREW_INSTALL_DIR}",
    '--build-arg', "FINAL_USER=$ENV{FINAL_USER}",
    '.';

system(@build_cmd);
die "Build failed" if $?;

print <<"NOTE";
Built $ENV{TARGET_IMAGE}.
To use it, set agents.defaults.sandbox.docker.image to "$ENV{TARGET_IMAGE}" and restart.
If you want a clean re-create, remove old sandbox containers:
  docker rm -f \$(docker ps -aq --filter label=openclaw.sandbox=1)
NOTE
