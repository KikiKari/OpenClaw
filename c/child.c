// abstraction-provenance: {"artifact_sha256": "99aff9ebcf22e4874fa08e8f2bee2c86cdd4f78a893767d406e1f3317779ad85", "source_sha256": "b8fa852757ea26959778992a4985b2fc0a35da72b550692b444ccd669260f014", "target_language": "c"}
// child.js — portiert nach c
// Quelle: javascript, Manager: child.js
// Erzeugt: 2027-01-01 durch ABSTRACTIONS_MANAGER.py

#include <stdio.h>
#include <stdlib.h>
#include <signal.h>
#include <unistd.h>

static int keep_alive_timer;

static void shutdown(void)
{
    if (keep_alive_timer != 0)
    {
        alarm(keep_alive_timer);
        keep_alive_timer = 0;
    }
    exit(0);
}

int main(void)
{
    printf("ready\n");
    fflush(stdout);

    keep_alive_timer = 1000;
    alarm(keep_alive_timer);

    signal(SIGTERM, shutdown);
    signal(SIGINT, shutdown);

    return 0;
}
