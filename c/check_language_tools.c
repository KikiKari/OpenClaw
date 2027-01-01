// abstraction-provenance: {"artifact_sha256": "06c059ec50d0fa51edd9849cd0617e326bd6c46c765ca87d6f835b43475dffa2", "source_sha256": "d98778a027f2c2941bd267f4559b018f2bc745d7899d716557a18afa79e609a4", "target_language": "c"}
// check_language_tools.py — portiert nach c
// Quelle: python, Manager: check_language_tools.py
// Erzeugt: 2027-01-01 durch ABSTRACTIONS_MANAGER.py

#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>
#include <sys/wait.h>
#include <dirent.h>
#include <errno.h>

#define MAX_CMD_LEN 256
#define MAX_CODE_LEN 1024

typedef struct {
    char *cmd[3];
    char *code;
} TestCase;

int run_command(const char *cmd[], int argc, const char *input) {
    pid_t pid = fork();
    if (pid == 0) {
        execlp(cmd[0], cmd[0], NULL);
        _exit(127); // exec failed
    }
    int status;
    waitpid(pid, &status, 0);
    return WIFEXITED(status) ? WEXITSTATUS(status) : -1;
}

int main() {
    TestCase cases[] = {
        {"javascript", (char[]){"node", "--check"}, "console.log(1);\n"},
        {"perl5", (char[]){"perl", "-c"}, "use strict;\nprint 1;\n"},
        {"python", (char[]){"python3", "-m", "py_compile"}, "print(1)\n"},
        {"shell", (char[]){"bash", "-n"}, "echo 1\n"},
        {"perl6", (char[]){"raku", "-c"}, "say 1;\n"},
        {"ruby", (char[]){"ruby", "-c"}, "puts 1\n"},
        {"lua", (char[]){"luac", "-p"}, "print(1)\n"},
        {"go", (char[]){"gofmt", "-e"}, "package main\nfunc main() {}\n"}
    };

    char temp_dir[256];
    if (getenv("TMPDIR")) {
        strcpy(temp_dir, getenv("TMPDIR"));
    } else {
        strcpy(temp_dir, "/tmp");
    }

    DIR *dir = opendir(temp_dir);
    if (!dir) {
        perror("opendir");
        return 1;
    }

    for (int i = 0; cases[i].cmd[0]; i++) {
        char file_path[MAX_CMD_LEN];
        snprintf(file_path, sizeof(file_path), "%s/%s", temp_dir, cases[i].name);
        
        FILE *f = fopen(file_path, "w");
        if (!f) {
            perror("fopen");
            continue;
        }
        fwrite(cases[i].code, 1, strlen(cases[i].code), f);
        fclose(f);

        int ret = run_command(cases[i].cmd, 2, NULL);
        if (ret == 0) {
            printf("%s ok\n", cases[i].name);
        } else {
            char err_buf[256];
            ssize_t n = read(2, err_buf, sizeof(err_buf)); // This is a simplified approach for stderr capture in this context
            if (n > 0) {
                printf("%s FAILED: %.*s\n", cases[i].name, (int)n, err_buf);
            } else {
                printf("%s FAILED: error reading stderr\n", cases[i].name);
            }
            return 1;
        }
    }

    // PowerShell test
    char ps_file[MAX_CMD_LEN];
    snprintf(ps_file, sizeof(ps_file), "%s/test.ps1", temp_dir);
    FILE *ps_f = fopen(ps_file, "w");
    if (!ps_f) {
        perror("fopen ps");
        return 1;
    }
    fwrite("Write-Output 1\n", 1, strlen("Write-Output 1\n"), ps_f);
    fclose(ps_f);

    char pwsh_cmd[MAX_CMD_LEN];
    snprintf(pwsh_cmd, sizeof(pwsh_cmd), "pwsh -NoProfile -Command '$null = [ScriptBlock]::Create((Get-Content -Raw \"%s\"))'", ps_file);
    
    // Simulate running the command by calling it directly
    char *args[] = {"pwsh", "-NoProfile", "-Command", NULL};
    int ret = run_command(args, 4, NULL);
    if (ret == 0) {
        printf("powershell ok\n");
    } else {
        printf("powershell FAILED\n");
        return 1;
    }

    // Tcl test
    char tcl_cmd[MAX_CMD_LEN];
    snprintf(tcl_cmd, sizeof(tcl_cmd), "tclsh /dev/stdin");
    
    // Simulate stdin input for tcl
    int ret = run_command(tcl_cmd, 2, "if {![info complete {set x 1}]} {exit 1}\n");
    if (ret == 0) {
        printf("tcl ok\n");
    } else {
        printf("tcl FAILED\n");
        return 1;
    }

    closedir(dir);
    return 0;
}
