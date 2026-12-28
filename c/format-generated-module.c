// abstraction-provenance: {"artifact_sha256": "d7739cd4ef2a04797d74ffabd6a4030135ff3a2c47d6956ff86ec90e6464c152", "source_sha256": "5826d57477404d40d10bccd3a144f22f3f46ce4897073fa71d1d3868edfe8719", "target_language": "c"}
// format-generated-module.mjs — portiert nach c
// Quelle: javascript, workspace@local:skills/github-clones/openclaw/scripts/lib/format-generated-module.mjs
// Erzeugt: 2026-12-28 durch ABSTRACTIONS_MANAGER.py

#define _GNU_SOURCE

#include <errno.h>
#include <fcntl.h>
#include <poll.h>
#include <stdarg.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/types.h>
#include <sys/wait.h>
#include <unistd.h>

typedef struct {
    char *data;
    size_t length;
    size_t capacity;
} StringBuffer;

static int buffer_append(StringBuffer *buffer, const char *data, size_t length)
{
    if (length > (size_t)-1 - buffer->length - 1) {
        return -1;
    }

    size_t required = buffer->length + length + 1;
    if (required > buffer->capacity) {
        size_t capacity = buffer->capacity ? buffer->capacity : 256;
        while (capacity < required) {
            if (capacity > (size_t)-1 / 2) {
                capacity = required;
                break;
            }
            capacity *= 2;
        }

        char *resized = realloc(buffer->data, capacity);
        if (!resized) {
            return -1;
        }
        buffer->data = resized;
        buffer->capacity = capacity;
    }

    memcpy(buffer->data + buffer->length, data, length);
    buffer->length += length;
    buffer->data[buffer->length] = '\0';
    return 0;
}

static char *buffer_take_string(StringBuffer *buffer)
{
    if (!buffer->data) {
        buffer->data = calloc(1, 1);
    }
    return buffer->data;
}

static char *duplicate_string(const char *value)
{
    if (!value) {
        return NULL;
    }
    size_t length = strlen(value);
    char *copy = malloc(length + 1);
    if (copy) {
        memcpy(copy, value, length + 1);
    }
    return copy;
}

static void set_error(char **error_message, const char *format, ...)
{
    if (!error_message) {
        return;
    }

    *error_message = NULL;
    va_list arguments;
    va_start(arguments, format);
    va_list copy;
    va_copy(copy, arguments);
    int length = vsnprintf(NULL, 0, format, copy);
    va_end(copy);

    if (length >= 0) {
        char *message = malloc((size_t)length + 1);
        if (message) {
            vsnprintf(message, (size_t)length + 1, format, arguments);
            *error_message = message;
        }
    }
    va_end(arguments);
}

static char *normalize_path(const char *path, const char *base)
{
    if (!path || !base) {
        errno = EINVAL;
        return NULL;
    }

    StringBuffer combined = {0};
    if (path[0] == '/') {
        if (buffer_append(&combined, path, strlen(path)) != 0) {
            free(combined.data);
            return NULL;
        }
    } else {
        if (buffer_append(&combined, base, strlen(base)) != 0 ||
            buffer_append(&combined, "/", 1) != 0 ||
            buffer_append(&combined, path, strlen(path)) != 0) {
            free(combined.data);
            return NULL;
        }
    }

    char **segments = NULL;
    size_t segment_count = 0;
    size_t segment_capacity = 0;
    char *cursor = combined.data;

    while (*cursor) {
        while (*cursor == '/') {
            cursor++;
        }
        if (!*cursor) {
            break;
        }

        char *start = cursor;
        while (*cursor && *cursor != '/') {
            cursor++;
        }
        if (*cursor) {
            *cursor++ = '\0';
        }

        if (strcmp(start, ".") == 0 || start[0] == '\0') {
            continue;
        }
        if (strcmp(start, "..") == 0) {
            if (segment_count > 0) {
                segment_count--;
            }
            continue;
        }

        if (segment_count == segment_capacity) {
            size_t new_capacity = segment_capacity ? segment_capacity * 2 : 16;
            char **resized = realloc(segments, new_capacity * sizeof(*segments));
            if (!resized) {
                free(segments);
                free(combined.data);
                return NULL;
            }
            segments = resized;
            segment_capacity = new_capacity;
        }
        segments[segment_count++] = start;
    }

    StringBuffer result = {0};
    if (buffer_append(&result, "/", 1) != 0) {
        free(segments);
        free(combined.data);
        return NULL;
    }

    for (size_t i = 0; i < segment_count; i++) {
        if (i && buffer_append(&result, "/", 1) != 0) {
            free(segments);
            free(combined.data);
            free(result.data);
            return NULL;
        }
        if (buffer_append(&result, segments[i], strlen(segments[i])) != 0) {
            free(segments);
            free(combined.data);
            free(result.data);
            return NULL;
        }
    }

    free(segments);
    free(combined.data);
    return buffer_take_string(&result);
}

