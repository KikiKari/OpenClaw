#!/usr/bin/env bash
# abstraction-provenance: {"artifact_sha256": "3fe2e390879b77924d22a89e38807871755bf31765dd3b82dc7f4b418d61704c", "source_sha256": "be7071091b8a4e461f665879c436317756f6591f0bcf132f78e03c8b0bb8eb0d", "target_language": "shell"}
# grouped.css — portiert nach shell
# Quelle: css, Manager: grouped.css
# Erzeugt: 2026-12-29 durch ABSTRACTIONS_MANAGER.py

set -euo pipefail

if (($# != 1)); then
  printf 'Usage: %s OUTPUT_FILE\n' "$0" >&2
  exit 2
fi

exec 3> "$1"

emit_comment() {
  printf '/* %s */\n' "$1" >&3
}

begin_block() {
  printf '%s {\n' "$1" >&3
}

end_block() {
  printf '}\n\n' >&3
}

emit_rule() {
  local selector=$1
  shift
  local -a declarations=("$@")
  local i

  if ((${#declarations[@]} % 2 != 0)); then
    printf 'Invalid property/value pairs for selector: %s\n' "$selector" >&2
    return 2
  fi

  begin_block "$selector"
  for ((i = 0; i < ${#declarations[@]}; i += 2)); do
    printf '  %s: %s;\n' "${declarations[i]}" "${declarations[i + 1]}" >&3
  done
  end_block
}

emit_comment '=============================================
   GROUPED CHAT LAYOUT (Slack-style)
   ============================================='

emit_comment 'Chat Group Layout - default (assistant/other on left)'
emit_rule '.chat-group' \
  display flex \
  gap 10px \
  align-items flex-start \
  margin-bottom 14px \
  margin-left 4px \
  margin-right 16px

emit_comment 'User messages on right'
emit_rule '.chat-group.user' \
  flex-direction row-reverse \
  justify-content flex-start

emit_rule '.chat-group-messages' \
  display flex \
  flex-direction column \
  gap 2px \
  flex '1 1 auto' \
  max-width 'min(900px, 68%)' \
  align-items flex-start

emit_comment 'User messages align content right'
emit_rule '.chat-group.user .chat-group-messages' \
  align-items flex-end

emit_rule '.chat-group.user .chat-group-footer' \
  justify-content flex-end

emit_comment 'Footer at bottom of message group (role + time)'
emit_rule '.chat-group-footer' \
  display flex \
  gap 8px \
  align-items baseline \
  margin-top 6px

emit_rule '.chat-sender-name' \
  font-weight 500 \
  font-size 12px \
  color 'var(--muted)'

emit_rule '.chat-group-timestamp' \
  font-size 11px \
  color 'var(--muted)' \
  opacity 0.7

emit_comment '── Group footer action buttons (TTS, delete) ──'
emit_rule '.chat-group-footer button' \
  background none \
  border none \
  cursor pointer \
  padding 4px \
  min-width 24px \
  min-height 24px \
  border-radius 'var(--radius-sm, 4px)' \
  color 'var(--muted)' \
  opacity 0 \
  pointer-events none \
  transition 'opacity 120ms ease-out, color 120ms ease-out, background 120ms ease-out' \
  display inline-flex \
  align-items center \
  justify-content center

emit_rule '.chat-group:hover .chat-group-footer button' \
  opacity 0.6 \
  pointer-events auto

emit_rule '.chat-group-footer button:hover' \
  opacity '1 !important' \
  background 'var(--bg-hover, rgba(255, 255, 255, 0.08))'

emit_rule '.chat-group-footer button svg' \
  width 14px \
  height 14px \
  fill none \
  stroke currentColor \
  stroke-width 2 \
  stroke-linecap round \
  stroke-linejoin round

emit_rule '.chat-tts-btn--active' \
  opacity '1 !important' \
  pointer-events 'auto !important' \
  color 'var(--accent)'

emit_rule '.chat-group-delete:hover' \
  color 'var(--danger) !important'

emit_comment 'Chat divider (e.g., compaction marker)'
emit_rule '.chat-divider' \
  display flex \
  align-items center \
  gap 10px \
  margin '18px 8px' \
  color 'var(--muted)' \
  font-size 11px \
  letter-spacing 0.08em \
  text-transform uppercase \
  user-select none

emit_rule '.chat-divider__line' \
  flex '1 1 0' \
  height 1px \
  background 'var(--border)' \
  opacity 0.9

emit_rule '.chat-divider__label' \
  padding '2px 10px' \
  border '1px solid var(--border)' \
  border-radius 'var(--radius-full)' \
  background 'rgba(255, 255, 255, 0.02)'

emit_comment 'Avatar Styles'
emit_rule '.chat-avatar' \
  width 36px \
  height 36px \
  border-radius 'var(--radius-md)' \
  background 'var(--panel-strong)' \
  display grid \
  place-items center \
  font-weight 600 \
  font-size 13px \
  flex-shrink 0 \
  align-self flex-end \
  margin-bottom 4px \
  border '1px solid var(--border)'

emit_rule '.chat-avatar.user' \
  background 'var(--accent-subtle)' \
  color 'var(--accent)' \
  border-color 'color-mix(in srgb, var(--accent) 20%, transparent)'

emit_rule '.chat-avatar.assistant' \
  background 'var(--secondary)' \
  color 'var(--muted)'

emit_rule '.chat-avatar.other' \
  background 'var(--secondary)' \
  color 'var(--muted)'

emit_rule '.chat-avatar.tool' \
  background 'var(--secondary)' \
  color 'var(--muted)'

emit_comment 'Image avatar support'
emit_rule 'img.chat-avatar' \
  display block \
  object-fit cover \
  object-position center

emit_comment 'Minimal Bubble Design - dynamic width based on content'
emit_rule '.chat-bubble' \
  position relative \
  display block \
  border '1px solid var(--border)' \
  background 'var(--card)' \
  border-radius 'var(--radius-lg)' \
  padding '10px 14px' \
  box-shadow none \
  transition 'background var(--duration-fast) ease-out, border-color var(--duration-fast) ease-out' \
  width auto \
  max-width 100% \
  box-sizing border-box \
  word-wrap break-word

emit_rule '.chat-bubble.has-copy' \
  padding-right 70px

emit_rule '.chat-bubble-actions' \
  position absolute \
  top 6px \
  right 8px \
  display flex \
  gap 4px \
  opacity 0 \
  pointer-events none \
  transition 'opacity 120ms ease-out'

emit_rule '.chat-bubble:hover .chat-bubble-actions' \
  opacity 1 \
  pointer-events auto

begin_block '@media (hover: none)'
emit_rule '.chat-bubble-actions' \
  opacity 1 \
  pointer-events auto
end_block

emit_rule '.chat-copy-btn, .chat-expand-btn' \
  background 'var(--bg)' \
  color 'var(--muted)'

emit_rule '.chat-copy-btn__icon' \
  display inline-flex \
  width 14px \
  height 14px \
  position relative

emit_rule '.chat-copy-btn__icon svg, .chat-expand-btn__icon svg' \
  width 14px \
  height 14px

emit_rule '.chat-copy-btn__icon-copy, .chat-copy-btn__icon-check' \
  position absolute \
  top 0 \
  left 0 \
  transition 'opacity 150ms ease'

emit_rule '.chat-copy-btn__icon-check' \
  opacity 0

emit_rule '.chat-copy-btn[data-copied="1"] .chat-copy-btn__icon-copy' \
  opacity 0

emit_rule '.chat-copy-btn[data-copied="1"] .chat-copy-btn__icon-check' \
  opacity 1

emit_rule '.chat-copy-btn[data-copying="1"]' \
  opacity 0 \
  pointer-events none

emit_rule '.chat-copy-btn[data-error="1"]' \
  border-color 'var(--danger-subtle)' \
  background 'var(--danger-subtle)' \
  color 'var(--danger)'

emit_rule '.chat-copy-btn[data-copied="1"]' \
  border-color 'var(--ok-subtle)' \
  background 'var(--ok-subtle)' \
  color 'var(--ok)'

emit_rule '.chat-copy-btn:focus-visible, .chat-expand-btn:focus-visible' \
  outline '2px solid var(--accent)' \
  outline-offset 2px

emit_rule '.chat-expand-btn__icon' \
  display inline-flex \
  width 14px \
  height 14px

emit_comment 'Light mode: restore borders'
begin_block ':root[data-theme-mode="light"]'
emit_rule '.chat-bubble' \
  border-color 'var(--border)' \
  box-shadow 'inset 0 1px 0 var(--card-highlight)'
end_block

emit_rule '.chat-bubble:hover' \
  background 'var(--bg-hover)'

emit_comment 'User bubbles have different styling'
emit_rule '.chat-group.user .chat-bubble' \
  background 'var(--accent-subtle)' \
  border-color transparent

begin_block ':root[data-theme-mode="light"]'
emit_rule '.chat-group.user .chat-bubble' \
  border-color 'color-mix(in srgb, var(--accent) 20%, transparent)' \
  background 'var(--accent-subtle)'
end_block

emit_rule '.chat-group.user .chat-bubble:hover' \
  background 'color-mix(in srgb, var(--accent) 20%, transparent)'

emit_comment 'Streaming animation'
emit_rule '.chat-bubble.streaming' \
  animation 'pulsing-border 1.5s ease-out infinite'

begin_block '@keyframes pulsing-border'
emit_rule '0%, 100%' \
  border-color 'var(--border)'
emit_rule '50%' \
  border-color 'var(--accent)'
end_block

emit_comment 'Fade-in animation for new messages'
emit_rule '.chat-bubble.fade-in' \
  animation 'fade-in 200ms ease-out'

begin_block '@keyframes fade-in'
emit_rule from \
  opacity 0 \
  transform 'translateY(4px)'
emit_rule to \
  opacity 1 \
  transform 'translateY(0)'
end_block

emit_comment '── Message metadata (tokens, cost, model, context %) ──'
emit_rule '.msg-meta' \
  display inline-flex \
  align-items center \
  gap 8px \
  font-size 11px \
  line-height 1 \
  color 'var(--muted)' \
  margin-top 4px \
  flex-wrap wrap

emit_rule '.msg-meta__tokens, .msg-meta__cache, .msg-meta__cost, .msg-meta__ctx, .msg-meta__model' \
  display inline-flex \
  align-items center \
  gap 2px \
  white-space nowrap

emit_rule '.msg-meta__model' \
  background 'var(--bg-hover, rgba(255, 255, 255, 0.06))' \
  padding '1px 6px' \
  border-radius 'var(--radius-sm, 4px)' \
  font-family 'var(--font-mono, monospace)'

emit_rule '.msg-meta__cost' \
  color 'var(--ok)'

emit_rule '.msg-meta__ctx--warn' \
  color 'var(--warn)'

emit_rule '.msg-meta__ctx--danger' \
  color 'var(--danger)'

emit_comment '── Delete confirmation popover ──'
emit_rule '.chat-delete-wrap' \
  position relative \
  display inline-flex

emit_rule '.chat-delete-confirm' \
  position absolute \
  bottom 'calc(100% + 6px)' \
  background 'var(--card, #1a1a1a)' \
  border '1px solid var(--border, rgba(255, 255, 255, 0.1))' \
  border-radius 'var(--radius-md, 8px)' \
  padding 12px \
  min-width 200px \
  max-width 'calc(100vw - 48px)' \
  box-shadow '0 8px 24px rgba(0, 0, 0, 0.4)' \
  z-index 100 \
  animation 'scale-in 0.15s ease-out'

emit_rule '.chat-delete-confirm--left' \
  right 0

emit_rule '.chat-delete-confirm--right' \
  left 0

emit_rule '.chat-delete-confirm__text' \
  margin '0 0 8px' \
  font-size 13px \
  font-weight 500 \
  color 'var(--fg, #fff)'

emit_rule '.chat-delete-confirm__remember' \
  display flex \
  align-items center \
  gap 6px \
  font-size 11px \
  color 'var(--muted, #888)' \
  margin-bottom 10px \
  cursor pointer \
  user-select none

emit_rule '.chat-delete-confirm__check' \
  width 14px \
  height 14px \
  accent-color 'var(--accent)' \
  cursor pointer

emit_rule '.chat-delete-confirm__actions' \
  display flex \
  gap 6px \
  justify-content flex-end

emit_rule '.chat-delete-confirm__cancel, .chat-delete-confirm__yes' \
  border none \
  border-radius 'var(--radius-sm, 4px)' \
  padding '4px 12px' \
  font-size 12px \
  font-weight 500 \
  cursor pointer \
  transition 'background 120ms ease-out'

emit_rule '.chat-delete-confirm__cancel' \
  background 'var(--bg-hover, rgba(255, 255, 255, 0.08))' \
  color 'var(--muted, #888)'

emit_rule '.chat-delete-confirm__cancel:hover' \
  background 'rgba(255, 255, 255, 0.12)'

emit_rule '.chat-delete-confirm__yes' \
  background 'var(--danger)' \
  color '#fff'

emit_rule '.chat-delete-confirm__yes:hover' \
  background '#dc2626'

begin_block '@media (max-width: 768px)'
emit_rule '.chat-group' \
  margin-left 0 \
  margin-right 0

emit_rule '.chat-group-messages' \
  max-width 82%
end_block

begin_block '@media (max-width: 400px)'
emit_rule '.chat-group-messages' \
  max-width 100%

emit_rule '.chat-avatar, img.chat-avatar' \
  display none
end_block

exec 3>&-
