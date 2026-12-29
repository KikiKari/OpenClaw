#!/usr/bin/env node
// abstraction-provenance: {"artifact_sha256": "ac4411c736ba923f453391d59a6d79f64bc1af1e2982abd9c0f0aec991b9770a", "source_sha256": "63ac92b2e676f13e73b08c12a07b49d94bcdbf50b4502d0dedb1930c65ca036e", "target_language": "javascript"}
// template.css — portiert nach javascript
// Quelle: css, workspace@local:skills/github-clones/openclaw/src/auto-reply/reply/export-html/template.css
// Erzeugt: 2026-12-29 durch ABSTRACTIONS_MANAGER.py

'use strict';

const fs = require('node:fs');

const R = (selector, declarations = {}) => ({ type: 'rule', selector, declarations });
const C = (text) => ({ type: 'comment', text });
const A = (header, children) => ({ type: 'at', header, children });

const stylesheet = [
  R(':root', {}),
  C(''),
  R('*', {
    margin: '0',
    padding: '0',
    'box-sizing': 'border-box',
  }),
  C(''),
  R(':root', {
    '--line-height': '18px',
  }),
  C(''),
  R('body', {
    'font-family': 'ui-monospace, "Cascadia Code", "Source Code Pro", Menlo, Consolas, "DejaVu Sans Mono", monospace',
    'font-size': '12px',
    'line-height': 'var(--line-height)',
    color: 'var(--text)',
    background: 'var(--body-bg)',
  }),
  C(''),
  R('#app', {
    display: 'flex',
    'min-height': '100vh',
  }),
  C('Sidebar'),
  R('#sidebar', {
    width: '400px',
    background: 'var(--container-bg)',
    'flex-shrink': '0',
    display: 'flex',
    'flex-direction': 'column',
    position: 'sticky',
    top: '0',
    height: '100vh',
    'border-right': '1px solid var(--dim)',
  }),
  C(''),
  R('.sidebar-header', {
    padding: '8px 12px',
    'flex-shrink': '0',
  }),
  C(''),
  R('.sidebar-controls', {
    padding: '8px 8px 4px 8px',
  }),
  C(''),
  R('.sidebar-search', {
    width: '100%',
    'box-sizing': 'border-box',
    padding: '4px 8px',
    'font-size': '11px',
    'font-family': 'inherit',
    background: 'var(--body-bg)',
    color: 'var(--text)',
    border: '1px solid var(--dim)',
    'border-radius': '3px',
  }),
  C(''),
  R('.sidebar-filters', {
    display: 'flex',
    padding: '4px 8px 8px 8px',
    gap: '4px',
    'align-items': 'center',
    'flex-wrap': 'wrap',
  }),
  C(''),
  R('.sidebar-search:focus', {
    outline: 'none',
    'border-color': 'var(--accent)',
  }),
  C(''),
  R('.sidebar-search::placeholder', {
    color: 'var(--muted)',
  }),
  C(''),
  R('.filter-btn', {
    padding: '3px 8px',
    'font-size': '10px',
    'font-family': 'inherit',
    background: 'transparent',
    color: 'var(--muted)',
    border: '1px solid var(--dim)',
    'border-radius': '3px',
    cursor: 'pointer',
  }),
  C(''),
  R('.filter-btn:hover', {
    color: 'var(--text)',
    'border-color': 'var(--text)',
  }),
  C(''),
  R('.filter-btn.active', {
    background: 'var(--accent)',
    color: 'var(--body-bg)',
    'border-color': 'var(--accent)',
  }),
  C(''),
  R('.sidebar-close', {
    display: 'none',
    padding: '3px 8px',
    'font-size': '12px',
    'font-family': 'inherit',
    background: 'transparent',
    color: 'var(--muted)',
    border: '1px solid var(--dim)',
    'border-radius': '3px',
    cursor: 'pointer',
    'margin-left': 'auto',
  }),
  C(''),
  R('.sidebar-close:hover', {
    color: 'var(--text)',
    'border-color': 'var(--text)',
  }),
  C(''),
  R('.tree-container', {
    flex: '1',
    overflow: 'auto',
    padding: '4px 0',
  }),
  C(''),
  R('.tree-node', {
    padding: '0 8px',
    cursor: 'pointer',
    display: 'flex',
    'align-items': 'baseline',
    'font-size': '11px',
    'line-height': '13px',
    'white-space': 'nowrap',
  }),
  C(''),
  R('.tree-node:hover', {
    background: 'var(--selectedBg)',
  }),
  C(''),
  R('.tree-node.active', {
    background: 'var(--selectedBg)',
  }),
  C(''),
  R('.tree-node.active .tree-content', {
    'font-weight': 'bold',
  }),
  C(''),
  R('.tree-node.in-path', {
    background: 'color-mix(in srgb, var(--accent) 10%, transparent)',
  }),
  C(''),
  R('.tree-node:not(.in-path)', {
    opacity: '0.5',
  }),
  C(''),
  R('.tree-node:not(.in-path):hover', {
    opacity: '1',
  }),
  C(''),
  R('.tree-prefix', {
    color: 'var(--muted)',
    'flex-shrink': '0',
    'font-family': 'monospace',
    'white-space': 'pre',
  }),
  C(''),
  R('.tree-marker', {
    color: 'var(--accent)',
    'flex-shrink': '0',
  }),
  C(''),
  R('.tree-content', {
    color: 'var(--text)',
  }),
  C(''),
  R('.tree-role-user', {
    color: 'var(--accent)',
  }),
  C(''),
  R('.tree-role-assistant', {
    color: 'var(--success)',
  }),
  C(''),
  R('.tree-role-tool', {
    color: 'var(--muted)',
  }),
  C(''),
  R('.tree-muted', {
    color: 'var(--muted)',
  }),
  C(''),
  R('.tree-error', {
    color: 'var(--error)',
  }),
  C(''),
  R('.tree-compaction', {
    color: 'var(--borderAccent)',
  }),
  C(''),
  R('.tree-branch-summary', {
    color: 'var(--warning)',
  }),
  C(''),
  R('.tree-custom-message', {
    color: 'var(--customMessageLabel)',
  }),
  C(''),
  R('.tree-status', {
    padding: '4px 12px',
    'font-size': '10px',
    color: 'var(--muted)',
    'flex-shrink': '0',
  }),
  C('Main content'),
  R('#content', {
    flex: '1',
    'overflow-y': 'auto',
    padding: 'var(--line-height) calc(var(--line-height) * 2)',
    display: 'flex',
    'flex-direction': 'column',
    'align-items': 'center',
  }),
  C(''),
  R('#content > *', {
    width: '100%',
    'max-width': '800px',
  }),
  C('Help bar'),
  R('.help-bar', {
    'font-size': '11px',
    color: 'var(--warning)',
    'margin-bottom': 'var(--line-height)',
    display: 'flex',
    'align-items': 'center',
    gap: '12px',
  }),
  C(''),
  R('.download-json-btn', {
    'font-size': '10px',
    padding: '2px 8px',
    background: 'var(--container-bg)',
    border: '1px solid var(--border)',
    'border-radius': '3px',
    color: 'var(--text)',
    cursor: 'pointer',
    'font-family': 'inherit',
  }),
  C(''),
  R('.download-json-btn:hover', {
    background: 'var(--hover)',
    'border-color': 'var(--borderAccent)',
  }),
  C('Header'),
  R('.header', {
    background: 'var(--container-bg)',
    'border-radius': '4px',
    padding: 'var(--line-height)',
    'margin-bottom': 'var(--line-height)',
  }),
  C(''),
  R('.header h1', {
    'font-size': '12px',
    'font-weight': 'bold',
    color: 'var(--borderAccent)',
    'margin-bottom': 'var(--line-height)',
  }),
  C(''),
  R('.header-info', {
    display: 'flex',
    'flex-direction': 'column',
    gap: '0',
    'font-size': '11px',
  }),
  C(''),
  R('.info-item', {
    color: 'var(--dim)',
    display: 'flex',
    'align-items': 'baseline',
  }),
  C(''),
  R('.info-label', {
    'font-weight': '600',
    'margin-right': '8px',
    'min-width': '100px',
  }),
  C(''),
  R('.info-value', {
    color: 'var(--text)',
    flex: '1',
  }),
  C('Messages'),
  R('#messages', {
    display: 'flex',
    'flex-direction': 'column',
    gap: 'var(--line-height)',
  }),
  C(''),
  R('.message-timestamp', {
    'font-size': '10px',
    color: 'var(--dim)',
    opacity: '0.8',
  }),
  C(''),
  R('.user-message', {
    background: 'var(--userMessageBg)',
    color: 'var(--userMessageText)',
    padding: 'var(--line-height)',
    'border-radius': '4px',
    position: 'relative',
  }),
  C(''),
  R('.assistant-message', {
    padding: '0',
    position: 'relative',
  }),
  C('Copy link button - appears on hover'),
  R('.copy-link-btn', {
    position: 'absolute',
    top: '8px',
    right: '8px',
    width: '28px',
    height: '28px',
    padding: '6px',
    background: 'var(--container-bg)',
    border: '1px solid var(--dim)',
    'border-radius': '4px',
    color: 'var(--muted)',
    cursor: 'pointer',
    opacity: '0',
    transition: 'opacity 0.15s, background 0.15s, color 0.15s',
    display: 'flex',
    'align-items': 'center',
    'justify-content': 'center',
    'z-index': '10',
  }),
  C(''),
  R('.user-message:hover .copy-link-btn,\n.assistant-message:hover .copy-link-btn', {
    opacity: '1',
  }),
  C(''),
  R('.copy-link-btn:hover', {
    background: 'var(--accent)',
    color: 'var(--body-bg)',
    'border-color': 'var(--accent)',
  }),
  C(''),
  R('.copy-link-btn.copied', {
    background: 'var(--success, #22c55e)',
    color: 'white',
    'border-color': 'var(--success, #22c55e)',
  }),
  C('Highlight effect for deep-linked messages'),
  R('.user-message.highlight,\n.assistant-message.highlight', {
    animation: 'highlight-pulse 2s ease-out',
  }),
  A('@keyframes highlight-pulse', [
    R('0%', {
      'box-shadow': '0 0 0 3px var(--accent)',
    }),
    R('100%', {
      'box-shadow': '0 0 0 0 transparent',
    }),
  ]),
  C(''),
  R('.assistant-message > .message-timestamp', {
    'padding-left': 'var(--line-height)',
  }),
  C(''),
  R('.assistant-text', {
    padding: 'var(--line-height)',
    'padding-bottom': '0',
  }),
  C(''),
  R('.message-timestamp + .assistant-text,\n.message-timestamp + .thinking-block', {
    'padding-top': '0',
  }),
  C(''),
  R('.thinking-block + .assistant-text', {
    'padding-top': '0',
  }),
  C(''),
  R('.thinking-text', {
    padding: 'var(--line-height)',
    color: 'var(--thinkingText)',
    'font-style': 'italic',
    'white-space': 'pre-wrap',
  }),
  C(''),
  R('.message-timestamp + .thinking-block .thinking-text,\n.message-timestamp + .thinking-block .thinking-collapsed', {
    'padding-top': '0',
  }),
  C(''),
  R('.thinking-collapsed', {
    display: 'none',
    padding: 'var(--line-height)',
    color: 'var(--thinkingText)',
    'font-style': 'italic',
  }),
  C('Tool execution'),
  R('.tool-execution', {
    padding: 'var(--line-height)',
    'border-radius': '4px',
  }),
  C(''),
  R('.tool-execution + .tool-execution', {
    'margin-top': 'var(--line-height)',
  }),
  C(''),
  R('.assistant-text + .tool-execution', {
    'margin-top': 'var(--line-height)',
  }),
  C(''),
  R('.tool-execution.pending', {
    background: 'var(--toolPendingBg)',
  }),
  R('.tool-execution.success', {
    background: 'var(--toolSuccessBg)',
  }),
  R('.tool-execution.error', {
    background: 'var(--toolErrorBg)',
  }),
  C(''),
  R('.tool-header,\n.tool-name', {
    'font-weight': 'bold',
  }),
  C(''),
  R('.tool-path', {
    color: 'var(--accent)',
    'word-break': 'break-all',
  }),
  C(''),
  R('.line-numbers', {
    color: 'var(--warning)',
  }),
  C(''),
  R('.line-count', {
    color: 'var(--dim)',
  }),
  C(''),
  R('.tool-command', {
    'font-weight': 'bold',
    'white-space': 'pre-wrap',
    'word-wrap': 'break-word',
    'overflow-wrap': 'break-word',
    'word-break': 'break-word',
  }),
  C(''),
  R('.tool-output', {
    'margin-top': 'var(--line-height)',
    color: 'var(--toolOutput)',
    'word-wrap': 'break-word',
    'overflow-wrap': 'break-word',
    'word-break': 'break-word',
    'font-family': 'inherit',
    'overflow-x': 'auto',
  }),
  C(''),
  R('.tool-output > div,\n.output-preview,\n.output-full', {
    margin: '0',
    padding: '0',
    'line-height': 'var(--line-height)',
  }),
  C(''),
  R('.tool-output pre', {
    margin: '0',
    padding: '0',
    'font-family': 'inherit',
    color: 'inherit',
    'white-space': 'pre-wrap',
    'word-wrap': 'break-word',
    'overflow-wrap': 'break-word',
  }),
  C(''),
  R('.tool-output code', {
    padding: '0',
    background: 'none',
    color: 'var(--text)',
  }),
  C(''),
  R('.tool-output.expandable', {
    cursor: 'pointer',
  }),
  C(''),
  R('.tool-output.expandable:hover', {
    opacity: '0.9',
  }),
  C(''),
  R('.tool-output.expandable .output-full', {
    display: 'none',
  }),
  C(''),
  R('.tool-output.expandable.expanded .output-preview', {
    display: 'none',
  }),
  C(''),
  R('.tool-output.expandable.expanded .output-full', {
    display: 'block',
  }),
  C(''),
  R('.ansi-line', {
    'white-space': 'pre-wrap',
  }),
  R('.tool-images', {}),
  C(''),
  R('.tool-image', {
    'max-width': '100%',
    'max-height': '500px',
    'border-radius': '4px',
    margin: 'var(--line-height) 0',
  }),
  C(''),
  R('.expand-hint', {
    color: 'var(--toolOutput)',
  }),
  C('Diff'),
  R('.tool-diff', {
    'font-size': '11px',
    'overflow-x': 'auto',
    'white-space': 'pre',
  }),
  C(''),
  R('.diff-added', {
    color: 'var(--toolDiffAdded)',
  }),
  R('.diff-removed', {
    color: 'var(--toolDiffRemoved)',
  }),
  R('.diff-context', {
    color: 'var(--toolDiffContext)',
  }),
  C('Model change'),
  R('.model-change', {
    padding: '0 var(--line-height)',
    color: 'var(--dim)',
    'font-size': '11px',
  }),
  C(''),
  R('.model-name', {
    color: 'var(--borderAccent)',
    'font-weight': 'bold',
  }),
  C('Compaction / Branch Summary - matches customMessage colors from TUI'),
  R('.compaction', {
    background: 'var(--customMessageBg)',
    'border-radius': '4px',
    padding: 'var(--line-height)',
    cursor: 'pointer',
  }),
  C(''),
  R('.compaction-label', {
    color: 'var(--customMessageLabel)',
    'font-weight': 'bold',
  }),
  C(''),
  R('.compaction-collapsed', {
    color: 'var(--customMessageText)',
  }),
  C(''),
  R('.compaction-content', {
    display: 'none',
    color: 'var(--customMessageText)',
    'white-space': 'pre-wrap',
    'margin-top': 'var(--line-height)',
  }),
  C(''),
  R('.compaction.expanded .compaction-collapsed', {
    display: 'none',
  }),
  C(''),
  R('.compaction.expanded .compaction-content', {
    display: 'block',
  }),
  C('System prompt'),
  R('.system-prompt', {
    background: 'var(--customMessageBg)',
    padding: 'var(--line-height)',
    'border-radius': '4px',
    'margin-bottom': 'var(--line-height)',
  }),
  C(''),
  R('.system-prompt.expandable', {
    cursor: 'pointer',
  }),
  C(''),
  R('.system-prompt-header', {
    'font-weight': 'bold',
    color: 'var(--customMessageLabel)',
  }),
  C(''),
  R('.system-prompt-preview', {
    color: 'var(--customMessageText)',
    'white-space': 'pre-wrap',
    'word-wrap': 'break-word',
    'font-size': '11px',
    'margin-top': 'var(--line-height)',
  }),
  C(''),
  R('.system-prompt-expand-hint', {
    color: 'var(--muted)',
    'font-style': 'italic',
    'margin-top': '4px',
  }),
  C(''),
  R('.system-prompt-full', {
    display: 'none',
    color: 'var(--customMessageText)',
    'white-space': 'pre-wrap',
    'word-wrap': 'break-word',
    'font-size': '11px',
    'margin-top': 'var(--line-height)',
  }),
  C(''),
  R('.system-prompt.expanded .system-prompt-preview,\n.system-prompt.expanded .system-prompt-expand-hint', {
    display: 'none',
  }),
  C(''),
  R('.system-prompt.expanded .system-prompt-full', {
    display: 'block',
  }),
  C(''),
  R('.system-prompt.provider-prompt', {
    'border-left': '3px solid var(--warning)',
  }),
  C(''),
  R('.system-prompt-note', {
    'font-size': '10px',
    'font-style': 'italic',
    color: 'var(--muted)',
    'margin-top': '4px',
  }),
  C('Tools list'),
  R('.tools-list', {
    background: 'var(--customMessageBg)',
    padding: 'var(--line-height)',
    'border-radius': '4px',
    'margin-bottom': 'var(--line-height)',
  }),
  C(''),
  R('.tools-header', {
    'font-weight': 'bold',
    color: 'var(--customMessageLabel)',
    'margin-bottom': 'var(--line-height)',
  }),
  C(''),
  R('.tool-item', {
    'font-size': '11px',
  }),
  C(''),
  R('.tool-item-name', {
    'font-weight': 'bold',
    color: 'var(--text)',
  }),
  C(''),
  R('.tool-item-desc', {
    color: 'var(--dim)',
  }),
  C(''),
  R('.tool-params-hint', {
    color: 'var(--muted)',
    'font-style': 'italic',
  }),
  C(''),
  R('.tool-item:has(.tool-params-hint)', {
    cursor: 'pointer',
  }),
  C(''),
  R('.tool-params-hint::after', {
    content: '"[click to show parameters]"',
  }),
  C(''),
  R('.tool-item.params-expanded .tool-params-hint::after', {
    content: '"[hide parameters]"',
  }),
  C(''),
  R('.tool-params-content', {
    display: 'none',
    'margin-top': '4px',
    'margin-left': '12px',
    'padding-left': '8px',
    'border-left': '1px solid var(--dim)',
  }),
  C(''),
  R('.tool-item.params-expanded .tool-params-content', {
    display: 'block',
  }),
  C(''),
  R('.tool-param', {
    'margin-bottom': '4px',
    'font-size': '11px',
  }),
  C(''),
  R('.tool-param-name', {
    'font-weight': 'bold',
    color: 'var(--text)',
  }),
  C(''),
  R('.tool-param-type', {
    color: 'var(--dim)',
    'font-style': 'italic',
  }),
  C(''),
  R('.tool-param-required', {
    color: 'var(--warning, #e8a838)',
    'font-size': '10px',
  }),
  C(''),
  R('.tool-param-optional', {
    color: 'var(--dim)',
    'font-size': '10px',
  }),
  C(''),
  R('.tool-param-desc', {
    color: 'var(--dim)',
    'margin-left': '8px',
  }),
  C('Hook/custom messages'),
  R('.hook-message', {
    background: 'var(--customMessageBg)',
    color: 'var(--customMessageText)',
    padding: 'var(--line-height)',
    'border-radius': '4px',
  }),
  C(''),
  R('.hook-type', {
    color: 'var(--customMessageLabel)',
    'font-weight': 'bold',
  }),
  C('Branch summary'),
  R('.branch-summary', {
    background: 'var(--customMessageBg)',
    padding: 'var(--line-height)',
    'border-radius': '4px',
  }),
  C(''),
  R('.branch-summary-header', {
    'font-weight': 'bold',
    color: 'var(--borderAccent)',
  }),
  C('Error'),
  R('.error-text', {
    color: 'var(--error)',
    padding: '0 var(--line-height)',
  }),
  R('.tool-error', {
    color: 'var(--error)',
  }),
  C('Images'),
  R('.message-images', {
    'margin-bottom': '12px',
  }),
  C(''),
  R('.message-image', {
    'max-width': '100%',
    'max-height': '400px',
    'border-radius': '4px',
    margin: 'var(--line-height) 0',
  }),
  C('Markdown content'),
  R('.markdown-content h1,\n.markdown-content h2,\n.markdown-content h3,\n.markdown-content h4,\n.markdown-content h5,\n.markdown-content h6', {
    color: 'var(--mdHeading)',
    margin: 'var(--line-height) 0 0 0',
    'font-weight': 'bold',
  }),
  R('.markdown-content h1', {
    'font-size': '1em',
  }),
  R('.markdown-content h2', {
    'font-size': '1em',
  }),
  R('.markdown-content h3', {
    'font-size': '1em',
  }),
  R('.markdown-content h4', {
    'font-size': '1em',
  }),
  R('.markdown-content h5', {
    'font-size': '1em',
  }),
  R('.markdown-content h6', {
    'font-size': '1em',
  }),
  R('.markdown-content p', {
    margin: '0',
  }),
  R('.markdown-content p + p', {
    'margin-top': 'var(--line-height)',
  }),
  C(''),
  R('.markdown-content a', {
    color: 'var(--mdLink)',
    'text-decoration': 'underline',
  }),
  C(''),
  R('.markdown-content code', {
    background: 'rgba(128, 128, 128, 0.2)',
    color: 'var(--mdCode)',
    padding: '0 4px',
    'border-radius': '3px',
    'font-family': 'inherit',
  }),
  C(''),
  R('.markdown-content pre', {
    background: 'transparent',
    margin: 'var(--line-height) 0',
    'overflow-x': 'auto',
  }),
  C(''),
  R('.markdown-content pre code', {
    display: 'block',
    background: 'none',
    color: 'var(--text)',
  }),
  C(''),
  R('.markdown-content blockquote', {
    'border-left': '3px solid var(--mdQuoteBorder)',
    'padding-left': 'var(--line-height)',
    margin: 'var(--line-height) 0',
    color: 'var(--mdQuote)',
    'font-style': 'italic',
  }),
  C(''),
  R('.markdown-content ul,\n.markdown-content ol', {
    margin: 'var(--line-height) 0',
    'padding-left': 'calc(var(--line-height) * 2)',
  }),
  C(''),
  R('.markdown-content li', {
    margin: '0',
  }),
  R('.markdown-content li::marker', {
    color: 'var(--mdListBullet)',
  }),
  C(''),
  R('.markdown-content hr', {
    border: 'none',
    'border-top': '1px solid var(--mdHr)',
    margin: 'var(--line-height) 0',
  }),
  C(''),
  R('.markdown-content table', {
    'border-collapse': 'collapse',
    margin: '0.5em 0',
    width: '100%',
  }),
  C(''),
  R('.markdown-content th,\n.markdown-content td', {
    border: '1px solid var(--mdCodeBlockBorder)',
    padding: '6px 10px',
    'text-align': 'left',
  }),
  C(''),
  R('.markdown-content th', {
    background: 'rgba(128, 128, 128, 0.1)',
    'font-weight': 'bold',
  }),
  C(''),
  R('.markdown-content img', {
    'max-width': '100%',
    'border-radius': '4px',
  }),
  C('Syntax highlighting'),
  R('.hljs', {
    background: 'transparent',
    color: 'var(--text)',
  }),
  C(''),
  R('.hljs-comment,\n.hljs-quote', {
    color: 'var(--syntaxComment)',
  }),
  C(''),
  R('.hljs-keyword,\n.hljs-selector-tag', {
    color: 'var(--syntaxKeyword)',
  }),
  C(''),
  R('.hljs-number,\n.hljs-literal', {
    color: 'var(--syntaxNumber)',
  }),
  C(''),
  R('.hljs-string,\n.hljs-doctag', {
    color: 'var(--syntaxString)',
  }),
  C('Function names: hljs v11 uses .hljs-title.function_ compound class'),
  R('.hljs-function,\n.hljs-title,\n.hljs-title.function_,\n.hljs-section,\n.hljs-name', {
    color: 'var(--syntaxFunction)',
  }),
  C('Types: hljs v11 uses .hljs-title.class_ for class names'),
  R('.hljs-type,\n.hljs-class,\n.hljs-title.class_,\n.hljs-built_in', {
    color: 'var(--syntaxType)',
  }),
  R('.hljs-attr,\n.hljs-variable,\n.hljs-variable.language_,\n.hljs-params,\n.hljs-property', {
    color: 'var(--syntaxVariable)',
  }),
  R('.hljs-meta,\n.hljs-meta .hljs-keyword,\n.hljs-meta .hljs-string', {
    color: 'var(--syntaxKeyword)',
  }),
  R('.hljs-operator', {
    color: 'var(--syntaxOperator)',
  }),
  R('.hljs-punctuation', {
    color: 'var(--syntaxPunctuation)',
  }),
  R('.hljs-subst', {
    color: 'var(--text)',
  }),
  C('Footer'),
  R('.footer', {
    'margin-top': '48px',
    padding: '20px',
    'text-align': 'center',
    color: 'var(--dim)',
    'font-size': '10px',
  }),
  C('Mobile'),
  R('#hamburger', {
    display: 'none',
    position: 'fixed',
    top: '10px',
    left: '10px',
    'z-index': '100',
    padding: '3px 8px',
    'font-size': '12px',
    'font-family': 'inherit',
    background: 'transparent',
    color: 'var(--muted)',
    border: '1px solid var(--dim)',
    'border-radius': '3px',
    cursor: 'pointer',
  }),
  C(''),
  R('#hamburger:hover', {
    color: 'var(--text)',
    'border-color': 'var(--text)',
  }),
  C(''),
  R('#sidebar-overlay', {
    display: 'none',
    position: 'fixed',
    top: '0',
    left: '0',
    right: '0',
    bottom: '0',
    background: 'rgba(0, 0, 0, 0.5)',
    'z-index': '98',
  }),
  A('@media (max-width: 900px)', [
    R('#sidebar', {
      position: 'fixed',
      left: '-400px',
      width: '400px',
      top: '0',
      bottom: '0',
      height: '100vh',
      'z-index': '99',
      transition: 'left 0.3s',
    }),
    R('#sidebar.open', {
      left: '0',
    }),
    R('#sidebar-overlay.open', {
      display: 'block',
    }),
    R('#hamburger', {
      display: 'block',
    }),
    R('.sidebar-close', {
      display: 'block',
    }),
    R('#content', {
      padding: 'var(--line-height) 16px',
    }),
    R('#content > *', {
      'max-width': '100%',
    }),
  ]),
  A('@media (max-width: 500px)', [
    R('#sidebar', {
      width: '100vw',
      left: '-100vw',
    }),
  ]),
  A('@media print', [
    R('#sidebar,\n#sidebar-toggle', {
      display: 'none !important',
    }),
    R('body', {
      background: 'white',
      color: 'black',
    }),
    R('#content', {
      'max-width': 'none',
    }),
  ]),
];

const render = (nodes, depth = 0) => {
  const indent = '  '.repeat(depth);
  return nodes.map((node) => {
    if (node.type === 'comment') {
      return `${indent}/*${node.text ? ` ${node.text} ` : ''}*/`;
    }

    if (node.type === 'at') {
      return `${indent}${node.header} {\n${render(node.children, depth + 1)}\n${indent}}`;
    }

    const entries = Object.entries(node.declarations);
    if (entries.length === 0) {
      return `${indent}${node.selector} {\n${indent}}`;
    }

    const declarations = entries
      .map(([property, value]) => `${'  '.repeat(depth + 1)}${property}: ${value};`)
      .join('\n');

    return `${indent}${node.selector} {\n${declarations}\n${indent}}`;
  }).join('\n\n');
};

const outputPath = process.argv[2];
if (!outputPath) {
  console.error('Usage: node template.js <output-file>');
  process.exit(1);
}

fs.writeFileSync(outputPath, `${render(stylesheet)}\n`, 'utf8');
