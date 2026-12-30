// abstraction-provenance: {"artifact_sha256": "2af87c4804fb9daed7f68e78e0b0b1a0ccc23dff191d135f7478eaaaec920852", "source_sha256": "38da5924a9f9749591170b68af59fb04f152712cfd3d7dea2f58232345850b44", "target_language": "cpp"}
// openclaw-npm-publish.sh — portiert nach cpp
// Quelle: shell, workspace@local:skills/github-clones/openclaw/scripts/openclaw-npm-publish.sh
// Erzeugt: 2026-12-29 durch ABSTRACTIONS_MANAGER.py

#include <cerrno>
#include <cctype>
#include <cstdio>
#include <cstdlib>
#include <filesystem>
#include <iostream>
#include <string>
#include <sys/types.h>
#include <sys/wait.h>
#include <unistd.h>
#include <vector>

struct ProcessResult {
    int status;
    std::string output;
};

static int normalizeStatus(int status) {
    if (WIFEXITED(status)) {
        return WEXITSTATUS(status);
    }
    if (WIFSIGNALED(status)) {
        return 128 + WTERMSIG(status);
    }
    return 1;
}

static ProcessResult runProcess(const std::vector<std::string>& arguments,
                               const std::vector<std::pair<std::string, std::string>>& environment,
                               bool captureOutput) {
    int pipeDescriptors[2] = {-1, -1};
    if (captureOutput && pipe(pipeDescriptors) == -1) {
        std::perror("pipe");
        return {1, {}};
    }

    pid_t pid = fork();
    if (pid == -1) {
        std::perror("fork");
        if (captureOutput) {
            close(pipeDescriptors[0]);
            close(pipeDescriptors[1]);
        }
        return {1, {}};
    }

    if (pid == 0) {
        if (captureOutput) {
            close(pipeDescriptors[0]);
            if (dup2(pipeDescriptors[1], STDOUT_FILENO) == -1) {
                std::perror("dup2");
                _exit(1);
            }
            close(pipeDescriptors[1]);
        }

        for (const auto& entry : environment) {
            if (setenv(entry.first.c_str(), entry.second.c_str(), 1) == -1) {
                std::perror("setenv");
                _exit(1);
            }
        }

        std::vector<char*> argv;
        argv.reserve(arguments.size() + 1);
        for (const auto& argument : arguments) {
            argv.push_back(const_cast<char*>(argument.c_str()));
        }
        argv.push_back(nullptr);

        execvp(argv[0], argv.data());
        std::perror(arguments[0].c_str());
        _exit(errno == ENOENT ? 127 : 126);
    }

    std::string output;
    if (captureOutput) {
        close(pipeDescriptors[1]);
        char buffer[4096];
        for (;;) {
            ssize_t count = read(pipeDescriptors[0], buffer, sizeof(buffer));
            if (count > 0) {
                output.append(buffer, static_cast<std::size_t>(count));
            } else if (count == 0) {
                break;
            } else if (errno != EINTR) {
                std::perror("read");
                break;
            }
        }
        close(pipeDescriptors[0]);
    }

    int status = 0;
    while (waitpid(pid, &status, 0) == -1) {
        if (errno != EINTR) {
            std::perror("waitpid");
            return {1, std::move(output)};
        }
    }

    return {normalizeStatus(status), std::move(output)};
}

static std::string trimTrailingNewlines(std::string value) {
    while (!value.empty() && value.back() == '\n') {
        value.pop_back();
    }
    return value;
}

static bool hasPrefix(const std::string& value, const std::string& prefix) {
    return value.size() >= prefix.size() &&
           value.compare(0, prefix.size(), prefix) == 0;
}

