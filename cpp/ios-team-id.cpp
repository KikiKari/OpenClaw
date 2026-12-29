// abstraction-provenance: {"artifact_sha256": "4260a3ba7e2670a38d2b23a1d4ef0fe18a472f2910ffdda7d01625bf2292e170", "source_sha256": "ff0a573c1d18ce8554e3d7311f3c2ae463c9664ad4b824e0cb5888b499733213", "target_language": "cpp"}
// ios-team-id.sh — portiert nach cpp
// Quelle: shell, workspace@local:skills/github-clones/openclaw/scripts/ios-team-id.sh
// Erzeugt: 2026-12-29 durch ABSTRACTIONS_MANAGER.py

#include <algorithm>
#include <cctype>
#include <cstdio>
#include <cstdlib>
#include <filesystem>
#include <iostream>
#include <string>
#include <vector>

namespace {

std::string shellQuote(const std::string& value) {
    std::string quoted = "'";
    for (char c : value) {
        if (c == '\'') {
            quoted += "'\\''";
        } else {
            quoted += c;
        }
    }
    quoted += "'";
    return quoted;
}

std::string capture(const std::string& command, int* status = nullptr) {
    std::string output;
    FILE* pipe = popen(command.c_str(), "r");
    if (!pipe) {
        if (status) {
            *status = -1;
        }
        return output;
    }

    char buffer[4096];
    while (std::fgets(buffer, sizeof(buffer), pipe)) {
        output += buffer;
    }

    int result = pclose(pipe);
    if (status) {
        *status = result;
    }
    return output;
}

bool commandExists(const std::string& candidate) {
    int status = 0;
    capture("command -v " + shellQuote(candidate) + " >/dev/null 2>&1", &status);
    return status == 0;
}

std::string detectPython() {
    std::vector<std::string> candidates;
    const char* configured = std::getenv("IOS_PYTHON_BIN");
    if (configured && *configured) {
        candidates.emplace_back(configured);
    }
    candidates.emplace_back("python3");
    candidates.emplace_back("python");
    candidates.emplace_back("/usr/bin/python3");

    for (const auto& candidate : candidates) {
        if (!candidate.empty() && commandExists(candidate)) {
            return candidate;
        }
    }
    return "";
}

std::string removeCarriageReturns(std::string value) {
    value.erase(std::remove(value.begin(), value.end(), '\r'), value.end());
    return value;
}

std::string environmentOrDefault(const char* name, const std::string& fallback) {
    const char* value = std::getenv(name);
    return value && *value ? std::string(value) : fallback;
}

struct Team {
    std::string id;
    std::string isFree;
    std::string name;
};

std::vector<Team> teams;

void appendTeam(std::string id, std::string isFree, std::string name) {
    id = removeCarriageReturns(std::move(id));
    isFree = removeCarriageReturns(std::move(isFree));
    name = removeCarriageReturns(std::move(name));

    if (id.empty()) {
        return;
    }

    for (const auto& team : teams) {
        if (team.id == id) {
            return;
        }
    }

    teams.push_back({std::move(id), std::move(isFree), std::move(name)});
}

std::string homeDirectory() {
    const char* home = std::getenv("HOME");
    return home ? home : "";
}

void loadTeamsFromXcodePreferences(const std::string& python) {
    const std::filesystem::path plistPath =
        std::filesystem::path(homeDirectory()) /
        "Library/Preferences/com.apple.dt.Xcode.plist";

    if (!std::filesystem::is_regular_file(plistPath) || python.empty()) {
        return;
    }

    const std::string script =
        "import json\n"
        "import sys\n"
        "\n"
        "try:\n"
        "    data = json.load(sys.stdin)\n"
        "except Exception:\n"
        "    raise SystemExit(0)\n"
        "\n"
        "if not isinstance(data, dict):\n"
        "    raise SystemExit(0)\n"
        "\n"
        "for teams in data.values():\n"
        "    if not isinstance(teams, list):\n"
        "        continue\n"
        "    for team in teams:\n"
        "        if not isinstance(team, dict):\n"
        "            continue\n"
        "        team_id = str(team.get(\"teamID\", \"\")).strip()\n"
        "        if not team_id:\n"
        "            continue\n"
        "        is_free = \"1\" if bool(team.get(\"isFreeProvisioningTeam\", False)) else \"0\"\n"
        "        team_name = str(team.get(\"teamName\", \"\")).replace(\"\\t\", \" \").strip()\n"
        "        print(f\"{team_id}\\t{is_free}\\t{team_name}\")\n";

    const std::string command =
        "plutil -extract IDEProvisioningTeams json -o - " +
        shellQuote(plistPath.string()) + " 2>/dev/null | " +
        shellQuote(python) + " -c " + shellQuote(script);

    const std::string output = capture(command);
    std::size_t start = 0;
    while (start < output.size()) {
        std::size_t end = output.find('\n', start);
        if (end == std::string::npos) {
            end = output.size();
        }

        const std::string line = output.substr(start, end - start);
        if (!line.empty()) {
            const std::size_t firstTab = line.find('\t');
            if (firstTab != std::string::npos) {
                const std::size_t secondTab = line.find('\t', firstTab + 1);
                if (secondTab == std::string::npos) {
                    appendTeam(line.substr(0, firstTab),
                               line.substr(firstTab + 1), "");
                } else {
                    appendTeam(line.substr(0, firstTab),
                               line.substr(firstTab + 1, secondTab - firstTab - 1),
                               line.substr(secondTab + 1));
                }
            } else {
                appendTeam(line, "0", "");
            }
        }

        start = end + 1;
    }
}

void loadTeamsFromLegacyDefaultsKey() {
    const std::string output = capture(
        "defaults read com.apple.dt.Xcode IDEProvisioningTeamIdentifiers "
        "2>/dev/null | grep -Eo '[A-Z0-9]{10}' || true");

    std::size_t start = 0;
    while (start < output.size()) {
        std::size_t end = output.find('\n', start);
        if (end == std::string::npos) {
            end = output.size();
        }
        if (end > start) {
            appendTeam(output.substr(start, end - start), "0", "");
        }
        start = end + 1;
    }
}

void loadTeamsFromXcodeManagedProfiles(const std::string& python) {
    const std::filesystem::path profilesDir =
        std::filesystem::path(homeDirectory()) /
        "Library/MobileDevice/Provisioning Profiles";

    if (!std::filesystem::is_directory(profilesDir) || python.empty()) {
        return;
    }

    std::vector<std::filesystem::path> profiles;
    std::error_code error;
    for (std::filesystem::directory_iterator it(profilesDir, error), end;
         !error && it != end; it.increment(error)) {
        std::error_code typeError;
        if (it->is_regular_file(typeError) &&
            it->path().extension() == ".mobileprovision") {
            profiles.push_back(it->path());
        }
    }
    std::sort(profiles.begin(), profiles.end());

    const std::string script =
        "import plistlib, sys\n"
        "try:\n"
        "    raw = sys.stdin.buffer.read()\n"
        "    if not raw:\n"
        "        raise SystemExit(0)\n"
        "    d = plistlib.loads(raw)\n"
        "    for tid in d.get(\"TeamIdentifier\", []):\n"
        "        print(tid)\n"
        "except Exception:\n"
        "    pass\n";

    std::vector<std::string> found;
    for (const auto& profile : profiles) {
        const std::string command =
            "security cms -D -i " + shellQuote(profile.string()) +
            " 2>/dev/null | " + shellQuote(python) +
            " -c " + shellQuote(script) + " 2>/dev/null";
        const std::string output = capture(command);

        std::size_t start = 0;
        while (start < output.size()) {
            std::size_t end = output.find('\n', start);
            if (end == std::string::npos) {
                end = output.size();
            }
            if (end > start) {
                found.push_back(output.substr(start, end - start));
            }
            start = end + 1;
        }
    }

    std::sort(found.begin(), found.end());
    found.erase(std::unique(found.begin(), found.end()), found.end());

    for (const auto& team : found) {
        appendTeam(team, "0", "");
    }
}

bool hasXcodeAccount() {
    const std::filesystem::path plistPath =
        std::filesystem::path(homeDirectory()) /
        "Library/Preferences/com.apple.dt.Xcode.plist";

    if (!std::filesystem::is_regular_file(plistPath)) {
        return false;
    }

    const std::string accounts = capture(
        "defaults read com.apple.dt.Xcode DVTDeveloperAccountManagerAppleIDLists "
        "2>/dev/null || true");

    return !accounts.empty() &&
           accounts.find("does not exist") == std::string::npos &&
           accounts.find("identifier") != std::string::npos;
}

void loadTeamsFromKeychain() {
    const std::string output = capture(
        "security find-identity -p codesigning -v 2>/dev/null "
        "| grep -Eo '\\([A-Z0-9]{10}\\)' | tr -d '()' || true");

    std::size_t start = 0;
    while (start < output.size()) {
        std::size_t end = output.find('\n', start);
        if (end == std::string::npos) {
            end = output.size();
        }
        if (end > start) {
            appendTeam(output.substr(start, end - start), "0", "");
        }
        start = end + 1;
    }
}

std::string lowercase(std::string value) {
    std::transform(value.begin(), value.end(), value.begin(),
                   [](unsigned char c) {
                       return static_cast<char>(std::tolower(c));
                   });
    return value;
}

void printTeamAndExit(const std::string& team) {
    std::cout << team << '\n';
    std::exit(0);
}

}  // namespace