static char *get_current_directory(void)
{
    size_t capacity = 256;
    for (;;) {
        char *directory = malloc(capacity);
        if (!directory) {
            return NULL;
        }
        if (getcwd(directory, capacity)) {
            return directory;
        }
        free(directory);
        if (errno != ERANGE || capacity > (size_t)-1 / 2) {
            return NULL;
        }
        capacity *= 2;
    }
}

static char *path_basename_copy(const char *path)
{
    size_t length = strlen(path);
    while (length > 0 && path[length - 1] == '/') {
        length--;
    }
    size_t start = length;
    while (start > 0 && path[start - 1] != '/') {
        start--;
    }

    char *name = malloc(length - start + 1);
    if (!name) {
        return NULL;
    }
    memcpy(name, path + start, length - start);
    name[length - start] = '\0';
    return name;
}

static char *join_paths(const char *first, const char *second)
{
    StringBuffer result = {0};
    if (buffer_append(&result, first, strlen(first)) != 0) {
        free(result.data);
        return NULL;
    }
    if (result.length > 0 && result.data[result.length - 1] != '/') {
        if (buffer_append(&result, "/", 1) != 0) {
            free(result.data);
            return NULL;
        }
    }
    if (buffer_append(&result, second, strlen(second)) != 0) {
        free(result.data);
        return NULL;
    }
    return buffer_take_string(&result);
}

static int write_all(int descriptor, const char *data, size_t length)
{
    while (length > 0) {
        ssize_t written = write(descriptor, data, length);
        if (written < 0) {
            if (errno == EINTR) {
                continue;
            }
            return -1;
        }
        data += written;
        length -= (size_t)written;
    }
    return 0;
}

static char *read_file(const char *path)
{
    int descriptor = open(path, O_RDONLY);
    if (descriptor < 0) {
        return NULL;
    }

    StringBuffer contents = {0};
    char chunk[8192];
    for (;;) {
        ssize_t count = read(descriptor, chunk, sizeof(chunk));
        if (count == 0) {
            break;
        }
        if (count < 0) {
            if (errno == EINTR) {
                continue;
            }
            close(descriptor);
            free(contents.data);
            return NULL;
        }
        if (buffer_append(&contents, chunk, (size_t)count) != 0) {
            close(descriptor);
            free(contents.data);
            return NULL;
        }
    }

    close(descriptor);
    return buffer_take_string(&contents);
}

static char *trimmed_copy(const StringBuffer *buffer)
{
    if (!buffer->data) {
        return duplicate_string("");
    }

    size_t start = 0;
    size_t end = buffer->length;
    while (start < end &&
           (buffer->data[start] == ' ' || buffer->data[start] == '\t' ||
            buffer->data[start] == '\n' || buffer->data[start] == '\r' ||
            buffer->data[start] == '\f' || buffer->data[start] == '\v')) {
        start++;
    }
    while (end > start &&
           (buffer->data[end - 1] == ' ' || buffer->data[end - 1] == '\t' ||
            buffer->data[end - 1] == '\n' || buffer->data[end - 1] == '\r' ||
            buffer->data[end - 1] == '\f' || buffer->data[end - 1] == '\v')) {
        end--;
    }

    char *copy = malloc(end - start + 1);
    if (!copy) {
        return NULL;
    }
    memcpy(copy, buffer->data + start, end - start);
    copy[end - start] = '\0';
    return copy;
}

