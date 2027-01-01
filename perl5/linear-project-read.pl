#!/usr/bin/env perl
# abstraction-provenance: {"artifact_sha256": "cdef620d254c8cfdb875975e8512240dfee16635f67ddbce760e161c210c0fe7", "source_sha256": "c68129cb81421b5e40a7a2af667b4af2f8238b64a02c9336097587d0be4d9bf6", "target_language": "perl5"}
# linear-project-read.py — portiert nach perl5
# Quelle: python, Manager: linear-project-read.py
# Erzeugt: 2027-01-01 durch ABSTRACTIONS_MANAGER.py

use strict;
use warnings;

use JSON::PP;
use HTTP::Tiny;

my $key = $ENV{LINEAR_API};
if (!defined $key || $key eq '') {
    die "LINEAR_API is not set in this shell.\n";
}

my $http = HTTP::Tiny->new();

sub query {
    my ($document, $variables) = @_;
    my $body = {
        query    => $document,
        variables => $variables,
    };
    my $req = HTTP::Tiny::Request(
        'https://api.linear.app/graphql',
        {
            method => 'POST',
            headers => {
                'Authorization' => $key,
                'Content-Type'  => 'application/json',
            },
            content => JSON::PP::encode($body),
        }
    );
    my $res = $http->request('https://api.linear.app/graphql', $req);
    die "HTTP request failed: " . $res->{message} . "\n"
        . $res->{body}
        if $res->{status} != 200;
    my $result = JSON::PP::decode($res->{body});
    if ($result->{errors}) {
        die JSON::PP::encode($result->{errors}, { pretty => 1, encode_bare => 1 });
    }
    return $result->{data};
}

my $project_query = <<'QUERY';
query($after: String) { projects(first: 100, after: $after) {
  nodes { id name slugId url } pageInfo { hasNextPage endCursor }
} }
QUERY

my $cursor = undef;
my $project = undef;

while (1) {
    my $page = query($project_query, { after => $cursor })->{projects};
    $project =
        grep { $_->{slugId} eq 'd6a29bedb6a1' } @{ $page->{nodes} };
    $project = undef unless defined $project;
    if ($project || !$page->{pageInfo}->{hasNextPage}) {
        last;
    }
    $cursor = $page->{pageInfo}->{endCursor};
}

if (!defined $project) {
    die "Project d6a29bedb6a1 not found or inaccessible.\n";
}

my $issues_query = <<'QUERY';
query($id: String!, $after: String) { project(id: $id) {
  issues(first: 100, after: $after) {
    nodes { identifier title description url state { name type } }
    pageInfo { hasNextPage endCursor }
  }
} }
QUERY

$cursor = undef;
my @issues;

while (1) {
    my $page =
        query($issues_query, { id => $project->{id}, after => $cursor })
        ->{project}->{issues};
    push @issues, @{ $page->{nodes} };
    if (!$page->{pageInfo}->{hasNextPage}) {
        last;
    }
    $cursor = $page->{pageInfo}->{endCursor};
}

print JSON::PP::encode(
    { project => $project, issues => \@issues },
    { pretty => 1, encode_bare => 1 }
);
