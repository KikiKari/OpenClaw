#!/usr/bin/perl
# abstraction-provenance: {"artifact_sha256": "72f9ba794cb1829acdc32ce3121c23f06979b74f7814a0581494682ee40c66f7", "source_sha256": "77eca70a7a8f9c0ff8dc240b14d8c37999854c241e031b8167e1fcd650cbd334", "target_language": "perl5"}
# install_cron.py — portiert nach perl5
# Quelle: python, OpenClaw@gateway1:skills/db-maintainer/scripts/install_cron.py
# auch in: OpenClaw@gateway2:skills/db-maintainer/scripts/install_cron.py
# Erzeugt: 2026-11-30 durch ABSTRACTIONS_MANAGER.py

use strict;
use warnings;
use JSON;
use File::Path qw(make_path);
use File::Spec;

# Installiert den DB-Maintainer als Cron-Job

my $CRON_JOB = <<'EOF';
# DB Maintainer - Alle 30 Minuten
*/30 * * * * cd /home/openclaw/.openclaw/workspace && python3 skills/db-maintainer/scripts/db_maintainer.py >> logs/db-maintainer/cron.log 2>&1
EOF

sub install_cron {
    my $workspace = "/home/openclaw/.openclaw/workspace";
    my $cron_dir = "$workspace/crons";
    my $cron_file = "$cron_dir/db-maintainer.cron";

    # Erstelle das Verzeichnis falls es nicht existiert
    make_path($cron_dir) unless -d $cron_dir;

    # Schreibe die Cron-Job-Datei
    open(my $fh, '>', $cron_file) or die "Kann $cron_file nicht öffnen: $!";
    print $fh $CRON_JOB;
    close($fh);

    print "✅ Cron-Job installiert: $cron_file\n";
    print "   Füge zu crontab hinzu mit: crontab < crons/db-maintainer.cron\n";

    # Auch in OpenClaw cron registrieren
    my $jobs_json = "$workspace/.openclaw/cron/jobs.json";
    if (-e $jobs_json) {
        # Lese die bestehende JSON-Datei
        open(my $json_fh, '<', $jobs_json) or die "Kann $jobs_json nicht öffnen: $!";
        local $/;
        my $json_text = <$json_fh>;
        close($json_fh);

        my $jobs = decode_json($json_text // '{}');

        # Aktualisiere oder füge den db-maintainer Job hinzu
        $jobs->{'db-maintainer'} = {
            schedule => '*/30 * * * *',
            command  => 'python3 skills/db-maintainer/scripts/db_maintainer.py',
            enabled  => JSON::true,
        };

        # Schreibe die aktualisierte JSON-Datei
        open(my $out_fh, '>', $jobs_json) or die "Kann $jobs_json nicht schreiben: $!";
        print $out_fh encode_json($jobs);
        close($out_fh);

        print "✅ In OpenClaw cron registriert\n";
    }
}

# Hauptprogramm
install_cron() unless caller;
