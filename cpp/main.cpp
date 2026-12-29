// abstraction-provenance: {"artifact_sha256": "cab16a8ed130d2cc40f44caafe1ffbf0363142d30afc4178f2d3f391fa0fbb06", "source_sha256": "7a971e31f7d1de2ef65d8eaab897ef15c7f7705cfcd6885f64ed8617f059c990", "target_language": "cpp"}
// main.go — portiert nach cpp
// Quelle: go, Manager: main.go
// Erzeugt: 2026-12-29 durch ABSTRACTIONS_MANAGER.py

#include <atomic>
#include <chrono>
#include <condition_variable>
#include <ctime>
#include <filesystem>
#include <fstream>
#include <functional>
#include <iomanip>
#include <iostream>
#include <memory>
#include <mutex>
#include <optional>
#include <queue>
#include <sstream>
#include <stdexcept>
#include <string>
#include <thread>
#include <tuple>
#include <utility>
#include <vector>

struct GlossaryEntry {};

class TranslationMemory {
public:
    void Save();
};

class docsTranslator {
public:
    virtual ~docsTranslator() = default;
    virtual void Close() = 0;
};

using docsTranslatorFactory =
    std::function<std::unique_ptr<docsTranslator>(
        const std::string& srcLang,
        const std::string& tgtLang,
        const std::vector<GlossaryEntry>& glossary,
        const std::string& thinking)>;

std::vector<GlossaryEntry> LoadGlossary(const std::filesystem::path& path);
std::unique_ptr<TranslationMemory> LoadTranslationMemory(const std::filesystem::path& path);
std::vector<std::string> orderFiles(const std::filesystem::path& docsRoot,
                                    const std::vector<std::string>& files);
std::pair<std::filesystem::path, std::string> resolveDocsPath(
    const std::filesystem::path& docsRoot, const std::string& file);
std::string hashBytes(const std::string& bytes);
bool shouldSkipDoc(const std::filesystem::path& outputPath,
                   const std::string& sourceHash);
std::tuple<bool, std::string> processFileDoc(
    const class Context& ctx, docsTranslator& translator,
    const std::filesystem::path& docsRoot, const std::string& file,
    const std::string& srcLang, const std::string& tgtLang, bool overwrite);
std::tuple<bool, std::string> processFile(
    const class Context& ctx, docsTranslator& translator,
    TranslationMemory& tm, const std::filesystem::path& docsRoot,
    const std::string& file, const std::string& srcLang,
    const std::string& tgtLang);
void postprocessLocalizedDocs(const std::filesystem::path& docsRoot,
                              const std::string& tgtLang,
                              const std::vector<std::string>& localizedFiles);
std::unique_ptr<docsTranslator> NewPiTranslator(
    const std::string& srcLang, const std::string& tgtLang,
    const std::vector<GlossaryEntry>& glossary, const std::string& thinking);

class Context {
public:
    Context() : cancelled_(std::make_shared<std::atomic<bool>>(false)) {}

    bool IsCancelled() const {
        if (cancelled_->load()) {
            return true;
        }
        return parent_ && parent_->IsCancelled();
    }

    Context WithCancel() const {
        Context child;
        child.parent_ = std::make_shared<Context>(*this);
        return child;
    }

    void Cancel() const {
        cancelled_->store(true);
    }

private:
    std::shared_ptr<std::atomic<bool>> cancelled_;
    std::shared_ptr<Context> parent_;
};

struct runConfig {
    std::string targetLang = "zh-CN";
    std::string sourceLang = "en";
    std::string docsRoot = "docs";
    std::string tmPath;
    std::string mode = "segment";
    std::string thinking = "high";
    bool overwrite = false;
    int maxFiles = 0;
    int parallel = 1;
};

