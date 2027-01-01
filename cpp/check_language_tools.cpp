// abstraction-provenance: {"artifact_sha256": "e6e780290a416fc8f11aa207044e6cf539a0d1c4afd37df478e99f173c8575b1", "source_sha256": "d98778a027f2c2941bd267f4559b018f2bc745d7899d716557a18afa79e609a4", "target_language": "cpp"}
// check_language_tools.py — portiert nach cpp
// Quelle: python, Manager: check_language_tools.py
// Erzeugt: 2027-01-01 durch ABSTRACTIONS_MANAGER.py

#include <cstdlib>
#include <cstdio>
#include <cstring>
#include <fstream>
#include <functional>
#include <iostream>
#include <map>
#include <string>
#include <system_error>
#include <vector>

static std::string run_command(const std::vector<std::string>& command,
                               const std::string& path,
                               const std::string& env_override)
{
    std::string env = getenv("PATH");
    std::string command_line = command[0];
    for (size_t i = 1; i < command.size(); ++i)
        command_line += " " + command[i];
    command_line += " " + path;

    std::string result;
    if (system(command_line.c_str()) == 0)
        return result;

    return "FAILED";
}

int main()
{
    std::string temp_dir = getenv("TMPDIR");
    if (!temp_dir)
        temp_dir = getenv("TMP");
    if (!temp_dir)
        temp_dir = "/tmp";

    std::string path = std::string(temp_dir) + "/check_language_tools";

    std::map<std::string, std::pair<std::vector<std::string>, std::string>> cases = {
        {"javascript", {{"node", "--check"}, "console.log(1);\n"}},
        {"perl5", {{"perl", "-c"}, "use strict;\nprint 1;\n"}},
        {"python", {{"python3", "-m", "py_compile"}, "print(1)\n"}},
        {"shell", {{"bash", "-n"}, "echo 1\n"}},
        {"perl6", {{"raku", "-c"}, "say 1;\n"}},
        {"ruby", {{"ruby", "-c"}, "puts 1\n"}},
        {"lua", {{"luac", "-p"}, "print(1)\n"}},
        {"go", {{"gofmt", "-e"}, "package main\nfunc main() {}\n"}},
    };

    for (const auto& entry : cases)
    {
        const std::string& name = entry.first;
        const std::vector<std::string>& command = entry.second.first;
        const std::string& code = entry.second.second;

        std::ofstream file(path + "." + name, std::ios::out | std::ios::trunc);
        if (!file)
        {
            std::cerr << name << ": could not create file\n";
            return 1;
        }
        file << code;
        file.close();

        if (system(command[0].c_str() + " " + command_line.substr(command[0].size() + 1) + " " + path + "." + name) == 0)
        {
            std::cout << name << " ok\n";
        }
        else
        {
            std::cout << name << " FAILED\n";
            return 1;
        }
    }

    std::string powershell_path = path + ".test.ps1";
    std::ofstream file(powershell_path, std::ios::out | std::ios::trunc);
    if (!file)
    {
        std::cerr << "powershell: could not create file\n";
        return 1;
    }
    file << "Write-Output 1\n";
    file.close();

    if (system("pwsh -NoProfile -Command '$null = [ScriptBlock]::Create((Get-Content -Raw " + powershell_path + "))'") == 0)
    {
        std::cout << "powershell ok\n";
    }
    else
    {
        std::cout << "powershell FAILED\n";
        return 1;
    }

    if (system("tclsh -e 'if {![info complete {set x 1}]} {exit 1}'") == 0)
    {
        std::cout << "tcl ok\n";
    }
    else
    {
        std::cout << "tcl FAILED\n";
        return 1;
    }

    return 0;
}
