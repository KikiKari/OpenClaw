// abstraction-provenance: {"artifact_sha256": "d22764be23d7adb453f461086913f59ff97f25be042315819c2a8b61b0786b7c", "source_sha256": "526ee1e4f01c81a8bcb90471528d37491988c1ac752503520218b10448af7551", "target_language": "cpp"}
// package-mac-dist.sh — portiert nach cpp
// Quelle: shell, workspace@local:skills/github-clones/openclaw/scripts/package-mac-dist.sh
// Erzeugt: 2026-12-30 durch ABSTRACTIONS_MANAGER.py

#include <cerrno>
#include <cstdlib>
#include <cstring>
#include <filesystem>
#include <iostream>
#include <map>
#include <string>
#include <sys/types.h>
#include <sys/wait.h>
#include <unistd.h>
#include <vector>

namespace fs = std::filesystem;

struct Command {
    std::vector<std::string> args;
    std::map<std::string, std::string> environment;
    std::string working_directory;
    bool capture_stdout = false;
    bool suppress_stderr = false;
};

struct CommandResult {
    int status;
    std::string output;
};

class CommandFailure {
public:
    explicit CommandFailure(int status) : status(status) {}
    int status;
};

static std::string trim_command_substitution(std::string value) {
    while (!value.empty() && value.back() == '\n') {
        value.pop_back();
    }
    return value;
}

static CommandResult run_command(const Command& command) {
    if (command.args.empty()) {
        return {127, ""};
    }

    int pipe_fds[2] = {-1, -1};
    if (command.capture_stdout && pipe(pipe_fds) != 0) {
        std::cerr << "Error: pipe failed: " << std::strerror(errno) << '\n';
        return {1, ""};
    }

    pid_t pid = fork();
    if (pid < 0) {
        if (pipe_fds[0] >= 0) {
            close(pipe_fds[0]);
            close(pipe_fds[1]);
        }
        std::cerr << "Error: fork failed: " << std::strerror(errno) << '\n';
        return {1, ""};
    }

    if (pid == 0) {
        if (command.capture_stdout) {
            close(pipe_fds[0]);
            if (dup2(pipe_fds[1], STDOUT_FILENO) < 0) {
                _exit(126);
            }
            close(pipe_fds[1]);
        }

        if (command.suppress_stderr) {
            int null_fd = open("/dev/null", O_WRONLY);
            if (null_fd >= 0) {
                dup2(null_fd, STDERR_FILENO);
                close(null_fd);
            }
        }

        if (!command.working_directory.empty() &&
            chdir(command.working_directory.c_str()) != 0) {
            _exit(126);
        }

        for (const auto& [key, value] : command.environment) {
            if (setenv(key.c_str(), value.c_str(), 1) != 0) {
                _exit(126);
            }
        }

        std::vector<char*> argv;
        argv.reserve(command.args.size() + 1);
        for (const auto& arg : command.args) {
            argv.push_back(const_cast<char*>(arg.c_str()));
        }
        argv.push_back(nullptr);

        execvp(argv[0], argv.data());
        _exit(errno == ENOENT ? 127 : 126);
    }

    std::string output;
    if (command.capture_stdout) {
        close(pipe_fds[1]);
        char buffer[8192];
        for (;;) {
            ssize_t count = read(pipe_fds[0], buffer, sizeof(buffer));
            if (count > 0) {
                output.append(buffer, static_cast<std::size_t>(count));
            } else if (count == 0) {
                break;
            } else if (errno != EINTR) {
                break;
            }
        }
        close(pipe_fds[0]);
    }

    int wait_status = 0;
    while (waitpid(pid, &wait_status, 0) < 0) {
        if (errno != EINTR) {
            return {1, std::move(output)};
        }
    }

    if (WIFEXITED(wait_status)) {
        return {WEXITSTATUS(wait_status), std::move(output)};
    }
    if (WIFSIGNALED(wait_status)) {
        return {128 + WTERMSIG(wait_status), std::move(output)};
    }
    return {1, std::move(output)};
}

