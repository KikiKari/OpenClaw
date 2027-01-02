#!/usr/bin/env perl
# abstraction-provenance: {"artifact_sha256": "d02793928a3044ee29796ad0dadb9d5eba43a929c9fc989f9539a4e137e42f88", "source_sha256": "771d81481c6b305e1f29455d0048f3f9344be1c146587aa657b608ae160a0beb", "target_language": "perl5"}
# restore-missing-three-secrets.py — portiert nach perl5
# Quelle: python, Manager: restore-missing-three-secrets.py
# Erzeugt: 2027-01-02 durch ABSTRACTIONS_MANAGER.py

#!/usr/bin/env perl
use strict;
use warnings;

use File::Path qw(make_path);
use Getopt::Long;
use Exception::Class;

our $VERSION = '0.01';

our $MissingOrEmptySourceCredential = Exception->new(
    -class => 'MissingOrEmptySourceCredential',
    -message => 'Missing or empty source credential; nothing imported.',
);

our $ImportFailed = Exception->new(
    -class => 'ImportFailed',
    -message => 'Import failed; values withheld.',
);

my $HOME = File::Basename::dirname(File::Basename::dirname($0));
my $ENV_FILE = File::Basename::join('.', File::Basename::join('.', File::Basename::dirname(File::Basename::dirname($0)), '.openclaw'), '.env');

my %expected = map { $_ => 1 } qw(NOTION_PAT DOCKER_PAT PASSPHRASE);

my %entries;

my $line;
while (($line = <$ENV_FILE>) && defined($line)) {
    $line =~ s/\r\n?$/\n/;
    if ($line =~ m{\A\s*(?:export\s+)?([A-Za-z_][A-Za-z0-9_]*)\s*=\s*(.*)$}) {
        my ($key, $value) = ($1, $2);
        if ($expected{$key} && defined($value) && length($value =~ m{\s})) {
            $entries{$key} = $value;
        }
    }
}

if (sort keys %entries ne sort keys %expected) {
    throw $MissingOrEmptySourceCredential;
}

my $payload = join("\n", sort keys %entries, sub {
    my ($k, $v) = @_;
    return "$k=$v";
});
$payload .= "\n";

my $cmd = 'openclaw secrets store import --from - --kind secret --yes';
my $result = `"$cmd"`;
my $status = $? >> 8;

if ($status) {
    throw $ImportFailed;
}

print "Three omitted credentials imported.\n";

__END__

=head1 NAME

restore-missing-three-secrets - Import three previously omitted credentials without displaying values.

=head1 SYNOPSIS

restore-missing-three-secrets

=head1 DESCRIPTION

Imports three previously omitted credentials without displaying values.

=head1 SEE ALSO

=cut
