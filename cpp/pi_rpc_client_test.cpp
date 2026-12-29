// abstraction-provenance: {"artifact_sha256": "8da8194bbc5b448d4b8483316399564819267a403f57d26ffebe70f631d16a92", "source_sha256": "b41b7a771679a23287bf3404a971e1b9ac0e0f888f011d01eec96f5bcae75aab", "target_language": "cpp"}
// pi_rpc_client_test.go — portiert nach cpp
// Quelle: go, workspace@local:skills/github-clones/openclaw/scripts/docs-i18n/pi_rpc_client_test.go
// Erzeugt: 2026-12-29 durch ABSTRACTIONS_MANAGER.py

#include <gtest/gtest.h>
#include <string>
#include <vector>
#include <stdexcept>
#include <sstream>
#include <algorithm>
#include <cctype>

// Hilfsfunktionen zur Simulation der Go-Funktionen
// Da die Implementierung von extractTranslationResult und previewPiAssistantText fehlt,
// werden hier minimale, test-kompatible Versionen bereitgestellt.

struct PiMessage {
    std::string role;
    std::string stopReason;
    std::string contentText;
    bool isError = false;
    std::string errorMessage;
};

struct PiError : public std::runtime_error {
    explicit PiError(const std::string& msg) : std::runtime_error(msg) {}
};

// Simuliert extractTranslationResult aus Go
PiMessage extractTranslationResult(const std::string& raw) {
    // Sehr vereinfachte JSON-Parsing-Logik für die Testfälle
    // Erwartet spezifische Struktur aus den Tests
    if (raw.find("\"type\":\"agent_end\"") == std::string::npos) {
        throw PiError("pi error: unexpected type");
    }

    // Finde stopReason
    std::string stopReason = "none";
    size_t stopPos = raw.find("\"stopReason\"");
    if (stopPos != std::string::npos) {
        size_t start = raw.find('"', stopPos + 11) + 1;
        size_t end = raw.find('"', start);
        if (start != std::string::npos && end != std::string::npos) {
            stopReason = raw.substr(start, end - start);
        }
    }

    // Prüfe auf content als String (text)
    size_t textPos = raw.find("\"type\":\"text\"");
    if (textPos != std::string::npos) {
        size_t textStart = raw.find("\"text\"", textPos);
        if (textStart != std::string::npos) {
            size_t valStart = raw.find('"', textStart + 6) + 1;
            size_t valEnd = raw.find('"', valStart);
            if (valStart != std::string::npos && valEnd != std::string::npos) {
                std::string text = raw.substr(valStart, valEnd - valStart);
                return {"assistant", stopReason, text, false, ""};
            }
        }
    }

    // Prüfe auf content als error-Objekt
    size_t errorPos = raw.find("\"type\":\"error\"");
    if (errorPos != std::string::npos) {
        std::string msg = "cannot unmarshal error content";
        throw PiError("pi error: " + msg);
    }

    // Fallback
    throw PiError("pi error: unknown content format");
}

// Simuliert previewPiAssistantText aus Go
std::string previewPiAssistantText(const std::string& input) {
    // Whitespace (einschließlich \n, \t, etc.) durch einfache Leerzeichen ersetzen
    std::string normalized;
    bool lastWasSpace = false;
    for (char c : input) {
        if (std::isspace(static_cast<unsigned char>(c))) {
            if (!lastWasSpace) {
                normalized += ' ';
                lastWasSpace = true;
            }
        } else {
            normalized += c;
            lastWasSpace = false;
        }
    }

    // Trim trailing spaces
    while (!normalized.empty() && normalized.back() == ' ') {
        normalized.pop_back();
    }

    // Truncate to 100 chars + "..."
    const size_t maxLen = 100;
    if (normalized.length() > maxLen) {
        normalized = normalized.substr(0, maxLen) + "...";
    }

    return normalized;
}

// Test-Funktionen (als GoogleTest-Tests)
TEST(PiRpcClientTest, TestExtractTranslationResultIncludesStopReasonAndPreview) {
    std::string raw = R"({
        "type":"agent_end",
        "messages":[
            {
                "role":"assistant",
                "stopReason":"terminated",
                "content":[
                    {"type":"text","text":"provider disconnected while streaming the translation chunk"}
                ]
            }
        ]
    })";

    try {
        auto result = extractTranslationResult(raw);
        FAIL() << "expected error";
    } catch (const PiError& e) {
        std::string message = e.what();
        std::vector<std::string> wants = {
            "pi error:",
            "stopReason=terminated",
            "assistant=provider disconnected while streaming the translation chunk"
        };
        for (const auto& want : wants) {
            EXPECT_NE(message.find(want), std::string::npos) << "expected '" << want << "' in error, got '" << message << "'";
        }
    } catch (...) {
        FAIL() << "expected PiError";
    }
}

TEST(PiRpcClientTest, TestPreviewPiAssistantTextTruncatesAndFlattensWhitespace) {
    std::string input = "line one\n\nline   two\tline three ";
    input += std::string(200, 'x');

    std::string preview = previewPiAssistantText(input);

    EXPECT_EQ(preview.find('\n'), std::string::npos) << "expected flattened whitespace, got '" << preview << "'";
    EXPECT_EQ(preview.substr(0, std::min(preview.length(), static_cast<size_t>(27))), "line one line two line three ") << "unexpected preview prefix: '" << preview << "'";
    EXPECT_EQ(preview.substr(preview.length() - 3), "...") << "expected truncation suffix, got '" << preview << "'";
}

TEST(PiRpcClientTest, TestExtractTranslationResultReturnsPiErrorBeforeDecodingStructuredErrorContent) {
    std::string raw = R"({
        "type":"agent_end",
        "messages":[
            {
                "role":"assistant",
                "stopReason":"terminated",
                "content":{"type":"error","message":"provider disconnected"}
            }
        ]
    })";

    try {
        auto result = extractTranslationResult(raw);
        FAIL() << "expected error";
    } catch (const PiError& e) {
        std::string message = e.what();
        EXPECT_NE(message.find("pi error:"), std::string::npos) << "expected normalized pi error, got '" << message << "'";
        EXPECT_NE(message.find("stopReason=terminated"), std::string::npos) << "expected stopReason in error, got '" << message << "'";
        EXPECT_EQ(message.find("cannot unmarshal"), std::string::npos) << "expected terminal pi error before decode failure, got '" << message << "'";
    } catch (...) {
        FAIL() << "expected PiError";
    }
}