static std::string shellQuote(const std::string& value) {
    const auto isSafe = [](unsigned char c) {
        return (c >= 'a' && c <= 'z') ||
               (c >= 'A' && c <= 'Z') ||
               (c >= '0' && c <= '9') ||
               c == '_' || c == '@' || c == '%' || c == '+' ||
               c == '=' || c == ':' || c == ',' || c == '.' ||
               c == '/' || c == '-';
    };

    bool safe = true;
    bool hasControl = false;
    for (unsigned char c : value) {
        if (!isSafe(c)) {
            safe = false;
        }
        if (c < 0x20 || c == 0x7f) {
            hasControl = true;
        }
    }

    if (safe) {
        return value;
    }

    if (hasControl) {
        static const char hex[] = "0123456789abcdef";
        std::string quoted = "$'";
        for (unsigned char c : value) {
            switch (c) {
                case '\\': quoted += "\\\\"; break;
                case '\'': quoted += "\\'"; break;
                case '\n': quoted += "\\n"; break;
                case '\r': quoted += "\\r"; break;
                case '\t': quoted += "\\t"; break;
                case '\a': quoted += "\\a"; break;
                case '\b': quoted += "\\b"; break;
                case '\f': quoted += "\\f"; break;
                case '\v': quoted += "\\v"; break;
                default:
                    if (c < 0x20 || c == 0x7f) {
                        quoted += "\\x";
                        quoted += hex[(c >> 4) & 0x0f];
                        quoted += hex[c & 0x0f];
                    } else {
                        quoted += static_cast<char>(c);
                    }
                    break;
            }
        }
        quoted += '\'';
        return quoted;
    }

    std::string quoted;
    for (unsigned char c : value) {
        if (isSafe(c)) {
            quoted += static_cast<char>(c);
        } else {
            quoted += '\\';
            quoted += static_cast<char>(c);
        }
    }
    return quoted;
}

int main(int argc, char* argv[]) {
    const std::string mode = argc > 1 ? argv[1] : "";
    std::string publishTarget = argc > 2 ? argv[2] : "";

    if (mode != "--publish") {
        std::cerr << "usage: bash scripts/openclaw-npm-publish.sh --publish [package.tgz]\n";
        return 2;
    }

    if (!publishTarget.empty()) {
        std::error_code error;
        if (std::filesystem::is_regular_file(publishTarget, error) && !error &&
            !hasPrefix(publishTarget, "/") &&
            !hasPrefix(publishTarget, "./") &&
            !hasPrefix(publishTarget, "../")) {
            publishTarget = "./" + publishTarget;
        }
    }

    ProcessResult versionResult = runProcess(
        {"node", "-p", "require('./package.json').version"}, {}, true);
    if (versionResult.status != 0) {
        return versionResult.status;
    }
    const std::string packageVersion = trimTrailingNewlines(std::move(versionResult.output));

    const char* requestedTagEnvironment = std::getenv("OPENCLAW_NPM_PUBLISH_TAG");
    const std::string requestedTag =
        requestedTagEnvironment != nullptr ? requestedTagEnvironment : "";
    const std::string planScript =
        "import { resolveNpmPublishPlan } from \"./scripts/openclaw-npm-release-check.ts\";\n"
        "const requestedPublishTag = process.env.REQUESTED_PUBLISH_TAG === \"latest\" ? \"latest\" : \"beta\";\n"
        "const plan = resolveNpmPublishPlan(process.env.PACKAGE_VERSION ?? \"\", undefined, requestedPublishTag);\n"
        "console.log(plan.channel);\n"
        "console.log(plan.publishTag);";

    ProcessResult planResult = runProcess(
        {"node", "--import", "tsx", "--input-type=module", "-e", planScript},
        {{"PACKAGE_VERSION", packageVersion}, {"REQUESTED_PUBLISH_TAG", requestedTag}},
        true);
    if (planResult.status != 0) {
        return planResult.status;
    }

    std::vector<std::string> publishPlan;
    std::size_t start = 0;
    while (start < planResult.output.size()) {
        const std::size_t end = planResult.output.find('\n', start);
        if (end == std::string::npos) {
            publishPlan.push_back(planResult.output.substr(start));
            start = planResult.output.size();
        } else {
            publishPlan.push_back(planResult.output.substr(start, end - start));
            start = end + 1;
        }
    }

    if (publishPlan.size() < 2) {
        std::cerr << "publish plan did not provide a release channel and publish tag\n";
        return 1;
    }

    const std::string releaseChannel = publishPlan[0];
    const std::string publishTag = publishPlan[1];

    std::vector<std::string> publishCommand = {"npm", "publish"};
    if (!publishTarget.empty()) {
        publishCommand.push_back(publishTarget);
    }
    publishCommand.insert(publishCommand.end(),
                          {"--access", "public", "--tag", publishTag, "--provenance"});

    std::cout << "Resolved package version: " << packageVersion << '\n';
    std::cout << "Resolved release channel: " << releaseChannel << '\n';
    std::cout << "Resolved publish tag: " << publishTag << '\n';
    std::cout << "Publish auth: GitHub OIDC trusted publishing\n";
    if (!publishTarget.empty()) {
        std::cout << "Resolved publish target: " << publishTarget << '\n';
    }

    std::cout << "Publish command:";
    for (const auto& argument : publishCommand) {
        std::cout << ' ' << shellQuote(argument);
    }
    std::cout << '\n';

    ProcessResult publishResult = runProcess(publishCommand, {}, false);
    return publishResult.status;
}
