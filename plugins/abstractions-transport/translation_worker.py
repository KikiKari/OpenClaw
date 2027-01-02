#!/usr/bin/env python3
"""Experimental JSON/stdin translation worker; not the historical runner.

The launcher must execute this process on the authorized node. --node is an
operator configuration check, not cryptographic proof of execution location.
"""
from __future__ import annotations

import argparse
import json
import os
from pathlib import Path
import shlex
import sys
import time
import urllib.error
import urllib.request
import re

from reconstructed_transport import IDENTITY, INPUTS, MAX_REQUEST_BYTES, MAX_RESPONSE_BYTES
from model_provider import resolve_model

API_URL = "https://openrouter.ai/api/v1/chat/completions"
MODELS = (
    'openrouter/deepseek/deepseek-v4.1-flash-1017',
    'openrouter/z-ai/glm-5.3',
    'openrouter/qwen/qwen3-coder-next',
    'openrouter/nvidia/nemotron-3-ultra-550b-a55b:free',
    'openai/gpt-6-luna',
)
ATTEMPTS = 3
MODEL_TIMEOUT = 240


class TranslationFailure(ValueError):
    """A sanitized, stable failure category; never contains provider text."""
    def __init__(self, category, diagnostics=None):
        self.category = category
        self.diagnostics = diagnostics or []
        super().__init__(category)


def translate(job, node, api_key, *, opener=urllib.request.urlopen, sleep=time.sleep):
    if not isinstance(job, dict) or any(not isinstance(job.get(k), str) or not job[k].strip()
                                        for k in IDENTITY + INPUTS):
        raise TranslationFailure("worker_invalid_job")
    if job["selected_node"] != node:
        raise TranslationFailure("worker_node_mismatch")
    hint = job.get("markup_hint", "")
    if not isinstance(hint, str):
        raise TranslationFailure("worker_invalid_job")
    prompt = (f"Portiere die folgende Datei {job['source_name']} von {job['source_language']} "
              f"nach {job['target_description']}.\n")
    if hint:
        prompt += hint + "\n"
    prompt += f"\n----- Beginn {job['source_name']} -----\n{job['source_text']}\n----- Ende {job['source_name']} -----"
    settings = job.get("model_settings")
    if settings is None:
        override = os.environ.get("ABSTRACTIONS_MODELL")
        models, attempts, model_timeout = ((override,) if override else MODELS), ATTEMPTS, MODEL_TIMEOUT
    else:
        if not isinstance(settings, dict):
            raise TranslationFailure("worker_invalid_settings")
        models, attempts, model_timeout = (settings.get("models"), settings.get("attempts"),
                                           settings.get("timeout_seconds"))
        if (not isinstance(models, list) or not models or len(models) > 16 or
            any(not isinstance(model, str) or not model.strip() for model in models) or
            type(attempts) is not int or not 1 <= attempts <= 3 or
            type(model_timeout) is not int or not 1 <= model_timeout <= MODEL_TIMEOUT):
            raise TranslationFailure("worker_invalid_settings")
    failures = set()
    diagnostics = []
    for model in models:
        url, provider_model, credential, provider = resolve_model(model, api_key)
        if provider in ("openai", "openrouter") and not credential:
            failures.add("provider_authentication")
            diagnostics.append({'model': model, 'provider': provider, 'reason': 'provider_authentication'})
            continue
        for attempt in range(1, attempts + 1):
            payload = {"model": provider_model,
                       "messages": [{"role": "system", "content": job["system_prompt"]},
                                    {"role": "user", "content": prompt}],
                       "temperature": 0.1, "max_tokens": 8000}
            headers = {"Content-Type": "application/json"}
            if credential and provider in ("openai", "openrouter"):
                headers["Authorization"] = "Bearer " + credential
            if provider == "openrouter":
                headers.update({"HTTP-Referer": "https://github.com/KikiKari/Projects",
                                "X-Title": "Abstractions Manager"})
            request = urllib.request.Request(url, data=json.dumps(payload).encode("utf-8"), headers=headers)
            try:
                with opener(request, timeout=model_timeout) as result:
                    raw = result.read(MAX_RESPONSE_BYTES + 1)
                if len(raw) > MAX_RESPONSE_BYTES:
                    raise TranslationFailure("provider_response_too_large")
                try:
                    document = json.loads(raw)
                except (ValueError, UnicodeDecodeError):
                    raise TranslationFailure("provider_invalid_json") from None
                try:
                    choice = document["choices"][0]
                    code = choice["message"]["content"]
                    finish = choice["finish_reason"]
                except (TypeError, KeyError, IndexError):
                    raise TranslationFailure("provider_missing_fields") from None
                if finish != "stop":
                    raise TranslationFailure("provider_incomplete_finish")
                if not isinstance(code, str) or not code.strip():
                    raise TranslationFailure("provider_empty_content")
                safe_diagnostics = [d for d in diagnostics if re.fullmatch(r'[A-Za-z0-9_.:/-]{1,160}', d['model'])][-48:]
                return {**{key: job[key] for key in IDENTITY}, "status": "ok", "code": code,
                        "diagnostics": safe_diagnostics}
            except urllib.error.HTTPError as error:
                status = error.code
                try:
                    message = error.read(8192).decode("utf-8", "replace").lower()
                except (OSError, AttributeError):
                    message = ""
                if "usage limit exceeded" in message:
                    failures.add("provider_usage_limit")
                reason = {400: "provider_invalid_request", 401: "provider_authentication", 402: "provider_billing",
                              403: "provider_permission", 404: "provider_model_unavailable", 429: "provider_rate_limit"}.get(
                                  status, "provider_server_error" if status >= 500 else "provider_http_error")
                failures.add(reason)
                diagnostics.append({'model': model, 'provider': provider, 'reason': reason, 'http_status': status})
                error.close()
                if status in (400, 401, 402, 404):
                    break
            except TimeoutError:
                failures.add("provider_timeout")
                diagnostics.append({'model': model, 'provider': provider, 'reason': 'provider_timeout'})
            except urllib.error.URLError:
                failures.add("provider_transport")
                diagnostics.append({'model': model, 'provider': provider, 'reason': 'provider_transport'})
            except TranslationFailure as error:
                failures.add(error.category)
            except (ValueError, TypeError, KeyError, IndexError):
                failures.add("provider_invalid_response")
            sleep(min(2 ** attempt, 20))
    # Deterministic precedence keeps billing and credentials visible when several models fail.
    precedence = ("provider_usage_limit", "provider_billing", "provider_authentication", "provider_permission", "provider_rate_limit",
                  "provider_invalid_request", "provider_model_unavailable", "provider_server_error",
                  "provider_timeout", "provider_transport", "provider_response_too_large", "provider_invalid_json",
                  "provider_missing_fields", "provider_incomplete_finish", "provider_empty_content",
                  "provider_invalid_response", "provider_http_error")
    # Limit and validate identifiers: never return provider response bodies or credentials.
    diagnostics = [d for d in diagnostics if re.fullmatch(r'[A-Za-z0-9_.:/-]{1,160}', d['model'])][-48:]
    raise TranslationFailure(next((name for name in precedence if name in failures), "worker_failed"), diagnostics)


