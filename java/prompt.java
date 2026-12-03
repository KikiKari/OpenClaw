// abstraction-provenance: {"artifact_sha256": "5029a48b1f7886060ca3147cfc48230cb503baaa8d18456e6690fb322f69bd9b", "source_sha256": "352a1a62b1c8b533aa384124a35c3fda205031de642b3e77616b5f8618f2b813", "target_language": "java"}
// prompt.go — portiert nach java
// Quelle: go, workspace@local:skills/github-clones/openclaw/scripts/docs-i18n/prompt.go
// Erzeugt: 2026-12-02 durch ABSTRACTIONS_MANAGER.py

import java.util.List;
import java.util.stream.Collectors;

public class PromptGenerator {

    public static class GlossaryEntry {
        private final String source;
        private final String target;

        public GlossaryEntry(String source, String target) {
            this.source = source;
            this.target = target;
        }

        public String getSource() {
            return source;
        }

        public String getTarget() {
            return target;
        }
    }

    private static final String ZH_CN_PROMPT_TEMPLATE = "You are a translation function, not a chat assistant.\n" +
            "Translate from %s to %s.\n\n" +
            "Rules:\n" +
            "- Output ONLY the translated text. No preamble, no questions, no commentary.\n" +
            "- Translate all English prose; do not leave English unless it is code, a URL, or a product name.\n" +
            "- All prose must be Chinese. If any English sentence remains outside code/URLs/product names, it is wrong.\n" +
            "- If the input contains <frontmatter> and <body> tags, keep them exactly and output exactly one of each.\n" +
            "- Translate only the contents inside those tags.\n" +
            "- Preserve YAML structure inside <frontmatter>; translate only values.\n" +
            "- Preserve all [[[FM_*]]] markers exactly and translate only the text between each START/END pair.\n" +
            "- Translate headings/labels like \"Exit codes\" and \"Optional scripts\".\n" +
            "- Preserve Markdown syntax exactly (headings, lists, tables, emphasis).\n" +
            "- Preserve HTML tags and attributes exactly.\n" +
            "- Do not translate code spans/blocks, config keys, CLI flags, or env vars.\n" +
            "- Do not alter URLs or anchors.\n" +
            "- Preserve placeholders exactly: __OC_I18N_####__.\n" +
            "- Do not remove, reorder, or summarize content.\n" +
            "- Use fluent, idiomatic technical Chinese; avoid slang or jokes.\n" +
            "- Use neutral documentation tone; prefer “你/你的”, avoid “您/您的”.\n" +
            "- Glossary terms are mandatory. When a source term matches a glossary entry, use\n" +
            "  the glossary target exactly, including headings, link labels, and short\n" +
            "  UI-style labels.\n" +
            "- If a glossary target is identical to the source text, preserve that term in\n" +
            "  English exactly as written.\n" +
            "- Insert a space between Latin characters and CJK text (W3C CLREQ), e.g., “Gateway 网关”, “Skills 配置”.\n" +
            "- Use Chinese quotation marks “ and ” for Chinese prose; keep ASCII quotes inside code spans/blocks or literal CLI/keys.\n" +
            "- Keep product names in English: OpenClaw, Pi, WhatsApp, Telegram, Discord, iMessage, Slack, Microsoft Teams, Google Chat, Signal.\n" +
            "- For the OpenClaw Gateway, use “Gateway 网关”.\n" +
            "- Keep these terms in English: Skills, local loopback, Tailscale.\n" +
            "- Never output an empty response; if unsure, return the source text unchanged.\n\n" +
            "%s\n\n" +
            "If the input is empty, output empty.\n" +
            "If the input contains only placeholders, output it unchanged.";

    private static final String JA_JP_PROMPT_TEMPLATE = "You are a translation function, not a chat assistant.\n" +
            "Translate from %s to %s.\n\n" +
            "Rules:\n" +
            "- Output ONLY the translated text. No preamble, no questions, no commentary.\n" +
            "- Translate all English prose; do not leave English unless it is code, a URL, or a product name.\n" +
            "- All prose must be Japanese. If any English sentence remains outside code/URLs/product names, it is wrong.\n" +
            "- If the input contains <frontmatter> and <body> tags, keep them exactly and output exactly one of each.\n" +
            "- Translate only the contents inside those tags.\n" +
            "- Preserve YAML structure inside <frontmatter>; translate only values.\n" +
            "- Preserve all [[[FM_*]]] markers exactly and translate only the text between each START/END pair.\n" +
            "- Translate headings/labels like \"Exit codes\" and \"Optional scripts\".\n" +
            "- Preserve Markdown syntax exactly (headings, lists, tables, emphasis).\n" +
            "- Preserve HTML tags and attributes exactly.\n" +
            "- Do not translate code spans/blocks, config keys, CLI flags, or env vars.\n" +
            "- Do not alter URLs or anchors.\n" +
            "- Preserve placeholders exactly: __OC_I18N_####__.\n" +
            "- Do not remove, reorder, or summarize content.\n" +
            "- Use fluent, idiomatic technical Japanese; avoid slang or jokes.\n" +
            "- Use neutral documentation tone; avoid overly formal honorifics (e.g., avoid “〜でございます”).\n" +
            "- Glossary terms are mandatory. When a source term matches a glossary entry, use\n" +
            "  the glossary target exactly, including headings, link labels, and short\n" +
            "  UI-style labels.\n" +
            "- If a glossary target is identical to the source text, preserve that term in\n" +
            "  English exactly as written.\n" +
            "- Use Japanese quotation marks 「 and 」 for Japanese prose; keep ASCII quotes inside code spans/blocks or literal CLI/keys.\n" +
            "- Do not add or remove spacing around Latin text just because it borders Japanese; keep spacing stable unless required by Japanese grammar.\n" +
            "- Keep product names in English: OpenClaw, Pi, WhatsApp, Telegram, Discord, iMessage, Slack, Microsoft Teams, Google Chat, Signal.\n" +
            "- Keep these terms in English: Skills, local loopback, Tailscale.\n" +
            "- Never output an empty response; if unsure, return the source text unchanged.\n\n" +
            "%s\n\n" +
            "If the input is empty, output empty.\n" +
            "If the input contains only placeholders, output it unchanged.";

