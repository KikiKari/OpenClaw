// abstraction-provenance: {"artifact_sha256": "9805dcd89318ab8627236be1d449a08b761072dcb15695bf018a84b90285df9b", "source_sha256": "3e3cdceba2daa893e260551c8c5f09937f94be1153307185c7fc7c24c0896750", "target_language": "c"}
// quick_validate.py — portiert nach c
// Quelle: python, OpenClaw@gateway1:skills/skill-creator/scripts/quick_validate.py
// auch in: OpenClaw@gateway2:skills/skill-creator/scripts/quick_validate.py
// Erzeugt: 2026-11-29 durch ABSTRACTIONS_MANAGER.py

#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <ctype.h>
#include <sys/stat.h>

#define MAX_SKILL_NAME_LENGTH 64
#define MAX_LINE_LENGTH 2048
#define MAX_PATH_LENGTH 1024

typedef struct {
    int valid;
    char message[1024];
} ValidationResult;

typedef struct {
    char name[128];
    char description[1025];
} FrontMatter;

int file_exists(const char *path) {
    struct stat buffer;
    return stat(path, &buffer) == 0;
}

char* read_file(const char *path) {
    FILE *file = fopen(path, "r");
    if (!file) return NULL;

    fseek(file, 0, SEEK_END);
    long length = ftell(file);
    fseek(file, 0, SEEK_SET);

    char *content = (char*)malloc(length + 1);
    if (content) {
        fread(content, 1, length, file);
        content[length] = '\0';
    }
    fclose(file);
    return content;
}

char* extract_frontmatter(const char *content) {
    if (!content || strlen(content) == 0 || strncmp(content, "---", 3) != 0) {
        return NULL;
    }

    const char *start = content + 3;
    const char *end = strstr(start, "\n---");
    if (!end) return NULL;

    int len = end - start;
    char *frontmatter = (char*)malloc(len + 1);
    if (frontmatter) {
        strncpy(frontmatter, start, len);
        frontmatter[len] = '\0';
        // Remove leading newline if present
        if (frontmatter[0] == '\n') {
            memmove(frontmatter, frontmatter + 1, len);
            frontmatter[len - 1] = '\0';
        }
    }
    return frontmatter;
}

int parse_simple_frontmatter(const char *frontmatter_text, FrontMatter *fm) {
    char line[MAX_LINE_LENGTH];
    char *text_copy = strdup(frontmatter_text);
    char *saveptr = NULL;
    char *current_key = NULL;

    char *lines[256];
    int line_count = 0;
    char *line_ptr = strtok_r(text_copy, "\n", &saveptr);
    while (line_ptr && line_count < 255) {
        lines[line_count++] = line_ptr;
        line_ptr = strtok_r(NULL, "\n", &saveptr);
    }

    for (int i = 0; i < line_count; i++) {
        strcpy(line, lines[i]);
        char *stripped = line;
        // Trim leading whitespace
        while (isspace(*stripped)) stripped++;
        // Trim trailing whitespace
        char *end = stripped + strlen(stripped) - 1;
        while (end > stripped && isspace(*end)) end--;
        *(end + 1) = '\0';

        if (strlen(stripped) == 0 || stripped[0] == '#') {
            continue;
        }

        int is_indented = (lines[i][0] == ' ' || lines[i][0] == '\t');
        if (is_indented) {
            if (!current_key) {
                free(text_copy);
                return 0;
            }
            // Handle multiline value
            char *value_ptr = NULL;
            if (strcmp(current_key, "name") == 0) {
                value_ptr = fm->name;
            } else if (strcmp(current_key, "description") == 0) {
                value_ptr = fm->description;
            }
            if (value_ptr) {
                int len = strlen(value_ptr);
                if (len + strlen(stripped) + 2 < (current_key[0] == 'd' ? 1025 : 128)) {
                    value_ptr[len] = '\n';
                    strcpy(value_ptr + len + 1, stripped);
                }
            }
            continue;
        }

        char *colon = strchr(stripped, ':');
        if (!colon) {
            free(text_copy);
            return 0;
        }

        *colon = '\0';
        char *key = stripped;
        char *value = colon + 1;

        // Trim key
        end = key + strlen(key) - 1;
        while (end > key && isspace(*end)) end--;
        *(end + 1) = '\0';
        while (isspace(*key)) key++;

        if (strlen(key) == 0) {
            free(text_copy);
            return 0;
        }

        // Trim value
        while (isspace(*value)) value++;
        end = value + strlen(value) - 1;
        while (end > value && isspace(*end)) end--;
        *(end + 1) = '\0';

        // Remove quotes if present
        if ((value[0] == '"' && value[strlen(value)-1] == '"') ||
            (value[0] == '\'' && value[strlen(value)-1] == '\'')) {
            value[strlen(value)-1] = '\0';
            value++;
        }

        if (strcmp(key, "name") == 0) {
            strcpy(fm->name, value);
            current_key = "name";
        } else if (strcmp(key, "description") == 0) {
            strcpy(fm->description, value);
            current_key = "description";
        } else {
            // We don't need to store other keys for validation
            current_key = NULL;
        }
    }

    free(text_copy);
    return 1;
}

