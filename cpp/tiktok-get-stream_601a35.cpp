// abstraction-provenance: {"artifact_sha256": "2eb6a12952a7ed0163c34ba4889c565fde24fe0cedf673fa6d06c2101e0b675e", "source_sha256": "601a359ab9844f73b89e1e955e7b86d167e2f656a69150775789ece8be93b965", "target_language": "cpp"}
// tiktok-get-stream.js — portiert nach cpp
// Quelle: javascript, workspace@local:skills/tiktok-live/scripts/tiktok-get-stream.js
// Erzeugt: 2026-12-29 durch ABSTRACTIONS_MANAGER.py

#include <algorithm>
#include <cerrno>
#include <chrono>
#include <cmath>
#include <csignal>
#include <cstdlib>
#include <filesystem>
#include <iostream>
#include <poll.h>
#include <regex>
#include <string>
#include <sys/types.h>
#include <sys/wait.h>
#include <unistd.h>
#include <vector>

namespace {

struct ProcessResult {
    std::string output;
    int status = -1;
    bool timedOut = false;
};

ProcessResult runProcess(const std::vector<std::string>& args, int timeoutSeconds, std::size_t maxOutput) {
    ProcessResult result;
    int pipefd[2];
    if (pipe(pipefd) != 0) {
        return result;
    }

    pid_t pid = fork();
    if (pid < 0) {
        close(pipefd[0]);
        close(pipefd[1]);
        return result;
    }

    if (pid == 0) {
        close(pipefd[0]);
        dup2(pipefd[1], STDOUT_FILENO);
        dup2(pipefd[1], STDERR_FILENO);
        close(pipefd[1]);

        std::vector<char*> argv;
        argv.reserve(args.size() + 1);
        for (const auto& arg : args) {
            argv.push_back(const_cast<char*>(arg.c_str()));
        }
        argv.push_back(nullptr);
        execvp(argv[0], argv.data());
        _exit(127);
    }

    close(pipefd[1]);
    const auto deadline = std::chrono::steady_clock::now() + std::chrono::seconds(timeoutSeconds);
    bool childExited = false;
    bool pipeOpen = true;
    int waitStatus = 0;

    while (pipeOpen || !childExited) {
        if (!childExited && std::chrono::steady_clock::now() >= deadline) {
            result.timedOut = true;
            kill(pid, SIGKILL);
            waitpid(pid, &waitStatus, 0);
            childExited = true;
        }

        pollfd pfd{pipefd[0], POLLIN | POLLHUP, 0};
        int pollResult = poll(&pfd, pipeOpen ? 1 : 0, 100);
        if (pollResult > 0 && (pfd.revents & (POLLIN | POLLHUP))) {
            char buffer[4096];
            ssize_t bytes = read(pipefd[0], buffer, sizeof(buffer));
            if (bytes > 0) {
                if (result.output.size() < maxOutput) {
                    std::size_t remaining = maxOutput - result.output.size();
                    result.output.append(buffer, std::min<std::size_t>(static_cast<std::size_t>(bytes), remaining));
                }
            } else if (bytes == 0) {
                pipeOpen = false;
            }
        } else if (pollResult < 0 && errno != EINTR) {
            pipeOpen = false;
        }

        if (!childExited) {
            pid_t waited = waitpid(pid, &waitStatus, WNOHANG);
            if (waited == pid) {
                childExited = true;
            }
        }
    }

    close(pipefd[0]);
    if (result.timedOut) {
        result.status = 124;
    } else if (WIFEXITED(waitStatus)) {
        result.status = WEXITSTATUS(waitStatus);
    } else if (WIFSIGNALED(waitStatus)) {
        result.status = 128 + WTERMSIG(waitStatus);
    }
    return result;
}

bool checkerReportsLive(const std::string& output) {
    static const std::regex livePattern(R"("isLive"\s*:\s*true)");
    return std::regex_search(output, livePattern);
}

const char* browserScript = R"JS(
const { chromium } = require('playwright');
const fs = require('fs');

const username = process.argv[1];

function timestamp() {
    return new Date().toISOString();
}

(async () => {
    let browser;
    try {
        browser = await chromium.launch({
            headless: true,
            executablePath: fs.existsSync('/snap/bin/chromium') ? '/snap/bin/chromium' : undefined
        });
        const context = await browser.newContext({
            userAgent: 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/120.0.0.0 Safari/537.36'
        });
        const page = await context.newPage();
        const flvUrls = [];

        page.on('request', request => {
            const url = request.url();
            if (url.includes('.flv') || url.includes('pull-flv')) {
                flvUrls.push({
                    url,
                    type: request.resourceType(),
                    timestamp: timestamp()
                });
            }
        });

        await page.goto(`https://www.tiktok.com/@${username}/live`, {
            waitUntil: 'load',
            timeout: 60000
        });

        await page.waitForTimeout(3000);

        const acceptButton = await page.$('button[data-e2e="cookie-banner-accept"]');
        if (acceptButton) {
            await acceptButton.click();
            await page.waitForTimeout(1000);
        }

        await page.waitForTimeout(8000);
        await page.waitForTimeout(10000);

        const video = await page.$('video');
        if (video) {
            await video.evaluate(v => v.play()).catch(() => {});
            await page.waitForTimeout(3000);
        }

        try {
            const advertised = await page.evaluate(expected => {
                const node = document.querySelector('#SIGI_STATE');
                const info = node && JSON.parse(node.textContent)?.LiveRoom?.liveRoomUserInfo;
                if (String(info?.user?.uniqueId || '').toLowerCase() !== expected.toLowerCase() ||
                    Number(info?.liveRoom?.status) !== 2) return [];

                const urls = new Set();
                let visited = 0;
                const domains = [
                    'tiktokcdn.com',
                    'tiktokcdn-eu.com',
                    'tiktokcdn-us.com',
                    'tiktokcdn-in.com',
                    'ttlivecdn.com'
                ];

                function visit(value, depth) {
                    if (depth > 20 || ++visited > 50000 || urls.size >= 100) return;
                    if (typeof value === 'string') {
                        if (value.length < 524288 && /^[{[]/.test(value)) {
                            try {
                                visit(JSON.parse(value), depth + 1);
                            } catch (_) {}
                        }
                        try {
                            const u = new URL(value);
                            const host = u.hostname.toLowerCase();
                            const exp = Number(u.searchParams.get('expire'));
                            if (u.protocol === 'https:' &&
                                !u.username &&
                                !u.password &&
                                domains.some(d => host === d || host.endsWith('.' + d)) &&
                                /\.(flv|m3u8)(?:$|\?)/i.test(u.pathname + u.search) &&
                                (!exp || exp * 1000 > Date.now())) {
                                urls.add(u.href);
                            }
                        } catch (_) {}
                    } else if (value && typeof value === 'object') {
                        for (const item of Object.values(value)) visit(item, depth + 1);
                    }
                }

                visit(info.liveRoom, 0);
                return [...urls];
            }, username);

            for (const url of advertised) {
                flvUrls.push({ url, type: 'metadata', timestamp: timestamp() });
            }
        } catch (_) {
            // Die Netzwerkerfassung bleibt verfügbar, wenn keine Metadaten vorliegen.
        }

        await browser.close();
        browser = null;

        if (flvUrls.length > 0) {
            const uniqueUrls = [...new Map(flvUrls.map(item => [item.url, item])).values()];
            uniqueUrls.sort((a, b) => {
                const getQuality = url => {
                    const suffixRanks = [
                        ['_origin.', 600],
                        ['_uhd_60.', 550],
                        ['_uhd.', 540],
                        ['_hd_60.', 500],
                        ['_hd.', 450],
                        ['_sd.', 350],
                        ['_ld.', 250]
                    ];
                    for (const [suffix, rank] of suffixRanks) {
                        if (url.includes(suffix)) return rank;
                    }
                    const match = url.match(/(\d+)p/);
                    return match ? parseInt(match[1]) : 0;
                };
                return getQuality(b.url) - getQuality(a.url);
            });

            console.log(JSON.stringify({
                username,
                isLive: true,
                streamCount: uniqueUrls.length,
                streams: uniqueUrls,
                vlcCommand: `vlc "${uniqueUrls[0].url}"`,
                timestamp: timestamp()
            }, null, 2));
            process.exit(0);
        } else {
            console.error(JSON.stringify({
                username,
                isLive: false,
                error: 'No stream URLs found - user may not be live',
                timestamp: timestamp()
            }));
            process.exit(1);
        }
    } catch (error) {
        if (browser) {
            try {
                await browser.close();
            } catch (_) {}
        }
        console.error(JSON.stringify({
            error: true,
            message: error.message,
            timestamp: timestamp()
        }));
        process.exit(1);
    }
})().catch(error => {
    console.error(JSON.stringify({
        error: true,
        message: error.message,
        timestamp: timestamp()
    }));
    process.exit(1);
});
)JS";

} // namespace

int main(int argc, char* argv[]) {
    if (argc < 2 || argv[1][0] == '\0') {
        std::cerr << "Usage: node tiktok-get-stream.js <username>\n";
        return 1;
    }

    std::string username = argv[1];
    const auto firstNonAt = username.find_first_not_of('@');
    username = firstNonAt == std::string::npos ? "" : username.substr(firstNonAt);
    if (username.empty()) {
        std::cerr << "Username must not be empty\n";
        return 1;
    }

    const char* limitValue = std::getenv("TIKTOK_MAX_LOAD_PER_CPU");
    if (limitValue) {
        char* end = nullptr;
        errno = 0;
        double limit = std::strtod(limitValue, &end);
        if (end != limitValue && *end == '\0' && errno != ERANGE && std::isfinite(limit) && limit > 0) {
            long cpuCount = sysconf(_SC_NPROCESSORS_ONLN);
            if (cpuCount < 1) cpuCount = 1;
            double loadAverage[3] = {0.0, 0.0, 0.0};
            if (getloadavg(loadAverage, 3) != -1) {
                double normalizedLoad = loadAverage[0] / static_cast<double>(cpuCount);
                if (normalizedLoad > limit) {
                    std::cerr << "NODE_BUSY normalizedLoad=";
                    std::cerr.setf(std::ios::fixed);
                    std::cerr.precision(2);
                    std::cerr << normalizedLoad << " limit=" << limit << '\n';
                    return 75;
                }
            }
        }
    }

    std::filesystem::path executablePath;
    try {
        executablePath = std::filesystem::absolute(argv[0]);
    } catch (...) {
        executablePath = argv[0];
    }
    const std::filesystem::path checkerPath =
        executablePath.parent_path() / "tiktok-check-profile.js";

    ProcessResult checker = runProcess(
        {"node", checkerPath.string(), username},
        60,
        1024 * 1024
    );

    if (!checker.timedOut && checkerReportsLive(checker.output)) {
        ProcessResult browser = runProcess(
            {"node", "-e", browserScript, username},
            24 * 60 * 60,
            16 * 1024 * 1024
        );
        std::cout << browser.output;
        return browser.status < 0 ? 1 : browser.status;
    }

    std::cerr << "{\"username\":\"";
    for (char c : username) {
        if (c == '"' || c == '\\') std::cerr << '\\';
        if (static_cast<unsigned char>(c) >= 0x20) std::cerr << c;
    }
    std::cerr << "\",\"isLive\":false,\"error\":\"User is not currently live.\",\"timestamp\":\"";

    auto now = std::chrono::system_clock::now();
    std::time_t currentTime = std::chrono::system_clock::to_time_t(now);
    std::tm utc{};
    gmtime_r(&currentTime, &utc);
    char timestampBuffer[32];
    std::strftime(timestampBuffer, sizeof(timestampBuffer), "%Y-%m-%dT%H:%M:%S", &utc);
    auto milliseconds = std::chrono::duration_cast<std::chrono::milliseconds>(
        now.time_since_epoch()).count() % 1000;
    std::cerr << timestampBuffer << '.';
    std::cerr.width(3);
    std::cerr.fill('0');
    std::cerr << milliseconds << "Z\"}\n";
    return 1;
}