def load_provider_environment(path=None):
    """Load missing provider settings from the existing node environment file."""
    path = path or Path(os.environ.get('OPENCLAW_STATE_DIR', Path.home() / '.openclaw')) / '.env'
    allowed = {'OPENROUTER_API_KEY', 'OPENAI_API_KEY', 'OLLAMA_API_KEY',
               'ABSTRACTIONS_LOCAL_PROVIDER', 'ABSTRACTIONS_LOCAL_API_BASE'}
    try:
        lines = Path(path).read_text(encoding='utf-8').splitlines()
    except FileNotFoundError:
        return
    for line in lines:
        try:
            parts = shlex.split(line, comments=True)
        except ValueError:
            continue
        if parts and '=' in parts[0]:
            key, value = parts[0].split('=', 1)
            if key in allowed and value:
                os.environ.setdefault(key, value)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--node", required=True)
    args = parser.parse_args()
    try:
        if args.node == 'node5' and os.name == 'nt' and os.environ.get('LOCALAPPDATA'):
            load_provider_environment(Path(os.environ['LOCALAPPDATA']) / 'OpenClawNode5Abstractions' / '.env')
        else:
            load_provider_environment()
        raw = sys.stdin.buffer.read(MAX_REQUEST_BYTES + 1)
        if len(raw) > MAX_REQUEST_BYTES:
            raise ValueError("request exceeds limit")
        job = json.loads(raw)
        if isinstance(job, dict) and "source_transfer" in job:
            from source_transfer import restore
            try:
                restore(job, args.node)
            except (OSError, ValueError, KeyError, TypeError, AttributeError) as exc:
                raise TranslationFailure("source_transfer_failed") from exc
        response = translate(job, args.node, os.environ.get("OPENROUTER_API_KEY", ""))
        response["diagnostic_contract"] = "provider-errors-v2"
        encoded = json.dumps(response, ensure_ascii=False).encode("utf-8")
        if len(encoded) > MAX_RESPONSE_BYTES:
            raise ValueError("response exceeds limit")
        sys.stdout.buffer.write(encoded + b"\n")
        return 0
    except (ValueError, TypeError, KeyError, IndexError, OSError, urllib.error.URLError) as error:
        # Only a fixed category is returned. Never include requests, bodies or credentials.
        reason = error.category if isinstance(error, TranslationFailure) else "worker_input_or_system"
        diagnostic = error.diagnostics if isinstance(error, TranslationFailure) else []
        print(json.dumps({"status": "error", "reason": reason, "diagnostics": diagnostic,
                          "diagnostic_contract": "provider-errors-v2"}), flush=True)
        return 1


if __name__ == "__main__":
    sys.exit(main())