int main() {
    const char* developmentTeam = std::getenv("IOS_DEVELOPMENT_TEAM");
    if (developmentTeam && *developmentTeam) {
        std::cout << developmentTeam << '\n';
        return 0;
    }

    std::string preferredTeam = environmentOrDefault(
        "IOS_PREFERRED_TEAM_ID",
        environmentOrDefault("OPENCLAW_IOS_DEFAULT_TEAM_ID", "Y5PE65HELJ"));
    std::string preferredTeamName =
        environmentOrDefault("IOS_PREFERRED_TEAM_NAME", "");
    const std::string allowKeychainFallback =
        environmentOrDefault("IOS_ALLOW_KEYCHAIN_TEAM_FALLBACK", "0");
    const std::string preferNonFreeTeam =
        environmentOrDefault("IOS_PREFER_NON_FREE_TEAM", "1");

    preferredTeam = removeCarriageReturns(std::move(preferredTeam));
    preferredTeamName = removeCarriageReturns(std::move(preferredTeamName));

    const std::string python = detectPython();

    loadTeamsFromXcodePreferences(python);
    loadTeamsFromLegacyDefaultsKey();

    if (teams.empty()) {
        loadTeamsFromXcodeManagedProfiles(python);
    }

    if (teams.empty() && allowKeychainFallback == "1") {
        loadTeamsFromKeychain();
    }

    if (teams.empty()) {
        if (hasXcodeAccount()) {
            std::cerr << "An Apple account is signed in to Xcode, but no Team ID could be resolved.\n"
                      << '\n'
                      << "On Xcode 16+, team data is not written until you build a project.\n"
                      << "To fix this, do ONE of the following:\n"
                      << '\n'
                      << "  1. Open the iOS project in Xcode, select your Team in Signing &\n"
                      << "     Capabilities, and build once. Then re-run this script.\n"
                      << '\n'
                      << "  2. Set your Team ID directly:\n"
                      << "       export IOS_DEVELOPMENT_TEAM=<your-10-char-team-id>\n"
                      << "     Find your Team ID at: https://developer.apple.com/account#MembershipDetailsCard\n";
        } else if (allowKeychainFallback == "1") {
            std::cerr << "No Apple Team ID found. Open Xcode or install signing certificates first.\n";
        } else {
            std::cerr << "No Apple Team ID found in Xcode accounts. Open Xcode → Settings → Accounts and sign in, then retry.\n"
                      << "(Set IOS_ALLOW_KEYCHAIN_TEAM_FALLBACK=1 to allow keychain-only team detection.)\n";
        }
        return 1;
    }

    for (const auto& team : teams) {
        if (team.id == preferredTeam) {
            printTeamAndExit(team.id);
        }
    }

    if (!preferredTeamName.empty()) {
        const std::string preferredNameLower = lowercase(preferredTeamName);
        for (const auto& team : teams) {
            if (lowercase(team.name) == preferredNameLower) {
                printTeamAndExit(team.id);
            }
        }
    }

    if (preferNonFreeTeam == "1") {
        for (const auto& team : teams) {
            if (team.isFree == "0") {
                printTeamAndExit(team.id);
            }
        }
    }

    std::cout << teams.front().id << '\n';
    return 0;
}
