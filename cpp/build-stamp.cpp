// abstraction-provenance: {"artifact_sha256": "981f02319449d3aab4251faefb86f916ae296bf8d0030e79b089fb5696b42606", "source_sha256": "8537e4253cc6ca148bc7b8cee5f458bfd0843576263cad8e98ca2c46fa47f2f1", "target_language": "cpp"}
// build-stamp.mjs — portiert nach cpp
// Quelle: javascript, Manager: build-stamp.mjs
// Erzeugt: 2027-01-01 durch ABSTRACTIONS_MANAGER.py

#include <iostream>
#include <fstream>
#include <string>
#include <vector>
#include <cstdlib>
#include <sys/stat.h>
#include <unistd.h>
#include <cstring>
#include <ctime>
#include <sys/types.h>

using namespace std;

string getGitHead(const string& cwd) {
    vector<string> cmd = {"git", "rev-parse", "HEAD"};
    char* argv[cmd.size()];
    for (size_t i = 0; i < cmd.size(); ++i) {
        argv[i] = const_cast<char*>(cmd[i].c_str());
    }
    argv[cmd.size()] = nullptr;

    FILE* pipe = popen(cmd[0].c_str(), "r");
    if (!pipe) return "";

    char buffer[256];
    size_t len = fread(buffer, 1, sizeof(buffer), pipe);
    string result(buffer, len);
    pclose(pipe);

    size_t pos = result.find_last_not_of("\n\r");
    if (pos != string::npos) {
        return result.substr(0, pos + 1);
    }
    return "";
}

string getTimestamp() {
    time_t now = time(nullptr);
    char* buffer = new char[256];
    strftime(buffer, sizeof(buffer), "%Y-%m-%dT%H:%M:%S", localtime(&now));
    string result(buffer);
    delete[] buffer;
    return result;
}

string getBuildStampPath(const string& cwd) {
    string distRoot = cwd + "/dist";
    string buildStampPath = distRoot + "/.buildstamp";
    return buildStampPath;
}

int mkdirRecursive(const string& path) {
    size_t pos = 0;
    while ((pos = path.find('/', pos)) != string::npos) {
        string dirSegment = path.substr(0, pos);
        if (dirSegment.empty()) continue;
        
        struct stat st;
        if (stat(dirSegment.c_str(), &st) != 0) {
            int ret = mkdir(dirSegment.c_str(), 0755);
            if (ret != 0) return ret;
        }
    }
    return 0;
}

int writeBuildStamp(const string& cwd, const string& timestamp, const string& gitHead) {
    string buildStampPath = getBuildStampPath(cwd);
    
    mkdirRecursive(buildStampPath.substr(0, buildStampPath.find_last_of('/')));
    
    ofstream out(buildStampPath.c_str());
    if (!out.is_open()) return -1;
    
    out << "{\"builtAt\":\"" << timestamp << "\",\"head\":\"" << gitHead << "\"}\n";
    out.close();
    
    return 0;
}

int main(int argc, char* argv[]) {
    string cwd = ".";
    if (argc > 1) {
        cwd = argv[1];
    }
    
    string timestamp = getTimestamp();
    string gitHead = getGitHead(cwd);
    
    int result = writeBuildStamp(cwd, timestamp, gitHead);
    
    return result;
}
