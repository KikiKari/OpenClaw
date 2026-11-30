#!/usr/bin/perl
# abstraction-provenance: {"artifact_sha256": "d8216c0ec77f967317b8a0b95ad8cb630c1bdde61b8ce57ec24f2ad1cfa1b0af", "source_sha256": "607cdbdcbfce529b9b5521717b1d53c64435592f99b51a89a84a23011a8372f2", "target_language": "perl5"}
# viewer.css — portiert nach perl5
# Quelle: css, Projects@abstractions:css/viewer.css
# Erzeugt: 2026-11-30 durch ABSTRACTIONS_MANAGER.py

use strict;
use warnings;
use File::Basename qw(dirname);
my $css_path = $ARGV[0] || 'viewer.css';
my $out_path = $ARGV[1] || 'viewer.html';

open my $fh, '<', $css_path or die "Cannot read $css_path: $!";
my $css = <$fh>;
close $fh;

my $html = <<"HTML";
<!DOCTYPE html>
<html lang="en">
<head>
<meta charset="UTF-8">
<title>Viewer</title>
<style>
$css
</style>
</head>
<body>
<div class="wrap">
  <header>
    <h1>Viewer</h1>
  </header>
  <div class="row">
    <div class="grid">
      <div class="card">
        <div class="player">
          <iframe src="https://example.com" allowfullscreen></iframe>
        </div>
        <div class="ph">
          <h2>Title</h2>
          <p class="meta">Stream</p>
        </div>
      </div>
    </div>
  </div>
</div>
</body>
</html>
HTML

open my $out_fh, '>', $out_path or die "Cannot write $out_path: $!";
print $out_fh $html;
close $out_fh;
