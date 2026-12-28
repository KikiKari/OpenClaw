// abstraction-provenance: {"artifact_sha256": "a2b6b2109d275cda45aab9aa072490260d42062c49cada15c549b7955f72e0e6", "source_sha256": "833b9b3407253f0633b4ca1e3f4aabeeae9e12f988a6284998c237d004fca993", "target_language": "c"}
// doctor-install-switch-docker.sh — portiert nach c
// Quelle: shell, workspace@local:skills/github-clones/openclaw/scripts/e2e/doctor-install-switch-docker.sh
// Erzeugt: 2026-12-28 durch ABSTRACTIONS_MANAGER.py

#include <errno.h>
#include <limits.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/types.h>
#include <sys/wait.h>
#include <unistd.h>

static int run_command(char *const argv[])
{
    pid_t pid = fork();
    if (pid < 0) {
        perror("fork");
        return -1;
    }

    if (pid == 0) {
        execvp(argv[0], argv);
        perror(argv[0]);
        _exit(127);
    }

    int status;
    while (waitpid(pid, &status, 0) < 0) {
        if (errno != EINTR) {
            perror("waitpid");
            return -1;
        }
    }

    if (WIFEXITED(status)) {
        return WEXITSTATUS(status);
    }
    if (WIFSIGNALED(status)) {
        return 128 + WTERMSIG(status);
    }
    return 1;
}

static int executable_path(const char *argv0, char *out, size_t out_size)
{
    if (strchr(argv0, '/')) {
        return realpath(argv0, out) != NULL;
    }

    const char *path = getenv("PATH");
    if (path == NULL) {
        path = "";
    }

    char *copy = strdup(path);
    if (copy == NULL) {
        return 0;
    }

    char *saveptr = NULL;
    for (char *dir = strtok_r(copy, ":", &saveptr); dir != NULL;
         dir = strtok_r(NULL, ":", &saveptr)) {
        char candidate[PATH_MAX];
        if (*dir == '\0') {
            dir = ".";
        }
        if (snprintf(candidate, sizeof(candidate), "%s/%s", dir, argv0) >=
            (int)sizeof(candidate)) {
            continue;
        }
        if (access(candidate, X_OK) == 0 && realpath(candidate, out) != NULL) {
            free(copy);
            return 1;
        }
    }

    free(copy);
    return 0;
}