int validate_skill(const char *skill_path) {
    char skill_md_path[MAX_PATH_LENGTH];
    snprintf(skill_md_path, sizeof(skill_md_path), "%s/SKILL.md", skill_path);

    if (!file_exists(skill_md_path)) {
        printf("SKILL.md not found\n");
        return 0;
    }

    char *content = read_file(skill_md_path);
    if (!content) {
        printf("Could not read SKILL.md\n");
        return 0;
    }

    char *frontmatter_text = extract_frontmatter(content);
    if (!frontmatter_text) {
        free(content);
        printf("Invalid frontmatter format\n");
        return 0;
    }

    FrontMatter fm = {0};
    if (!parse_simple_frontmatter(frontmatter_text, &fm)) {
        free(frontmatter_text);
        free(content);
        printf("Invalid YAML in frontmatter: unsupported syntax without PyYAML installed\n");
        return 0;
    }

    // Check for required fields
    if (strlen(fm.name) == 0) {
        free(frontmatter_text);
        free(content);
        printf("Missing 'name' in frontmatter\n");
        return 0;
    }

    if (strlen(fm.description) == 0) {
        free(frontmatter_text);
        free(content);
        printf("Missing 'description' in frontmatter\n");
        return 0;
    }

    // Validate name
    char *name = fm.name;
    int name_len = strlen(name);
    if (name_len > MAX_SKILL_NAME_LENGTH) {
        free(frontmatter_text);
        free(content);
        printf("Name is too long (%d characters). Maximum is %d characters.\n", name_len, MAX_SKILL_NAME_LENGTH);
        return 0;
    }

    // Check hyphen-case format
    int valid_name = 1;
    for (int i = 0; i < name_len; i++) {
        char c = name[i];
        if (!(islower(c) || isdigit(c) || c == '-')) {
            valid_name = 0;
            break;
        }
    }

    if (!valid_name || name[0] == '-' || name[name_len-1] == '-' || strstr(name, "--")) {
        free(frontmatter_text);
        free(content);
        if (!valid_name) {
            printf("Name '%s' should be hyphen-case (lowercase letters, digits, and hyphens only)\n", name);
        } else {
            printf("Name '%s' cannot start/end with hyphen or contain consecutive hyphens\n", name);
        }
        return 0;
    }

    // Validate description
    char *description = fm.description;
    int desc_len = strlen(description);
    if (desc_len > 1024) {
        free(frontmatter_text);
        free(content);
        printf("Description is too long (%d characters). Maximum is 1024 characters.\n", desc_len);
        return 0;
    }

    if (strchr(description, '<') || strchr(description, '>')) {
        free(frontmatter_text);
        free(content);
        printf("Description cannot contain angle brackets (< or >)\n");
        return 0;
    }

    // All checks passed
    free(frontmatter_text);
    free(content);
    printf("Skill is valid!\n");
    return 1;
}

int main(int argc, char *argv[]) {
    if (argc != 2) {
        printf("Usage: %s <skill_directory>\n", argv[0]);
        return 1;
    }

    int result = validate_skill(argv[1]);
    return result == 0 ? 1 : 0;
}