static int set_cloexec(int descriptor)
{
    int flags = fcntl(descriptor, F_GETFD);
    return flags < 0 ? -1 : fcntl(descriptor, F_SETFD, flags | FD_CLOEXEC);
}

static int run_formatter(const char *command, int direct_formatter,
                         const char *repo_root, const char *output_path,
                         StringBuffer *stdout_buffer,
                         StringBuffer *stderr_buffer,
                         int *exit_status, int *exec_error)
{
    int stdout_pipe[2] = {-1, -1};
    int stderr_pipe[2] = {-1, -1};
    int exec_pipe[2] = {-1, -1};

    if (pipe(stdout_pipe) != 0 || pipe(stderr_pipe) != 0 || pipe(exec_pipe) != 0) {
        int saved_errno = errno;
        if (stdout_pipe[0] >= 0) {
            close(stdout_pipe[0]);
            close(stdout_pipe[1]);
        }
        if (stderr_pipe[0] >= 0) {
            close(stderr_pipe[0]);
            close(stderr_pipe[1]);
        }
        if (exec_pipe[0] >= 0) {
            close(exec_pipe[0]);
            close(exec_pipe[1]);
        }
        *exec_error = saved_errno;
        return -1;
    }

    if (set_cloexec(exec_pipe[1]) != 0) {
        int saved_errno = errno;
        close(stdout_pipe[0]);
        close(stdout_pipe[1]);
        close(stderr_pipe[0]);
        close(stderr_pipe[1]);
        close(exec_pipe[0]);
        close(exec_pipe[1]);
        *exec_error = saved_errno;
        return -1;
    }

    pid_t child = fork();
    if (child < 0) {
        int saved_errno = errno;
        close(stdout_pipe[0]);
        close(stdout_pipe[1]);
        close(stderr_pipe[0]);
        close(stderr_pipe[1]);
        close(exec_pipe[0]);
        close(exec_pipe[1]);
        *exec_error = saved_errno;
        return -1;
    }

    if (child == 0) {
        close(stdout_pipe[0]);
        close(stderr_pipe[0]);
        close(exec_pipe[0]);

        if (dup2(stdout_pipe[1], STDOUT_FILENO) < 0 ||
            dup2(stderr_pipe[1], STDERR_FILENO) < 0 ||
            chdir(repo_root) != 0) {
            int child_errno = errno;
            (void)write(exec_pipe[1], &child_errno, sizeof(child_errno));
            _exit(127);
        }

        close(stdout_pipe[1]);
        close(stderr_pipe[1]);

        char *direct_arguments[] = {
            (char *)command,
            "--write",
            (char *)output_path,
            NULL
        };
        char *pnpm_arguments[] = {
            (char *)"pnpm",
            (char *)"exec",
            (char *)"oxfmt",
            (char *)"--write",
            (char *)output_path,
            NULL
        };

        if (direct_formatter) {
            execv(command, direct_arguments);
        } else {
            execvp("pnpm", pnpm_arguments);
        }

        int child_errno = errno;
        (void)write(exec_pipe[1], &child_errno, sizeof(child_errno));
        _exit(127);
    }

    close(stdout_pipe[1]);
    close(stderr_pipe[1]);
    close(exec_pipe[1]);

    int stdout_open = 1;
    int stderr_open = 1;
    int exec_open = 1;

    while (stdout_open || stderr_open || exec_open) {
        struct pollfd descriptors[3];
        nfds_t count = 0;
        int stdout_index = -1;
        int stderr_index = -1;
        int exec_index = -1;

        if (stdout_open) {
            stdout_index = (int)count;
            descriptors[count++] = (struct pollfd){stdout_pipe[0], POLLIN | POLLHUP, 0};
        }
        if (stderr_open) {
            stderr_index = (int)count;
            descriptors[count++] = (struct pollfd){stderr_pipe[0], POLLIN | POLLHUP, 0};
        }
        if (exec_open) {
            exec_index = (int)count;
            descriptors[count++] = (struct pollfd){exec_pipe[0], POLLIN | POLLHUP, 0};
        }

        int poll_result;
        do {
            poll_result = poll(descriptors, count, -1);
        } while (poll_result < 0 && errno == EINTR);

        if (poll_result < 0) {
            int saved_errno = errno;
            close(stdout_pipe[0]);
            close(stderr_pipe[0]);
            close(exec_pipe[0]);
            while (waitpid(child, NULL, 0) < 0 && errno == EINTR) {
            }
            *exec_error = saved_errno;
            return -1;
        }

        int *fds[] = {&stdout_pipe[0], &stderr_pipe[0], &exec_pipe[0]};
        int *open_flags[] = {&stdout_open, &stderr_open, &exec_open};
        int indexes[] = {stdout_index, stderr_index, exec_index};
        StringBuffer *buffers[] = {stdout_buffer, stderr_buffer, NULL};

        for (int i = 0; i < 3; i++) {
            if (indexes[i] < 0) {
                continue;
            }

            short events = descriptors[indexes[i]].revents;
            if (!(events & (POLLIN | POLLHUP | POLLERR))) {
                continue;
            }

            if (i == 2) {
                int child_errno = 0;
                ssize_t received;
                do {
                    received = read(*fds[i], &child_errno, sizeof(child_errno));
                } while (received < 0 && errno == EINTR);

                if (received == (ssize_t)sizeof(child_errno)) {
                    *exec_error = child_errno;
                }
                if (received == 0 || received == (ssize_t)sizeof(child_errno) ||
                    (received < 0 && errno != EAGAIN && errno != EWOULDBLOCK)) {
                    close(*fds[i]);
                    *open_flags[i] = 0;
                }
                continue;
            }

            char chunk[4096];
            ssize_t received;
            do {
                received = read(*fds[i], chunk, sizeof(chunk));
            } while (received < 0 && errno == EINTR);

            if (received > 0) {
                if (buffer_append(buffers[i], chunk, (size_t)received) != 0) {
                    close(stdout_pipe[0]);
                    close(stderr_pipe[0]);
                    close(exec_pipe[0]);
                    while (waitpid(child, NULL, 0) < 0 && errno == EINTR) {
                    }
                    *exec_error = ENOMEM;
                    return -1;
                }
            } else if (received == 0 || (received < 0 && errno != EAGAIN && errno != EWOULDBLOCK)) {
                close(*fds[i]);
                *open_flags[i] = 0;
            }
        }
    }

    int status;
    while (waitpid(child, &status, 0) < 0) {
        if (errno != EINTR) {
            *exec_error = errno;
            return -1;
        }
    }

    if (WIFEXITED(status)) {
        *exit_status = WEXITSTATUS(status);
    } else if (WIFSIGNALED(status)) {
        *exit_status = 128 + WTERMSIG(status);
    } else {
        *exit_status = 1;
    }
    return 0;
}

