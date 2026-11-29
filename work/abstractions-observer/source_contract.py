"""Deterministic source correction contract; never transmit credentials."""
import ast
import hashlib


def digest(text):
    return hashlib.sha256(text.encode('utf-8')).hexdigest()


def propose(original, source_sha256, language):
    if not isinstance(original, str) or digest(original) != source_sha256:
        raise ValueError('source_correction_source_hash_mismatch')
    # Only Python's leading UTF-8 signature is normalized. No arbitrary edits.
    if language != 'python' or not original.startswith('\ufeff'):
        return None
    payload = original[1:]
    try:
        ast.parse(payload)
    except SyntaxError:
        return None
    return {'source_contract_version': 2, 'original_source_text': original,
            'source_text': payload, 'source_sha256': source_sha256,
            'payload_sha256': digest(payload), 'correction_rule': 'strip_utf8_bom_v1'}


def verify(job):
    if job.get('source_contract_version') != 2:
        raise ValueError('source_correction_unsupported')
    original = job.get('original_source_text')
    payload = job.get('source_text')
    if not isinstance(original, str) or digest(original) != job.get('source_sha256'):
        raise ValueError('source_correction_source_hash_mismatch')
    if not isinstance(payload, str) or digest(payload) != job.get('payload_sha256'):
        raise ValueError('source_correction_corrected_hash_mismatch')
    if (job.get('source_language') != 'python' or job.get('correction_rule') != 'strip_utf8_bom_v1'
            or not original.startswith('\ufeff') or original[1:] != payload):
        raise ValueError('source_correction_rejected')
    return True