static int run_checked(const Command& command) {
    CommandResult result = run_command(command);
    if (result.status != 0) {
        throw CommandFailure(result.status);
    }
    return result.status;
}

static std::string get_environment(const char* name) {
    const char* value = std::getenv(name);
    return value ? value : "";
}

static bool has_environment_value(const char* name) {
    const char* value = std::getenv(name);
    return value != nullptr && value[0] != '\0';
}

static void set_environment(const std::string& name, const std::string& value) {
    if (setenv(name.c_str(), value.c_str(), 1) != 0) {
        std::cerr << "Error: unable to set environment variable " << name << '\n';
        throw CommandFailure(1);
    }
}

static bool is_digits(const std::string& value) {
    if (value.empty()) {
        return false;
    }
    for (unsigned char character : value) {
        if (character < '0' || character > '9') {
            return false;
        }
    }
    return true;
}

static std::string normalize_decimal(const std::string& value) {
    std::size_t first = value.find_first_not_of('0');
    return first == std::string::npos ? "0" : value.substr(first);
}

static bool decimal_less_than(const std::string& left, const std::string& right) {
    const std::string normalized_left = normalize_decimal(left);
    const std::string normalized_right = normalize_decimal(right);
    if (normalized_left.size() != normalized_right.size()) {
        return normalized_left.size() < normalized_right.size();
    }
    return normalized_left < normalized_right;
}

static std::string canonical_sparkle_build(const std::string& root,
                                           const std::string& version) {
    Command command;
    command.args = {"node", "--import", "tsx",
                    root + "/scripts/sparkle-build.ts",
                    "canonical-build", version};
    command.capture_stdout = true;
    command.suppress_stderr = true;
    CommandResult result = run_command(command);
    if (result.status != 0) {
        return "";
    }
    return trim_command_substitution(std::move(result.output));
}

static fs::path resolve_executable_path(const char* argv0) {
    std::string executable = argv0 ? argv0 : "";
    if (executable.find('/') != std::string::npos) {
        return fs::absolute(executable);
    }

    const std::string path = get_environment("PATH");
    std::size_t start = 0;
    while (start <= path.size()) {
        std::size_t end = path.find(':', start);
        if (end == std::string::npos) {
            end = path.size();
        }
        fs::path directory = path.substr(start, end - start);
        if (directory.empty()) {
            directory = ".";
        }
        fs::path candidate = directory / executable;
        if (access(candidate.c_str(), X_OK) == 0) {
            return fs::absolute(candidate);
        }
        start = end + 1;
    }
    return fs::absolute(executable);
}

static std::string plist_value(const std::string& app,
                               const std::string& key,
                               const std::string& fallback) {
    Command command;
    command.args = {"/usr/libexec/PlistBuddy", "-c", "Print " + key,
                    app + "/Contents/Info.plist"};
    command.capture_stdout = true;
    command.suppress_stderr = true;
    CommandResult result = run_command(command);
    if (result.status != 0) {
        return fallback;
    }
    return trim_command_substitution(std::move(result.output));
}

static std::string find_dsym(const std::string& build_root,
                             const std::string& architecture,
                             const std::string& build_config,
                             const std::string& product) {
    const std::string pattern = "*/" + build_config + "/" + product + ".dSYM";
    Command command;
    command.args = {"find", build_root + "/" + architecture, "-type", "d",
                    "-path", pattern, "-print", "-quit"};
    command.capture_stdout = true;
    CommandResult result = run_command(command);
    if (result.status != 0) {
        throw CommandFailure(result.status);
    }
    return trim_command_substitution(std::move(result.output));
}

static void print_error_and_exit_if_missing_app(const std::string& app) {
    std::error_code error;
    if (!fs::is_directory(app, error)) {
        std::cerr << "Error: missing app bundle at " << app << '\n';
        throw CommandFailure(1);
    }
}

