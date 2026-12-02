#!/usr/bin/env python3
# abstraction-provenance: {"artifact_sha256": "e0ab3a34aaf0e8c6d29d3773f1c551aa6152cdfca25782853a44d9b57fbbcf84", "source_sha256": "38476e9a299fa7e2f81820028a4b70ddb0e2fc16410a97cd30c4d688dca56843", "target_language": "python"}
# claude-cli.js — portiert nach python
# Quelle: javascript, OpenClaw@gateway2:tools/claude-cli.js
# Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

"""
claude-cli.py - Command-line interface for Claude AI agent

Usage:
  python claude-cli.py "Your question here"
  echo "Your question" | python claude-cli.py
  python claude-cli.py --file prompt.txt

Environment:
  ANTHROPIC_API_KEY - Required API key
  CLAUDE_MODEL      - Optional model (default: claude-haiku-4-5)
"""

import os
import sys
import argparse
from typing import Optional
import asyncio
import aiohttp
import json

MODEL = os.environ.get('CLAUDE_MODEL', 'claude-3-haiku-20240307')

async def call_claude_api(prompt: str, api_key: str) -> str:
    """Call the Claude API with the given prompt and return the response text."""
    url = "https://api.anthropic.com/v1/messages"
    headers = {
        "x-api-key": api_key,
        "anthropic-version": "2023-06-01",
        "content-type": "application/json"
    }
    data = {
        "model": MODEL,
        "max_tokens": 4096,
        "messages": [{"role": "user", "content": prompt}]
    }
    
    async with aiohttp.ClientSession() as session:
        async with session.post(url, headers=headers, json=data) as response:
            if response.status != 200:
                error_text = await response.text()
                raise Exception(f"API request failed with status {response.status}: {error_text}")
            
            result = await response.json()
            
            # Extract text content from response
            texts = []
            for content in result.get("content", []):
                if content.get("type") == "text":
                    texts.append(content.get("text", ""))
            
            return "\n".join(texts)

def read_from_stdin() -> str:
    """Read input from stdin if available."""
    if not sys.stdin.isatty():
        return sys.stdin.read()
    return ""

async def main():
    # Check API key
    api_key = os.environ.get('ANTHROPIC_API_KEY')
    if not api_key:
        print('Error: ANTHROPIC_API_KEY environment variable is required', file=sys.stderr)
        sys.exit(1)

    # Parse arguments
    parser = argparse.ArgumentParser(description='Command-line interface for Claude AI agent')
    parser.add_argument('prompt', nargs='*', help='The prompt to send to Claude')
    parser.add_argument('--file', '-f', help='Read prompt from file')
    
    args = parser.parse_args()
    
    prompt = ""
    
    if args.file:
        try:
            with open(args.file, 'r', encoding='utf-8') as f:
                prompt = f.read()
        except FileNotFoundError:
            print(f'Error: File "{args.file}" not found', file=sys.stderr)
            sys.exit(1)
        except Exception as e:
            print(f'Error reading file: {e}', file=sys.stderr)
            sys.exit(1)
    elif args.prompt:
        prompt = " ".join(args.prompt)
    else:
        prompt = read_from_stdin()

    if not prompt.strip():
        print('Error: No prompt provided', file=sys.stderr)
        print('Usage: claude-cli "your question"', file=sys.stderr)
        sys.exit(1)

    try:
        response_text = await call_claude_api(prompt, api_key)
        print(response_text)
    except Exception as error:
        print(f'Error: {error}', file=sys.stderr)
        sys.exit(1)

if __name__ == "__main__":
    asyncio.run(main())