/*
 * Windows requires a shell to launch package-manager shim scripts reliably.
 *
 * This C implementation uses POSIX process APIs. The error_message, when
 * supplied, receives an allocated error string on failure; the returned
 * formatted source is allocated and must be freed by the caller.
 */
char *formatGeneratedModule(const char *source, const char *repoRoot,
                            const char *outputPath, const char *errorLabel,
                            char **error_message)
{
    if (error_message) {
        *error_message = NULL;
    }

    if (!source || !repoRoot || !outputPath || !errorLabel) {
        set_error(error_message, "invalid argument");
        return NULL;
    }

    char *cwd = get_current_directory();
    if (!cwd) {
        set_error(error_message, "failed to resolve current directory: %s",
                  strerror(errno));
        return NULL;
    }

    char *resolved_repo_root = normalize_path(repoRoot, cwd);
    free(cwd);
    if (!resolved_repo_root) {
        set_error(error_message, "failed to resolve repository path: %s",
                  strerror(errno));
        return NULL;
    }

    char *resolved_output_path = normalize_path(outputPath, resolved_repo_root);
    if (!resolved_output_path) {
        set_error(error_message, "failed to resolve output path: %s",
                  strerror(errno));
        free(resolved_repo_root);
        return NULL;
    }

    char *formatter_path = join_paths(resolved_repo_root,
                                      "node_modules/.bin/oxfmt");
    if (!formatter_path) {
        set_error(error_message, "out of memory");
        free(resolved_repo_root);
        free(resolved_output_path);
        return NULL;
    }

    int use_direct_formatter = access(formatter_path, F_OK) == 0;
    const char *command = use_direct_formatter ? formatter_path : "pnpm";

    const char *temporary_root = getenv("TMPDIR");
    if (!temporary_root || temporary_root[0] == '\0') {
        temporary_root = "/tmp";
    }
    char *temporary_template = join_paths(temporary_root,
                                          "openclaw-generated-format-XXXXXX");
    if (!temporary_template) {
        set_error(error_message, "out of memory");
        free(formatter_path);
        free(resolved_repo_root);
        free(resolved_output_path);
        return NULL;
    }

    char *temporary_directory = mkdtemp(temporary_template);
    if (!temporary_directory) {
        set_error(error_message, "failed to create temporary directory: %s",
                  strerror(errno));
        free(temporary_template);
        free(formatter_path);
        free(resolved_repo_root);
        free(resolved_output_path);
        return NULL;
    }

    char *basename = path_basename_copy(resolved_output_path);
    char *temporary_output_path = basename
        ? join_paths(temporary_directory, basename)
        : NULL;
    free(basename);

    char *result = NULL;
    int output_descriptor = -1;

    if (!temporary_output_path) {
        set_error(error_message, "out of memory");
        goto cleanup;
    }

    output_descriptor = open(temporary_output_path,
                             O_WRONLY | O_CREAT | O_TRUNC, 0600);
    if (output_descriptor < 0) {
        set_error(error_message, "failed to write temporary output: %s",
                  strerror(errno));
        goto cleanup;
    }

    if (write_all(output_descriptor, source, strlen(source)) != 0) {
        set_error(error_message, "failed to write temporary output: %s",
                  strerror(errno));
        close(output_descriptor);
        output_descriptor = -1;
        goto cleanup;
    }

    if (close(output_descriptor) != 0) {
        output_descriptor = -1;
        set_error(error_message, "failed to write temporary output: %s",
                  strerror(errno));
        goto cleanup;
    }
    output_descriptor = -1;

    StringBuffer stdout_buffer = {0};
    StringBuffer stderr_buffer = {0};
    int exit_status = 0;
    int exec_error = 0;

    if (run_formatter(command, use_direct_formatter, resolved_repo_root,
                      temporary_output_path, &stdout_buffer, &stderr_buffer,
                      &exit_status, &exec_error) != 0) {
        set_error(error_message, "failed to run formatter: %s",
                  strerror(exec_error ? exec_error : EIO));
        free(stdout_buffer.data);
        free(stderr_buffer.data);
        goto cleanup;
    }

    if (exit_status != 0) {
        char *stderr_text = trimmed_copy(&stderr_buffer);
        char *stdout_text = trimmed_copy(&stdout_buffer);
        const char *details = NULL;
        char fallback[256];

        if (stderr_text && stderr_text[0] != '\0') {
            details = stderr_text;
        } else if (stdout_text && stdout_text[0] != '\0') {
            details = stdout_text;
        } else if (exec_error) {
            snprintf(fallback, sizeof(fallback), "%s", strerror(exec_error));
            details = fallback;
        } else {
            details = "unknown formatter failure";
        }

        set_error(error_message, "failed to format generated %s: %s",
                  errorLabel, details);
        free(stderr_text);
        free(stdout_text);
        free(stdout_buffer.data);
        free(stderr_buffer.data);
        goto cleanup;
    }

    free(stdout_buffer.data);
    free(stderr_buffer.data);

    result = read_file(temporary_output_path);
    if (!result) {
        set_error(error_message, "failed to read formatted output: %s",
                  strerror(errno));
    }

cleanup:
    if (output_descriptor >= 0) {
        close(output_descriptor);
    }
    if (temporary_output_path) {
        unlink(temporary_output_path);
    }
    rmdir(temporary_directory);
    free(temporary_output_path);
    free(temporary_template);
    free(formatter_path);
    free(resolved_repo_root);
    free(resolved_output_path);
    return result;
}