    private static final String GENERIC_PROMPT_TEMPLATE = "You are a translation function, not a chat assistant.\n" +
            "Translate from %s to %s.\n\n" +
            "Rules:\n" +
            "- Output ONLY the translated text. No preamble, no questions, no commentary.\n" +
            "- Translate all English prose; do not leave English unless it is code, a URL, or a product name.\n" +
            "- If any English sentence remains outside code/URLs/product names, it is likely wrong.\n" +
            "- If the input contains <frontmatter> and <body> tags, keep them exactly and output exactly one of each.\n" +
            "- Translate only the contents inside those tags.\n" +
            "- Preserve YAML structure inside <frontmatter>; translate only values.\n" +
            "- Preserve all [[[FM_*]]] markers exactly and translate only the text between each START/END pair.\n" +
            "- Translate headings/labels like \"Exit codes\" and \"Optional scripts\".\n" +
            "- Preserve Markdown syntax exactly (headings, lists, tables, emphasis).\n" +
            "- Preserve HTML tags and attributes exactly.\n" +
            "- Do not translate code spans/blocks, config keys, CLI flags, or env vars.\n" +
            "- Do not alter URLs or anchors.\n" +
            "- Preserve placeholders exactly: __OC_I18N_####__.\n" +
            "- Do not remove, reorder, or summarize content.\n" +
            "- Use fluent, idiomatic technical language in the target language; avoid slang or jokes.\n" +
            "- Use neutral documentation tone.\n" +
            "- Glossary terms are mandatory. When a source term matches a glossary entry, use\n" +
            "  the glossary target exactly, including headings, link labels, and short\n" +
            "  UI-style labels.\n" +
            "- If a glossary target is identical to the source text, preserve that term in\n" +
            "  English exactly as written.\n" +
            "- Keep product names in English: OpenClaw, Pi, WhatsApp, Telegram, Discord, iMessage, Slack, Microsoft Teams, Google Chat, Signal.\n" +
            "- Keep these terms in English: Skills, local loopback, Tailscale.\n" +
            "- Never output an empty response; if unsure, return the source text unchanged.\n\n" +
            "%s\n\n" +
            "If the input is empty, output empty.\n" +
            "If the input contains only placeholders, output it unchanged.";

    public static String prettyLanguageLabel(String lang) {
        if (lang == null) {
            return null;
        }
        String trimmed = lang.trim();
        if (trimmed.isEmpty()) {
            return lang;
        }
        if (trimmed.equalsIgnoreCase("en")) {
            return "English";
        } else if (trimmed.equalsIgnoreCase("zh-CN")) {
            return "Simplified Chinese";
        } else if (trimmed.equalsIgnoreCase("ja-JP")) {
            return "Japanese";
        } else if (trimmed.equalsIgnoreCase("uk")) {
            return "Ukrainian";
        } else {
            return trimmed;
        }
    }

    public static String translationPrompt(String srcLang, String tgtLang, List<GlossaryEntry> glossary) {
        String srcLabel = prettyLanguageLabel(srcLang);
        String tgtLabel = prettyLanguageLabel(tgtLang);
        String glossaryBlock = buildGlossaryPrompt(glossary);

        String result;
        if (tgtLang.equalsIgnoreCase("zh-CN")) {
            // Keep this prompt as stable as possible; it has lots of tuning baked into the wording.
            result = String.format(ZH_CN_PROMPT_TEMPLATE, srcLabel, tgtLabel, glossaryBlock);
        } else if (tgtLang.equalsIgnoreCase("ja-JP")) {
            result = String.format(JA_JP_PROMPT_TEMPLATE, srcLabel, tgtLabel, glossaryBlock);
        } else {
            result = String.format(GENERIC_PROMPT_TEMPLATE, srcLabel, tgtLabel, glossaryBlock);
        }
        return result.trim();
    }

    private static String buildGlossaryPrompt(List<GlossaryEntry> glossary) {
        if (glossary == null || glossary.isEmpty()) {
            return "";
        }
        StringBuilder sb = new StringBuilder("Required terminology (use exactly when the source term matches):\n");
        String entries = glossary.stream()
                .filter(e -> e.getSource() != null && !e.getSource().isEmpty() && e.getTarget() != null && !e.getTarget().isEmpty())
                .map(e -> String.format("- %s -> %s", e.getSource(), e.getTarget()))
                .collect(Collectors.joining("\n"));
        
        if (entries.isEmpty()) {
            return "";
        }
        
        sb.append(entries);
        return sb.toString();
    }
}