namespace {

std::mutex logMutex;

std::string timestamp() {
    const auto now = std::chrono::system_clock::now();
    const auto time = std::chrono::system_clock::to_time_t(now);
    std::tm tm{};
#ifdef _WIN32
    localtime_s(&tm, &time);
#else
    localtime_r(&time, &tm);
#endif
    std::ostringstream out;
    out << std::put_time(&tm, "%Y/%m/%d %H:%M:%S");
    return out.str();
}

void logf(const std::string& message) {
    std::lock_guard<std::mutex> lock(logMutex);
    std::cerr << timestamp() << " " << message << '\n';
}

std::string formatDuration(std::chrono::steady_clock::duration duration) {
    auto milliseconds =
        std::chrono::duration_cast<std::chrono::milliseconds>(duration).count();
    auto nanoseconds =
        std::chrono::duration_cast<std::chrono::nanoseconds>(duration).count();
    if (nanoseconds >= 0 && nanoseconds % 1000000 >= 500000) {
        ++milliseconds;
    } else if (nanoseconds < 0 && (-nanoseconds) % 1000000 >= 500000) {
        --milliseconds;
    }

    const bool negative = milliseconds < 0;
    const auto absolute = negative ? -milliseconds : milliseconds;
    std::ostringstream out;
    if (negative) {
        out << '-';
    }
    out << absolute / 1000 << '.'
        << std::setw(3) << std::setfill('0') << absolute % 1000 << 's';
    return out.str();
}

std::string exceptionMessage(const std::exception_ptr& error) {
    if (!error) {
        return {};
    }
    try {
        std::rethrow_exception(error);
    } catch (const std::exception& e) {
        return e.what();
    } catch (...) {
        return "unknown error";
    }
}

void fatal(const std::string& message) {
    logf(message);
    std::exit(1);
}

std::string resolveRelPath(const std::filesystem::path& docsRoot,
                           const std::string& file) {
    try {
        return resolveDocsPath(docsRoot, file).second;
    } catch (...) {
        return file;
    }
}

struct DocRunResult {
    int processed = 0;
    int skipped = 0;
    std::vector<std::string> outputs;
    std::exception_ptr error;
};

struct SegmentRunResult {
    int processed = 0;
    std::vector<std::string> outputs;
    std::exception_ptr error;
};

DocRunResult runDocSequential(const Context& ctx,
                              const std::vector<std::string>& ordered,
                              docsTranslator& translator,
                              const std::filesystem::path& docsRoot,
                              const std::string& srcLang,
                              const std::string& tgtLang,
                              bool overwrite) {
    DocRunResult result;
    for (std::size_t index = 0; index < ordered.size(); ++index) {
        const auto& file = ordered[index];
        const auto relPath = resolveRelPath(docsRoot, file);
        std::ostringstream startMessage;
        startMessage << "docs-i18n: [" << index + 1 << "/" << ordered.size()
                     << "] start " << relPath;
        logf(startMessage.str());

        const auto start = std::chrono::steady_clock::now();
        try {
            auto [skip, outputPath] =
                processFileDoc(ctx, translator, docsRoot, file, srcLang,
                               tgtLang, overwrite);
            const auto elapsed = formatDuration(std::chrono::steady_clock::now() - start);
            std::ostringstream message;
            message << "docs-i18n: [" << index + 1 << "/" << ordered.size()
                    << "] ";
            if (skip) {
                ++result.skipped;
                message << "skipped " << relPath << " (" << elapsed << ")";
            } else {
                ++result.processed;
                result.outputs.push_back(outputPath);
                message << "done " << relPath << " (" << elapsed << ")";
            }
            logf(message.str());
        } catch (...) {
            result.error = std::current_exception();
            return result;
        }
    }
    return result;
}

struct docJob {
    int index;
    std::string path;
    std::string rel;
};

struct docResult {
    int index = 0;
    std::string rel;
    std::string output;
    std::chrono::steady_clock::duration duration{};
    bool skipped = false;
    std::exception_ptr error;
};

DocRunResult runDocParallel(const Context& parentCtx,
                            const std::vector<std::string>& ordered,
                            const std::filesystem::path& docsRoot,
                            const std::string& srcLang,
                            const std::string& tgtLang,
                            bool overwrite,
                            int parallel,
                            const std::vector<GlossaryEntry>& glossary,
                            const std::string& thinking,
                            const docsTranslatorFactory& newTranslator) {
    DocRunResult result;
    const Context ctx = parentCtx.WithCancel();

    std::queue<docJob> jobs;
    for (std::size_t i = 0; i < ordered.size(); ++i) {
        jobs.push({static_cast<int>(i + 1), ordered[i],
                   resolveRelPath(docsRoot, ordered[i])});
    }

    std::mutex queueMutex;
    std::mutex resultMutex;
    std::condition_variable queueReady;
    bool done = false;
    std::vector<docResult> results;
    std::vector<std::thread> workers;

    for (int worker = 1; worker <= parallel; ++worker) {
        workers.emplace_back([&, worker]() {
            std::unique_ptr<docsTranslator> translator;
            try {
                translator = newTranslator(srcLang, tgtLang, glossary, thinking);
                if (!translator) {
                    throw std::runtime_error("translator creation returned null");
                }
            } catch (...) {
                std::lock_guard<std::mutex> lock(resultMutex);
                results.push_back(docResult{0, {}, {}, {}, false,
                                            std::current_exception()});
                ctx.Cancel();
                return;
            }

            try {
                for (;;) {
                    docJob job;
                    {
                        std::unique_lock<std::mutex> lock(queueMutex);
                        queueReady.wait(lock, [&]() {
                            return done || ctx.IsCancelled() || !jobs.empty();
                        });
                        if (ctx.IsCancelled() || (done && jobs.empty())) {
                            break;
                        }
                        if (jobs.empty()) {
                            continue;
                        }
                        job = std::move(jobs.front());
                        jobs.pop();
                    }

                    std::ostringstream startMessage;
                    startMessage << "docs-i18n: [w" << worker << " "
                                 << job.index << "/" << ordered.size()
                                 << "] start " << job.rel;
                    logf(startMessage.str());

                    const auto start = std::chrono::steady_clock::now();
                    docResult item;
                    item.index = job.index;
                    item.rel = job.rel;
                    try {
                        auto [skip, outputPath] =
                            processFileDoc(ctx, *translator, docsRoot, job.path,
                                           srcLang, tgtLang, overwrite);
                        item.skipped = skip;
                        item.output = std::move(outputPath);
                    } catch (...) {
                        item.error = std::current_exception();
                    }
                    item.duration = std::chrono::steady_clock::now() - start;

                    {
                        std::lock_guard<std::mutex> lock(resultMutex);
                        results.push_back(item);
                    }
                    if (item.error) {
                        ctx.Cancel();
                        queueReady.notify_all();
                        break;
                    }
                }
            } catch (...) {
                std::lock_guard<std::mutex> lock(resultMutex);
                results.push_back(docResult{0, {}, {}, {}, false,
                                            std::current_exception()});
                ctx.Cancel();
                queueReady.notify_all();
            }

            try {
                translator->Close();
            } catch (...) {
                std::lock_guard<std::mutex> lock(resultMutex);
                results.push_back(docResult{0, {}, {}, {}, false,
                                            std::current_exception()});
                ctx.Cancel();
            }
        });
    }

    {
        std::lock_guard<std::mutex> lock(queueMutex);
        done = true;
    }
    queueReady.notify_all();

    for (auto& worker : workers) {
        worker.join();
    }

    std::exception_ptr firstError;
    for (const auto& item : results) {
        if (item.error && !firstError) {
            firstError = item.error;
        }
        if (item.index == 0) {
            continue;
        }

        const auto elapsed = formatDuration(item.duration);
        std::ostringstream message;
        message << "docs-i18n: [w* " << item.index << "/" << ordered.size()
                << "] ";
        if (item.skipped) {
            ++result.skipped;
            message << "skipped " << item.rel << " (" << elapsed << ")";
        } else if (!item.error) {
            ++result.processed;
            result.outputs.push_back(item.output);
            message << "done " << item.rel << " (" << elapsed << ")";
        } else {
            continue;
        }
        logf(message.str());
    }

    result.error = firstError;
    return result;
}

SegmentRunResult runSegmentSequential(
    const Context& ctx, const std::vector<std::string>& ordered,
    docsTranslator& translator, TranslationMemory& tm,
    const std::filesystem::path& docsRoot, const std::string& srcLang,
    const std::string& tgtLang) {
    SegmentRunResult result;
    for (std::size_t index = 0; index < ordered.size(); ++index) {
        const auto& file = ordered[index];
        const auto relPath = resolveRelPath(docsRoot, file);
        std::ostringstream startMessage;
        startMessage << "docs-i18n: [" << index + 1 << "/" << ordered.size()
                     << "] start " << relPath;
        logf(startMessage.str());

        const auto start = std::chrono::steady_clock::now();
        try {
            auto [ignored, outputPath] =
                processFile(ctx, translator, tm, docsRoot, file, srcLang, tgtLang);
            (void)ignored;
            ++result.processed;
            result.outputs.push_back(outputPath);

            std::ostringstream message;
            message << "docs-i18n: [" << index + 1 << "/" << ordered.size()
                    << "] done " << relPath << " ("
                    << formatDuration(std::chrono::steady_clock::now() - start)
                    << ")";
            logf(message.str());
        } catch (...) {
            result.error = std::current_exception();
            return result;
        }
    }
    return result;
}

std::vector<std::string> filterDocQueue(
    const std::filesystem::path& docsRoot, const std::string& targetLang,
    const std::vector<std::string>& ordered, int& skipped) {
    std::vector<std::string> pending;
    pending.reserve(ordered.size());
    skipped = 0;

    for (const auto& file : ordered) {
        const auto [absPath, relPath] = resolveDocsPath(docsRoot, file);
        std::ifstream input(absPath, std::ios::binary);
        if (!input) {
            throw std::runtime_error("failed to read file: " + absPath.string());
        }
        std::ostringstream bytes;
        bytes << input.rdbuf();
        if (input.bad()) {
            throw std::runtime_error("failed to read file: " + absPath.string());
        }

        const auto sourceHash = hashBytes(bytes.str());
        const auto outputPath = docsRoot / targetLang / relPath;
        if (shouldSkipDoc(outputPath, sourceHash)) {
            ++skipped;
        } else {
            pending.push_back(file);
        }
    }
    return pending;
}

std::optional<std::string> runDocsI18N(
    const Context& ctx, runConfig cfg, const std::vector<std::string>& files,
    const docsTranslatorFactory& newTranslator) {
    if (files.empty()) {
        return "no doc files provided";
    }

    try {
        const auto resolvedDocsRoot = std::filesystem::absolute(cfg.docsRoot);

        std::filesystem::path tmPath = cfg.tmPath.empty()
            ? resolvedDocsRoot / ".i18n" / (cfg.targetLang + ".tm.jsonl")
            : std::filesystem::path(cfg.tmPath);

        const auto glossaryPath =
            resolvedDocsRoot / ".i18n" / ("glossary." + cfg.targetLang + ".json");
        auto glossary = LoadGlossary(glossaryPath);
        auto tm = LoadTranslationMemory(tmPath);
        if (!tm) {
            throw std::runtime_error("failed to load translation memory");
        }

        auto ordered = orderFiles(resolvedDocsRoot, files);
        const auto totalFiles = ordered.size();
        int preSkipped = 0;

        if (cfg.mode == "doc" && !cfg.overwrite) {
            ordered = filterDocQueue(resolvedDocsRoot, cfg.targetLang,
                                     ordered, preSkipped);
        }

        if (cfg.maxFiles > 0 &&
            static_cast<std::size_t>(cfg.maxFiles) < ordered.size()) {
            ordered.resize(static_cast<std::size_t>(cfg.maxFiles));
        }

        int parallel = cfg.parallel;
        if (parallel < 1) {
            parallel = 1;
        }

        const auto start = std::chrono::steady_clock::now();
        int processed = 0;
        int skipped = 0;
        std::vector<std::string> localizedFiles;
        std::exception_ptr runError;

        {
            std::ostringstream message;
            message << "docs-i18n: mode=" << cfg.mode
                    << " total=" << totalFiles
                    << " pending=" << ordered.size()
                    << " pre_skipped=" << preSkipped
                    << " overwrite=" << (cfg.overwrite ? "true" : "false")
                    << " thinking=" << cfg.thinking
                    << " parallel=" << parallel;
            logf(message.str());
        }

        if (cfg.mode == "doc") {
            if (parallel > 1) {
                auto result = runDocParallel(
                    ctx, ordered, resolvedDocsRoot, cfg.sourceLang,
                    cfg.targetLang, cfg.overwrite, parallel, glossary,
                    cfg.thinking, newTranslator);
                processed += result.processed;
                skipped += result.skipped;
                localizedFiles.insert(localizedFiles.end(),
                                      result.outputs.begin(), result.outputs.end());
                runError = result.error;
            } else {
                auto translator = newTranslator(
                    cfg.sourceLang, cfg.targetLang, glossary, cfg.thinking);
                if (!translator) {
                    throw std::runtime_error("translator creation returned null");
                }
                try {
                    auto result = runDocSequential(
                        ctx, ordered, *translator, resolvedDocsRoot,
                        cfg.sourceLang, cfg.targetLang, cfg.overwrite);
                    processed += result.processed;
                    skipped += result.skipped;
                    localizedFiles.insert(localizedFiles.end(),
                                          result.outputs.begin(), result.outputs.end());
                    runError = result.error;
                } catch (...) {
                    try {
                        translator->Close();
                    } catch (...) {
                    }
                    throw;
                }
                translator->Close();
            }
        } else if (cfg.mode == "segment") {
            if (parallel > 1) {
                return "parallel processing is only supported in doc mode";
            }
            auto translator = newTranslator(
                cfg.sourceLang, cfg.targetLang, glossary, cfg.thinking);
            if (!translator) {
                throw std::runtime_error("translator creation returned null");
            }
            try {
                auto result = runSegmentSequential(
                    ctx, ordered, *translator, *tm, resolvedDocsRoot,
                    cfg.sourceLang, cfg.targetLang);
                processed += result.processed;
                localizedFiles.insert(localizedFiles.end(),
                                      result.outputs.begin(), result.outputs.end());
                runError = result.error;
            } catch (...) {
                try {
                    translator->Close();
                } catch (...) {
                }
                throw;
            }
            translator->Close();
        } else {
            return "unknown mode: " + cfg.mode;
        }

        try {
            tm->Save();
        } catch (...) {
            if (!runError) {
                runError = std::current_exception();
            }
        }

        try {
            postprocessLocalizedDocs(resolvedDocsRoot, cfg.targetLang,
                                     localizedFiles);
        } catch (...) {
            if (!runError) {
                runError = std::current_exception();
            }
        }

        std::ostringstream completion;
        completion << "docs-i18n: completed processed=" << processed
                   << " skipped=" << skipped
                   << " elapsed="
                   << formatDuration(std::chrono::steady_clock::now() - start);
        logf(completion.str());

        if (runError) {
            return exceptionMessage(runError);
        }
        return std::nullopt;
    } catch (const std::exception& e) {
        return e.what();
    } catch (...) {
        return "unknown error";
    }
}

int parseInteger(const std::string& value, const std::string& name) {
    std::size_t consumed = 0;
    int result;
    try {
        result = std::stoi(value, &consumed);
    } catch (...) {
        throw std::runtime_error("invalid value for -" + name + ": " + value);
    }
    if (consumed != value.size()) {
        throw std::runtime_error("invalid value for -" + name + ": " + value);
    }
    return result;
}

} // namespace

