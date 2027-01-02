"""Read bounded, recent manager validation diagnostics without exposing log content."""
import datetime
import re
from pathlib import Path

LANGUAGES = frozenset({'javascript','perl5','powershell','python','shell','tcl','perl6','ruby','lua','go','java','c','cpp','php','fsharp','css'})
LINE = re.compile(r'^(\d{4}-\d\d-\d\d \d\d:\d\d:\d\d)\s*\|\s*WARNING\s*\|.*?\|\s*(\w+): verworfen — (.+)$')
MISSING = ('Interpreter fehlt','Fremdmodul fehlt','Syntaxpruefer oder Grammatik nicht verfuegbar','Syntaxpruefung nicht moeglich','kein Syntaxpruefer konfiguriert')

TRANSPORT_LINE = re.compile(r'^(\d{4}-\d\d-\d\d \d\d:\d\d:\d\d)\s*\|\s*WARNING\s*\|.*?\|\s*(?:.*? -> (\w+): Node (node[1-6]) meldet (failed|unknown|not_in_memory) \(([a-z_]+)\)|(\w+): Auftragsstatus ([a-zA-Z_: ]+))$')
TRANSPORT_REASONS = frozenset({'provider_permission', 'provider_invalid_request', 'provider_model_unavailable',
    'provider_billing', 'provider_authentication', 'provider_rate_limit', 'provider_timeout',
    'provider_transport', 'provider_server_error', 'provider_http_error', 'provider_usage_limit',
    'provider_invalid_response', 'provider_response_too_large', 'provider_invalid_json',
    'provider_missing_fields', 'provider_incomplete_finish', 'provider_empty_content'})
NODE_REASONS = frozenset({'source_transfer_failed','worker_capacity','worker_unavailable','worker_job_already_admitted','node_process_restarted',
    'worker_invalid_response','source_correction_unsupported','source_correction_source_hash_mismatch',
    'source_correction_corrected_hash_mismatch','source_correction_rejected'})
DETAIL_LINE = re.compile(r'^(\d{4}-\d\d-\d\d \d\d:\d\d:\d\d)\s*\|\s*WARNING\s*\|.*?\|\s*provider_detail node=(node[1-6]) model=([A-Za-z0-9_.:/-]{1,160}) provider=(openai|openrouter|ollama|docker) reason=([a-z_]+) http=(\d{1,3})$')
MODEL_SELECTION_LINE = re.compile(r'^(\d{4}-\d\d-\d\d \d\d:\d\d:\d\d)\s*\|\s*WARNING\s*\|.*?\|\s*(\w+): Kein externes Modell für (node[3-6]) konfiguriert$')

def scan_transport(path, *, now=None, max_age=10800, max_bytes=524288):
    """Return bounded status observations; never infer a retry from missing state."""
    now = now or datetime.datetime.now().astimezone()
    with Path(path).open('rb') as f:
        size = f.seek(0, 2); f.seek(max(0, size-max_bytes)); data = f.read(max_bytes).decode('utf-8', 'replace')
    found = {}
    generic = {'attempt is not known by the node': 'node_attempt_not_in_memory',
               'attempt is unresolved': 'node_attempt_pending',
               'Gateway request failed': 'node_gateway_request_failed',
               'status identity mismatch': 'node_attempt_identity_mismatch'}
    for line in data.splitlines():
        selection = MODEL_SELECTION_LINE.match(line)
        if selection:
            stamp, language, node = selection.groups()
            try: age = (now-datetime.datetime.strptime(stamp, '%Y-%m-%d %H:%M:%S').astimezone()).total_seconds()
            except (ValueError, OverflowError): continue
            if 0 <= age <= max_age and language in LANGUAGES:
                rule = 'worker_external_model_unavailable'
                found[(node, language, rule)] = {'node': node, 'language': language, 'rule': rule}
            continue
        detail_match = DETAIL_LINE.match(line)
        if detail_match:
            stamp, node, model, provider, reason, http = detail_match.groups()
            try: age = (now-datetime.datetime.strptime(stamp, '%Y-%m-%d %H:%M:%S').astimezone()).total_seconds()
            except (ValueError, OverflowError): continue
            if 0 <= age <= max_age and reason in TRANSPORT_REASONS and (int(http) == 0 or 100 <= int(http) <= 599):
                found[(node, model, provider, reason, http)] = {'node':node, 'language':'unspecified', 'model':model, 'provider':provider, 'http_status':int(http) or None, 'rule':reason}
            continue
        match = TRANSPORT_LINE.match(line)
        if not match: continue
        stamp, language, node, status, reason, fallback_language, detail = match.groups()
        try: age = (now-datetime.datetime.strptime(stamp, '%Y-%m-%d %H:%M:%S').astimezone()).total_seconds()
        except (ValueError, OverflowError): continue
        if not 0 <= age <= max_age: continue
        language = language or fallback_language
        if language not in LANGUAGES: continue
        if status == 'not_in_memory': state = 'node_attempt_not_in_memory'
        elif status == 'unknown': state = reason if reason in NODE_REASONS else 'node_attempt_unknown'
        elif status == 'failed': state = reason if reason in TRANSPORT_REASONS | NODE_REASONS else 'worker_unclassified'
        elif detail.startswith('worker_failed:'):
            reason = detail.partition(':')[2]
            state = reason if reason in TRANSPORT_REASONS | NODE_REASONS else 'worker_unclassified'
        elif detail.startswith('worker_unknown:'):
            reason = detail.partition(':')[2]
            state = reason if reason in NODE_REASONS else 'node_attempt_unknown'
        else: state = generic.get(detail)
        if state:
            found[(node or 'unspecified', language, state)] = {'node': node or 'unspecified', 'language': language, 'rule': state}
    return list(found.values())

def scan(path, *, now=None, max_age=10800, max_bytes=524288):
    path=Path(path); now=now or datetime.datetime.now().astimezone(); found={}
    with path.open('rb') as f:
        size=f.seek(0,2); f.seek(max(0,size-max_bytes)); data=f.read(max_bytes).decode('utf-8','replace')
    for line in data.splitlines():
        match=LINE.match(line)
        if not match: continue
        stamp,language,reason=match.groups()
        if language not in LANGUAGES: continue
        try: age=(now-datetime.datetime.strptime(stamp,'%Y-%m-%d %H:%M:%S').astimezone()).total_seconds()
        except (ValueError,OverflowError): continue
        if not 0 <= age <= max_age: continue
        if reason.startswith('Fremdmodul fehlt'): state='syntax_checker_missing_dependency'
        elif any(reason.startswith(x) for x in MISSING): state='validation_tool_unavailable'
        elif reason.startswith(('Syntaxfehler','PHP-Datei muss mit')): state='language_syntax_validation_failed'
        else: continue
        module = None
        if state == 'syntax_checker_missing_dependency' and language == 'perl5':
            match_module = re.search(r'\(Perl-Modul ([A-Za-z_][A-Za-z0-9_]*(?:::[A-Za-z_][A-Za-z0-9_]*)*)\)$', reason)
            if match_module and len(match_module.group(1)) <= 160:
                module = match_module.group(1)
        event = {'language':language,'rule':state}
        if module:
            event['module'] = module
        found[(language,state,module)] = event
    return list(found.values())