int main(int argc, char* argv[]) {
    try {
        fs::path script_path = resolve_executable_path(argc > 0 ? argv[0] : "");
        fs::path root_path = fs::weakly_canonical(script_path.parent_path() / "..");
        const std::string root = root_path.string();
        const std::string build_root = root + "/apps/macos/.build";
        const std::string product = "OpenClaw";

        std::string build_config = get_environment("BUILD_CONFIG");
        if (build_config.empty()) {
            build_config = "release";
        }
        set_environment("BUILD_CONFIG", build_config);

        std::string build_archs = get_environment("BUILD_ARCHS");
        if (build_archs.empty()) {
            build_archs = "all";
        }
        set_environment("BUILD_ARCHS", build_archs);

        std::string bundle_id = get_environment("BUNDLE_ID");
        if (bundle_id.empty()) {
            bundle_id = "ai.openclaw.mac";
        }
        set_environment("BUNDLE_ID", bundle_id);

        std::string app_version_input = get_environment("APP_VERSION");
        if (app_version_input.empty()) {
            Command version_command;
            version_command.args = {"node", "-p",
                                    "require('./package.json').version"};
            version_command.working_directory = root;
            version_command.capture_stdout = true;
            version_command.suppress_stderr = true;
            CommandResult version_result = run_command(version_command);
            app_version_input = version_result.status == 0
                                    ? trim_command_substitution(
                                          std::move(version_result.output))
                                    : "0.0.0";
        }

        if (!has_environment_value("APP_BUILD") && build_config == "release") {
            std::string canonical_build =
                canonical_sparkle_build(root, app_version_input);
            if (is_digits(canonical_build)) {
                set_environment("APP_BUILD", canonical_build);
            }
        }

        Command package_command;
        package_command.args = {root + "/scripts/package-mac-app.sh"};
        run_checked(package_command);

        const std::string app = root + "/dist/OpenClaw.app";
        print_error_and_exit_if_missing_app(app);

        const std::string version =
            plist_value(app, "CFBundleShortVersionString", "0.0.0");
        const std::string bundle_version =
            plist_value(app, "CFBundleVersion", "");
        const std::string actual_bundle_id =
            plist_value(app, "CFBundleIdentifier", "");
        const std::string actual_feed_url =
            plist_value(app, "SUFeedURL", "");

        const std::string zip = root + "/dist/OpenClaw-" + version + ".zip";
        const std::string dmg = root + "/dist/OpenClaw-" + version + ".dmg";
        const std::string notary_zip =
            root + "/dist/OpenClaw-" + version + ".notary.zip";
        const std::string dsym_zip =
            root + "/dist/OpenClaw-" + version + ".dSYM.zip";

        const std::string skip_notarize = get_environment("SKIP_NOTARIZE");
        const bool notarize = skip_notarize != "1";
        const std::string skip_dsym = get_environment("SKIP_DSYM");
        const std::string skip_dmg = get_environment("SKIP_DMG");

        if (build_config == "release") {
            if (actual_bundle_id.size() >= 6 &&
                actual_bundle_id.compare(actual_bundle_id.size() - 6, 6,
                                         ".debug") == 0) {
                std::cerr << "Error: release packaging produced debug bundle id '"
                          << actual_bundle_id << "'.\n";
                throw CommandFailure(1);
            }

            if (actual_feed_url.empty()) {
                std::cerr
                    << "Error: release packaging produced an empty SUFeedURL.\n";
                throw CommandFailure(1);
            }

            const std::string canonical_build =
                canonical_sparkle_build(root, version);
            if (is_digits(canonical_build)) {
                if (!is_digits(bundle_version)) {
                    std::cerr
                        << "Error: release packaging produced non-numeric "
                           "CFBundleVersion '"
                        << bundle_version << "'.\n";
                    throw CommandFailure(1);
                }
                if (decimal_less_than(bundle_version, canonical_build)) {
                    std::cerr
                        << "Error: CFBundleVersion '"
                        << bundle_version
                        << "' is below the canonical Sparkle floor '"
                        << canonical_build << "' for '" << version << "'.\n";
                    std::cerr
                        << "Set APP_BUILD explicitly only when you need a "
                           "higher correction build.\n";
                    throw CommandFailure(1);
                }
            }
        }

        if (notarize) {
            std::cout << "📦 Notary zip: " << notary_zip << '\n';
            run_checked(Command{{"/bin/rm", "-f", notary_zip}});
            run_checked(Command{{"ditto", "-c", "-k", "--sequesterRsrc",
                                 "--keepParent", app, notary_zip}});

            Command notarize_command;
            notarize_command.args = {
                root + "/scripts/notarize-mac-artifact.sh", notary_zip};
            notarize_command.environment["STAPLE_APP_PATH"] = app;
            run_checked(notarize_command);

            run_checked(Command{{"/bin/rm", "-f", notary_zip}});
        }

        std::cout << "📦 Zip: " << zip << '\n';
        run_checked(Command{{"/bin/rm", "-f", zip}});
        run_checked(Command{{"ditto", "-c", "-k", "--sequesterRsrc",
                             "--keepParent", app, zip}});

        if (skip_dmg != "1") {
            std::cout << "💿 DMG: " << dmg << '\n';
            run_checked(Command{{root + "/scripts/create-dmg.sh", app, dmg}});

            if (notarize) {
                if (has_environment_value("SIGN_IDENTITY")) {
                    std::cout << "🔏 Signing DMG: " << dmg << '\n';
                    run_checked(Command{{"/usr/bin/codesign", "--force",
                                         "--sign",
                                         get_environment("SIGN_IDENTITY"),
                                         "--timestamp", dmg}});
                }
                run_checked(Command{
                    {root + "/scripts/notarize-mac-artifact.sh", dmg}});
            }
        } else {
            std::cout << "💿 Skipping DMG (SKIP_DMG=1)\n";
        }

        if (skip_dsym != "1") {
            const std::string dsym_arm64 =
                find_dsym(build_root, "arm64", build_config, product);
            const std::string dsym_x86 =
                find_dsym(build_root, "x86_64", build_config, product);

            if (!dsym_arm64.empty() || !dsym_x86.empty()) {
                const std::string tmp_dsym = root + "/dist/" + product + ".dSYM";
                run_checked(Command{{"/bin/rm", "-rf", tmp_dsym}});

                if (!dsym_arm64.empty() && !dsym_x86.empty()) {
                    run_checked(Command{{"/bin/cp", "-R", dsym_arm64, tmp_dsym}});

                    const std::string dwarf_out =
                        tmp_dsym + "/Contents/Resources/DWARF/" + product;
                    const std::string dwarf_arm =
                        dsym_arm64 + "/Contents/Resources/DWARF/" + product;
                    const std::string dwarf_x86 =
                        dsym_x86 + "/Contents/Resources/DWARF/" + product;

                    std::error_code arm_error;
                    std::error_code x86_error;
                    const bool arm_exists =
                        fs::is_regular_file(dwarf_arm, arm_error);
                    const bool x86_exists =
                        fs::is_regular_file(dwarf_x86, x86_error);

                    if (arm_exists && x86_exists) {
                        run_checked(Command{{"/usr/bin/lipo", "-create",
                                             dwarf_arm, dwarf_x86, "-output",
                                             dwarf_out}});
                    } else {
                        std::cerr
                            << "WARN: Missing DWARF binaries for dSYM merge "
                               "(continuing)\n";
                    }
                } else {
                    run_checked(Command{{"/bin/cp", "-R",
                                         dsym_arm64.empty() ? dsym_x86
                                                            : dsym_arm64,
                                         tmp_dsym}});
                }

                std::cout << "🧩 dSYM: " << dsym_zip << '\n';
                run_checked(Command{{"/bin/rm", "-f", dsym_zip}});
                run_checked(Command{{"ditto", "-c", "-k", "--keepParent",
                                     tmp_dsym, dsym_zip}});
                run_checked(Command{{"/bin/rm", "-rf", tmp_dsym}});
            } else {
                std::cerr << "WARN: dSYM not found; skipping zip "
                             "(set SKIP_DSYM=1 to silence)\n";
            }
        }

        return 0;
    } catch (const CommandFailure& failure) {
        return failure.status;
    } catch (const std::exception& error) {
        std::cerr << "Error: " << error.what() << '\n';
        return 1;
    }
}
