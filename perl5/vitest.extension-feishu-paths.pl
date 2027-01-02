# abstraction-provenance: {"artifact_sha256": "a78efbc2aa7420d487841d5e9166268f9911470f608d7d8a807d0db32acada3e", "source_sha256": "90521ae881abed10794e200344b6aefc12868400b4261af9c6ca0e55ad69d9d2", "target_language": "perl5"}
# vitest.extension-feishu-paths.mjs — portiert nach perl5
# Quelle: javascript, Manager: vitest.extension-feishu-paths.mjs
# Erzeugt: 2027-01-02 durch ABSTRACTIONS_MANAGER.py

use strict;
use warnings;

use parent;

our $FEISHU_EXTENSION_IDS = ["feishu"];

our $FEISHU_EXTENSION_TEST_ROOTS = map { bundled_plugin_root($_) } @$FEISHU_EXTENSION_IDS;

sub is_feishu_extension_root {
    my ($root) = @_;
    return 1 if grep { $_ eq $root } @$FEISHU_EXTENSION_TEST_ROOTS;
    return 0;
}

1;
