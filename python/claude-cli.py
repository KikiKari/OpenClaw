#!/usr/bin/env python3
# abstraction-provenance: {"artifact_sha256": "373cd2458a842747e5b5f75cbee2edba59f23515dbdfbed9d8e87c131fda3592", "source_sha256": "a14498ce13cd2173723c59f53c62b8fee2daa9a666a53d60c43897e117dd9cf8", "target_language": "python"}
# claude-cli.js — portiert nach python
# Quelle: javascript, OpenClaw@gateway1:network/claude-cli.js
# Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

"""
claude-cli.py - Command-line interface for Claude AI agent

Usage:
  python claude-cli.py "Your question here"
  echo "Your question" | python claude-cli.py
  python claude-cli.py --file prompt.txt

Environment:
  ANTHROPIC_API_KEY - Required API key
  CLAUDE_MODEL      - Optional model (default: claude-fable-5)
"""

import os
import sys
import argparse
from typing import List
from anthropic import Anthropic


def get_api_key() -> str:
    """Get API key from environment variable."""
    api_key = os.environ.get('ANTHROPIC_API_KEY')
    if not api_key:
        print('Error: ANTHROPIC_API_KEY environment variable is required', file=sys.stderr)
        sys.exit(1)
    return api_key


def read_prompt_from_args(args: List[str]) -> str:
    """Read prompt from command line arguments or stdin."""
    parser = argparse.ArgumentParser(description='Claude CLI')
    parser.add_argument('prompt', nargs='*', help='Prompt text')
    parser.add_argument('--file', '-f', help='Read prompt from file')
    
    parsed_args = parser.parse_args(args)
    
    if parsed_args.file:
        try:
            with open(parsed_args.file, 'r', encoding='utf-8') as f:
                return f.read()
        except FileNotFoundError:
            print(f'Error: File not found: {parsed_args.file}', file=sys.stderr)
            sys.exit(1)
        except Exception as e:
            print(f'Error reading file: {e}', file=sys.stderr)
            sys.exit(1)
    elif parsed_args.prompt:
        return ' '.join(parsed_args.prompt)
    elif not sys.stdin.isatty():
        # Read from stdin
        return sys.stdin.read()
    else:
        return ''


def main():
    """Main function."""
    # Check API key
    api_key = get_api_key()
    
    # Get model from environment or use default
    model = os.environ.get('CLAUDE_MODEL', 'claude-3-haiku-20240307')
    
    # Initialize client
    client = Anthropic(api_key=api_key)
    
    # Parse arguments and get prompt
    prompt = read_prompt_from_args(sys.argv[1:])
    
    if not prompt.strip():
        print('Error: No prompt provided', file=sys.stderr)
        print('Usage: claude-cli "your question"', file=sys.stderr)
        sys.exit(1)
    
    try:
        response = client.messages.create(
            model=model,
            max_tokens=4096,
            messages=[{"role": "user", "content": prompt}]
        )
        
        # Extract and print response text
        texts = [content.text for content in response.content if content.type == 'text']
        print('\n'.join(texts))
        
    except Exception as error:
        print(f'Error: {error}', file=sys.stderr)
        sys.exit(1)


if __name__ == '__main__':
    main()