int main(int argc, char* argv[]) {
    runConfig cfg;
    std::vector<std::string> files;
    bool positionalSeen = false;

    try {
        for (int i = 1; i < argc; ++i) {
            std::string arg = argv[i];
            if (positionalSeen || arg.empty() || arg[0] != '-') {
                positionalSeen = true;
                files.push_back(arg);
                continue;
            }

            while (!arg.empty() && arg[0] == '-') {
                arg.erase(arg.begin());
            }
            const auto equal = arg.find('=');
            std::string name = arg.substr(0, equal);
            std::optional<std::string> value;
            if (equal != std::string::npos) {
                value = arg.substr(equal + 1);
            }

            auto getValue = [&]() -> std::string {
                if (value) {
                    return *value;
                }
                if (i + 1 >= argc) {
                    throw std::runtime_error("flag needs an argument: -" + name);
                }
                return argv[++i];
            };

            if (name == "overwrite") {
                if (value) {
                    cfg.overwrite = (*value == "true" || *value == "1");
                } else {
                    cfg.overwrite = true;
                }
            } else if (name == "lang") {
                cfg.targetLang = getValue();
            } else if (name == "src") {
                cfg.sourceLang = getValue();
            } else if (name == "docs") {
                cfg.docsRoot = getValue();
            } else if (name == "tm") {
                cfg.tmPath = getValue();
            } else if (name == "mode") {
                cfg.mode = getValue();
            } else if (name == "thinking") {
                cfg.thinking = getValue();
            } else if (name == "max") {
                cfg.maxFiles = parseInteger(getValue(), name);
            } else if (name == "parallel") {
                cfg.parallel = parseInteger(getValue(), name);
            } else {
                throw std::runtime_error("unknown flag: -" + name);
            }
        }

        if (files.empty()) {
            fatal("no doc files provided");
        }

        Context ctx;
        auto err = runDocsI18N(
            ctx, cfg, files,
            [](const std::string& srcLang, const std::string& tgtLang,
               const std::vector<GlossaryEntry>& glossary,
               const std::string& thinking) {
                return NewPiTranslator(srcLang, tgtLang, glossary, thinking);
            });
        if (err) {
            fatal(*err);
        }
    } catch (const std::exception& e) {
        fatal(e.what());
    }

    return 0;
}