int main(int argc, char **argv)
{
    (void)argc;

    char executable[PATH_MAX];
    if (!executable_path(argv[0], executable, sizeof(executable))) {
        fprintf(stderr, "Cannot resolve executable path: %s\n", argv[0]);
        return 1;
    }

    char root_dir[PATH_MAX];
    if (snprintf(root_dir, sizeof(root_dir), "%s/../..", executable) >=
        (int)sizeof(root_dir)) {
        fprintf(stderr, "Repository path is too long\n");
        return 1;
    }

    char resolved_root[PATH_MAX];
    if (realpath(root_dir, resolved_root) == NULL) {
        perror("realpath");
        return 1;
    }

    const char *image_name = "openclaw-doctor-install-switch-e2e";
    char dockerfile[PATH_MAX];
    if (snprintf(dockerfile, sizeof(dockerfile), "%s/scripts/e2e/Dockerfile",
                 resolved_root) >= (int)sizeof(dockerfile)) {
        fprintf(stderr, "Dockerfile path is too long\n");
        return 1;
    }

    printf("Building Docker image...\n");
    fflush(stdout);

    char *build_args[] = {
        "docker", "build", "-t", (char *)image_name, "-f", dockerfile,
        resolved_root, NULL
    };
    int result = run_command(build_args);
    if (result != 0) {
        return result;
    }

    const char *script =
        "set -euo pipefail\n"
        "\n"
        "# Keep logs focused; the npm global install step can emit noisy deprecation warnings.\n"
        "export npm_config_loglevel=error\n"
        "export npm_config_fund=false\n"
        "export npm_config_audit=false\n"
        "\n"
        "# Stub systemd/loginctl so doctor + daemon flows work in Docker.\n"
        "export PATH=\"/tmp/openclaw-bin:$PATH\"\n"
        "mkdir -p /tmp/openclaw-bin\n"
        "\n"
        "cat > /tmp/openclaw-bin/systemctl <<'SYSTEMCTL'\n"
        "#!/usr/bin/env bash\n"
        "set -euo pipefail\n"
        "\n"
        "args=(\"$@\")\n"
        "if [[ \"${args[0]:-}\" == \"--user\" ]]; then\n"
        "  args=(\"${args[@]:1}\")\n"
        "fi\n"
        "cmd=\"${args[0]:-}\"\n"
        "case \"$cmd\" in\n"
        "  status)\n"
        "    exit 0\n"
        "    ;;\n"
        "  is-enabled)\n"
        "    unit=\"${args[1]:-}\"\n"
        "    unit_path=\"$HOME/.config/systemd/user/${unit}\"\n"
        "    if [ -f \"$unit_path\" ]; then\n"
        "      echo \"enabled\"\n"
        "      exit 0\n"
        "    fi\n"
        "    echo \"disabled\" >&2\n"
        "    exit 1\n"
        "    ;;\n"
        "  show)\n"
        "    echo \"ActiveState=inactive\"\n"
        "    echo \"SubState=dead\"\n"
        "    echo \"MainPID=0\"\n"
        "    echo \"ExecMainStatus=0\"\n"
        "    echo \"ExecMainCode=0\"\n"
        "    exit 0\n"
        "    ;;\n"
        "  *)\n"
        "    exit 0\n"
        "    ;;\n"
        "esac\n"
        "SYSTEMCTL\n"
        "chmod +x /tmp/openclaw-bin/systemctl\n"
        "\n"
        "cat > /tmp/openclaw-bin/loginctl <<'LOGINCTL'\n"
        "#!/usr/bin/env bash\n"
        "set -euo pipefail\n"
        "\n"
        "if [[ \"$*\" == *\"show-user\"* ]]; then\n"
        "  echo \"Linger=yes\"\n"
        "  exit 0\n"
        "fi\n"
        "if [[ \"$*\" == *\"enable-linger\"* ]]; then\n"
        "  exit 0\n"
        "fi\n"
        "exit 0\n"
        "LOGINCTL\n"
        "chmod +x /tmp/openclaw-bin/loginctl\n"
        "\n"
        "# Install the npm-global variant from the local /app source.\n"
        "# `npm pack` can emit script output; keep only the tarball name.\n"
        "pkg_tgz=\"$(npm pack --ignore-scripts --silent /app | tail -n 1 | tr -d '\\r')\"\n"
        "if [ ! -f \"/app/$pkg_tgz\" ]; then\n"
        "  echo \"npm pack failed (expected /app/$pkg_tgz)\"\n"
        "  exit 1\n"
        "fi\n"
        "npm_log=\"/tmp/openclaw-doctor-switch-npm-install.log\"\n"
        "if ! npm install -g --prefix /tmp/npm-prefix \"/app/$pkg_tgz\" >\"$npm_log\" 2>&1; then\n"
        "  cat \"$npm_log\"\n"
        "  exit 1\n"
        "fi\n"
        "\n"
        "npm_bin=\"/tmp/npm-prefix/bin/openclaw\"\n"
        "npm_root=\"/tmp/npm-prefix/lib/node_modules/openclaw\"\n"
        "if [ -f \"$npm_root/dist/index.mjs\" ]; then\n"
        "  npm_entry=\"$npm_root/dist/index.mjs\"\n"
        "else\n"
        "  npm_entry=\"$npm_root/dist/index.js\"\n"
        "fi\n"
        "\n"
        "if [ -f \"/app/dist/index.mjs\" ]; then\n"
        "  git_entry=\"/app/dist/index.mjs\"\n"
        "else\n"
        "  git_entry=\"/app/dist/index.js\"\n"
        "fi\n"
        "git_cli=\"/app/openclaw.mjs\"\n"
        "\n"
        "assert_entrypoint() {\n"
        "  local unit_path=\"$1\"\n"
        "  local expected=\"$2\"\n"
        "  local exec_line=\"\"\n"
        "  exec_line=$(grep -m1 \"^ExecStart=\" \"$unit_path\" || true)\n"
        "  if [ -z \"$exec_line\" ]; then\n"
        "    echo \"Missing ExecStart in $unit_path\"\n"
        "    exit 1\n"
        "  fi\n"
        "  exec_line=\"${exec_line#ExecStart=}\"\n"
        "  entrypoint=$(echo \"$exec_line\" | awk \"{print \\$2}\")\n"
        "  entrypoint=\"${entrypoint%\\\"}\"\n"
        "  entrypoint=\"${entrypoint#\\\"}\"\n"
        "  if [ \"$entrypoint\" != \"$expected\" ]; then\n"
        "    echo \"Expected entrypoint $expected, got $entrypoint\"\n"
        "    exit 1\n"
        "  fi\n"
        "}\n"
        "\n"
        "# Each flow: install service with one variant, run doctor from the other,\n"
        "# and verify ExecStart entrypoint switches accordingly.\n"
        "run_flow() {\n"
        "  local name=\"$1\"\n"
        "  local install_cmd=\"$2\"\n"
        "  local install_expected=\"$3\"\n"
        "  local doctor_cmd=\"$4\"\n"
        "  local doctor_expected=\"$5\"\n"
        "  local install_log=\"/tmp/openclaw-doctor-switch-${name}-install.log\"\n"
        "  local doctor_log=\"/tmp/openclaw-doctor-switch-${name}-doctor.log\"\n"
        "\n"
        "  echo \"== Flow: $name ==\"\n"
        "  home_dir=$(mktemp -d \"/tmp/openclaw-switch-${name}.XXXXXX\")\n"
        "  export HOME=\"$home_dir\"\n"
        "  export USER=\"testuser\"\n"
        "\n"
        "  if ! eval \"$install_cmd\" >\"$install_log\" 2>&1; then\n"
        "    cat \"$install_log\"\n"
        "    exit 1\n"
        "  fi\n"
        "\n"
        "  unit_path=\"$HOME/.config/systemd/user/openclaw-gateway.service\"\n"
        "  if [ ! -f \"$unit_path\" ]; then\n"
        "    echo \"Missing unit file: $unit_path\"\n"
        "    exit 1\n"
        "  fi\n"
        "  assert_entrypoint \"$unit_path\" \"$install_expected\"\n"
        "\n"
        "  if ! eval \"$doctor_cmd\" >\"$doctor_log\" 2>&1; then\n"
        "    cat \"$doctor_log\"\n"
        "    exit 1\n"
        "  fi\n"
        "\n"
        "  assert_entrypoint \"$unit_path\" \"$doctor_expected\"\n"
        "}\n"
        "\n"
        "run_flow \\\n"
        "  \"npm-to-git\" \\\n"
        "  \"$npm_bin daemon install --force\" \\\n"
        "  \"$npm_entry\" \\\n"
        "  \"node $git_cli doctor --repair --force --yes\" \\\n"
        "  \"$git_entry\"\n"
        "\n"
        "run_flow \\\n"
        "  \"git-to-npm\" \\\n"
        "  \"node $git_cli daemon install --force\" \\\n"
        "  \"$git_entry\" \\\n"
        "  \"$npm_bin doctor --repair --force --yes\" \\\n"
        "  \"$npm_entry\"\n";

    printf("Running doctor install switch E2E...\n");
    fflush(stdout);

    char *run_args[] = {
        "docker", "run", "--rm", "-e", "COREPACK_ENABLE_DOWNLOAD_PROMPT=0",
        (char *)image_name, "bash", "-lc", (char *)script, NULL
    };

    return run_command(run_args);
}
