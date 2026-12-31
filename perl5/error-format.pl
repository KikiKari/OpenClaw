#!/path>/home/user/translate.pl
# abstraction-provenance: {"artifact_sha256": "f54406a73b422509909bbdfb05c6f69046241139e487120981d5c2cdfb142bb0", "source_sha256": "1e778e500865ec8868f293682d0359358b7999650097c0c5da223bbfb32103c5", "target_language": "perl5"}
# error-format.mjs — portiert nach perl5
# Quelle: javascript, Manager: error-format.mjs
# Erzeugt: 2026-12-31 durch ABSTRACTIONS_MANAGER.py

use strict;
use warnings;

sub format_error_message {
    my ($error) = @_;

    if (ref($error) eq 'GLOB' && $error->isa('Error')) {
        return $error->message || $error->name || 'Error';
    }

    return $error;
}

1;
__END__
formatErrorMessage = (error) => {
    if (error instanceof Error) {
        return error.message || error.name || "Error";
    }
    return String(error);
};
----- Ende error-format.mjs -----
