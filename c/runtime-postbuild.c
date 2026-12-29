// abstraction-provenance: {"artifact_sha256": "d1ac5e90d6f932df8629ca72be08b323a4e6bd60c6085a1421b8337ce768a983", "source_sha256": "fd0e09df4d2dcc4aafd9784f264f0b9e5a046c02335886978c614026a9f3648c", "target_language": "c"}
// runtime-postbuild.mjs — portiert nach c
// Quelle: javascript, workspace@local:skills/github-clones/openclaw/scripts/runtime-postbuild.mjs
// Erzeugt: 2026-12-28 durch ABSTRACTIONS_MANAGER.py

#define _POSIX_C_SOURCE 200809L

#include <dirent.h>
#include <errno.h>
#include <limits.h>
#include <stdbool.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/stat.h>
#include <unistd.h>

typedef struct {
  const char *src;
  const char *dest;
} StaticExtensionAsset;

typedef struct {
  char *name;
  bool is_file;
} DirEntryInfo;

typedef struct {
  bool (*exists_sync)(const char *path, void *ctx);
  int (*mkdir_sync)(const char *path, bool recursive, void *ctx);
  int (*copy_file_sync)(const char *src, const char *dest, void *ctx);
  int (*readdir_sync)(const char *dir_path, DirEntryInfo **out_entries, size_t *out_count, void *ctx);
  void (*free_entries)(DirEntryInfo *entries, size_t count, void *ctx);
  void *ctx;
} FsInterface;

typedef void (*WarnFn)(const char *message, void *ctx);

typedef struct {
  const char *root_dir;
  const StaticExtensionAsset *assets;
  size_t asset_count;
  const FsInterface *fs;
  WarnFn warn;
  void *warn_ctx;
} RuntimePostBuildParams;

/* Imported sibling module hooks */
extern void copy_plugin_sdk_root_alias(const RuntimePostBuildParams *params);
extern void copy_bundled_plugin_metadata(const RuntimePostBuildParams *params);
extern void write_official_channel_catalog(const RuntimePostBuildParams *params);
extern void stage_bundled_plugin_runtime_deps(const RuntimePostBuildParams *params);
extern void stage_bundled_plugin_runtime(const RuntimePostBuildParams *params);
extern void write_text_file_if_changed(const char *path, const char *content);

/**
 * Copy static (non-transpiled) runtime assets that are referenced by their
 * source-relative path inside bundled extension code.
 *
 * Each entry: { src: repo-root-relative source, dest: dist-relative dest }
 */
const StaticExtensionAsset STATIC_EXTENSION_ASSETS[] = {
  /* acpx MCP proxy — co-deployed alongside the acpx index bundle so that
   * `path.resolve(dirname(import.meta.url), "mcp-proxy.mjs")` resolves correctly
   * at runtime from the built ACPX extension directory. */
  {
    "extensions/acpx/src/runtime-internals/mcp-proxy.mjs",
    "dist/extensions/acpx/mcp-proxy.mjs",
  },
  /* diffs viewer runtime bundle — co-deployed inside the plugin package so the
   * built bundle can resolve `./assets/viewer-runtime.js` from dist. */
  {
    "extensions/diffs/assets/viewer-runtime.js",
    "dist/extensions/diffs/assets/viewer-runtime.js",
  },
};

const size_t STATIC_EXTENSION_ASSET_COUNT =
  sizeof(STATIC_EXTENSION_ASSETS) / sizeof(STATIC_EXTENSION_ASSETS[0]);

static char *dup_string(const char *s) {
  if (!s) {
    return NULL;
  }
  size_t len = strlen(s);
  char *copy = (char *)malloc(len + 1);
  if (!copy) {
    return NULL;
  }
  memcpy(copy, s, len + 1);
  return copy;
}

static char *path_join(const char *a, const char *b) {
  if (!a || a[0] == '\0') {
    return dup_string(b ? b : "");
  }
  if (!b || b[0] == '\0') {
    return dup_string(a);
  }
  size_t len_a = strlen(a);
  size_t len_b = strlen(b);
  while (len_a > 1 && a[len_a - 1] == '/') {
    len_a--;
  }
  bool need_slash = (len_a > 0 && a[len_a - 1] != '/' && b[0] != '/');
  size_t total = len_a + (need_slash ? 1 : 0) + len_b;
  char *out = (char *)malloc(total + 1);
  if (!out) {
    return NULL;
  }
  memcpy(out, a, len_a);
  size_t pos = len_a;
  if (need_slash) {
    out[pos++] = '/';
  }
  memcpy(out + pos, b, len_b);
  out[pos + len_b] = '\0';
  return out;
}

static char *path_dirname(const char *p) {
  if (!p || p[0] == '\0') {
    return dup_string(".");
  }
  size_t len = strlen(p);
  while (len > 1 && p[len - 1] == '/') {
    len--;
  }
  size_t slash = len;
  while (slash > 0 && p[slash - 1] != '/') {
    slash--;
  }
  if (slash == 0) {
    return dup_string(".");
  }
  while (slash > 1 && p[slash - 1] == '/') {
    slash--;
  }
  char *out = (char *)malloc(slash + 1);
  if (!out) {
    return NULL;
  }
  memcpy(out, p, slash);
  out[slash] = '\0';
  return out;
}

static char *resolve_default_root(void) {
  char *file_dir = path_dirname(__FILE__);
  if (!file_dir) {
    return dup_string("..");
  }
  char *parent = path_join(file_dir, "..");
  free(file_dir);
  if (!parent) {
    return dup_string("..");
  }
  char resolved[PATH_MAX];
  if (realpath(parent, resolved) != NULL) {
    free(parent);
    return dup_string(resolved);
  }
  return parent;
}

static void default_warn(const char *message, void *ctx) {
  (void)ctx;
  fprintf(stderr, "%s\n", message ? message : "");
}

static bool default_exists_sync(const char *path, void *ctx) {
  (void)ctx;
  struct stat st;
  return (path != NULL && stat(path, &st) == 0);
}

static int default_mkdir_sync(const char *path, bool recursive, void *ctx) {
  (void)ctx;
  if (!path || path[0] == '\0') {
    errno = EINVAL;
    return -1;
  }
  if (!recursive) {
    if (mkdir(path, 0755) == 0 || errno == EEXIST) {
      return 0;
    }
    return -1;
  }
  char *buf = dup_string(path);
  if (!buf) {
    return -1;
  }
  size_t len = strlen(buf);
  for (size_t i = 1; i <= len; i++) {
    if (buf[i] == '/' || buf[i] == '\0') {
      char saved = buf[i];
      buf[i] = '\0';
      if (buf[0] != '\0' && mkdir(buf, 0755) != 0 && errno != EEXIST) {
        free(buf);
        return -1;
      }
      buf[i] = saved;
    }
  }
  free(buf);
  return 0;
}

static int default_copy_file_sync(const char *src, const char *dest, void *ctx) {
  (void)ctx;
  FILE *in = fopen(src, "rb");
  if (!in) {
    return -1;
  }
  FILE *out = fopen(dest, "wb");
  if (!out) {
    fclose(in);
    return -1;
  }
  unsigned char buffer[8192];
  size_t nread;
  while ((nread = fread(buffer, 1, sizeof(buffer), in)) > 0) {
    if (fwrite(buffer, 1, nread, out) != nread) {
      fclose(in);
      fclose(out);
      return -1;
    }
  }
  int status = ferror(in) ? -1 : 0;
  if (fclose(out) != 0) {
    status = -1;
  }
  fclose(in);
  return status;
}

static void default_free_entries(DirEntryInfo *entries, size_t count, void *ctx) {
  (void)ctx;
  if (!entries) {
    return;
  }
  for (size_t i = 0; i < count; i++) {
    free(entries[i].name);
  }
  free(entries);
}

static int default_readdir_sync(
  const char *dir_path,
  DirEntryInfo **out_entries,
  size_t *out_count,
  void *ctx
) {
  (void)ctx;
  *out_entries = NULL;
  *out_count = 0;

  DIR *dir = opendir(dir_path);
  if (!dir) {
    return -1;
  }

  DirEntryInfo *list = NULL;
  size_t count = 0;
  size_t cap = 0;
  struct dirent *ent;

  while ((ent = readdir(dir)) != NULL) {
    if (strcmp(ent->d_name, ".") == 0 || strcmp(ent->d_name, "..") == 0) {
      continue;
    }
    bool is_file = false;
#ifdef DT_REG
    if (ent->d_type == DT_REG) {
      is_file = true;
    } else if (ent->d_type == DT_UNKNOWN) {
      char *full = path_join(dir_path, ent->d_name);
      if (full) {
        struct stat st;
        if (stat(full, &st) == 0 && S_ISREG(st.st_mode)) {
          is_file = true;
        }
        free(full);
      }
    }
#else
    char *full = path_join(dir_path, ent->d_name);
    if (full) {
      struct stat st;
      if (stat(full, &st) == 0 && S_ISREG(st.st_mode)) {
        is_file = true;
      }
      free(full);
    }
#endif
    if (count == cap) {
      size_t new_cap = cap == 0 ? 16 : cap * 2;
      DirEntryInfo *grown = (DirEntryInfo *)realloc(list, new_cap * sizeof(DirEntryInfo));
      if (!grown) {
        default_free_entries(list, count, NULL);
        closedir(dir);
        return -1;
      }
      list = grown;
      cap = new_cap;
    }
    list[count].name = dup_string(ent->d_name);
    list[count].is_file = is_file;
    if (!list[count].name) {
      default_free_entries(list, count, NULL);
      closedir(dir);
      return -1;
    }
    count++;
  }

  closedir(dir);
  *out_entries = list;
  *out_count = count;
  return 0;
}

static const FsInterface DEFAULT_FS = {
  .exists_sync = default_exists_sync,
  .mkdir_sync = default_mkdir_sync,
  .copy_file_sync = default_copy_file_sync,
  .readdir_sync = default_readdir_sync,
  .free_entries = default_free_entries,
  .ctx = NULL,
};

static bool is_hash_char(char c) {
  return (c >= 'A' && c <= 'Z') ||
         (c >= 'a' && c <= 'z') ||
         (c >= '0' && c <= '9') ||
         c == '_' || c == '-';
}

static bool has_suffix(const char *s, size_t len, const char *suffix) {
  size_t slen = strlen(suffix);
  return len > slen && memcmp(s + len - slen, suffix, slen) == 0;
}

/* Matches /^(?<base>.+\.(?:runtime|contract))-[A-Za-z0-9_-]+\.js$/ */
static bool match_root_runtime_alias(const char *name, char **out_base) {
  *out_base = NULL;
  if (!name) {
    return false;
  }
  size_t len = strlen(name);
  if (len <= 3 || memcmp(name + len - 3, ".js", 3) != 0) {
    return false;
  }
  size_t suffix_end = len - 3;
  for (size_t dash = suffix_end; dash > 0; dash--) {
    size_t idx = dash - 1;
    char c = name[idx];
    if (!is_hash_char(c)) {
      break;
    }
    if (c == '-' && idx < suffix_end - 1) {
      if (has_suffix(name, idx, ".runtime") || has_suffix(name, idx, ".contract")) {
        char *base = (char *)malloc(idx + 1);
        if (!base) {
          return false;
        }
        memcpy(base, name, idx);
        base[idx] = '\0';
        *out_base = base;
        return true;
      }
    }
  }
  return false;
}

static int compare_locale_strings(const void *a, const void *b) {
  const char *left = *(const char *const *)a;
  const char *right = *(const char *const *)b;
  return strcoll(left, right);
}

static void free_string_list(char **list, size_t count) {
  if (!list) {
    return;
  }
  for (size_t i = 0; i < count; i++) {
    free(list[i]);
  }
  free(list);
}

char **list_static_extension_asset_outputs(
  const RuntimePostBuildParams *params,
  size_t *out_count
) {
  const StaticExtensionAsset *assets =
    (params && params->assets) ? params->assets : STATIC_EXTENSION_ASSETS;
  size_t count =
    (params && params->assets) ? params->asset_count : STATIC_EXTENSION_ASSET_COUNT;

  if (out_count) {
    *out_count = 0;
  }
  if (count == 0) {
    return NULL;
  }

  char **outputs = (char **)calloc(count, sizeof(char *));
  if (!outputs) {
    return NULL;
  }
  for (size_t i = 0; i < count; i++) {
    outputs[i] = dup_string(assets[i].dest);
    if (!outputs[i]) {
      free_string_list(outputs, i);
      return NULL;
    }
    for (char *p = outputs[i]; *p != '\0'; p++) {
      if (*p == '\\') {
        *p = '/';
      }
    }
  }

  qsort(outputs, count, sizeof(char *), compare_locale_strings);
  if (out_count) {
    *out_count = count;
  }
  return outputs;
}

void copy_static_extension_assets(const RuntimePostBuildParams *params) {
  char *allocated_root = NULL;
  const char *root_dir = (params && params->root_dir) ? params->root_dir : NULL;
  if (!root_dir) {
    allocated_root = resolve_default_root();
    root_dir = allocated_root;
  }
  const StaticExtensionAsset *assets =
    (params && params->assets) ? params->assets : STATIC_EXTENSION_ASSETS;
  size_t asset_count =
    (params && params->assets) ? params->asset_count : STATIC_EXTENSION_ASSET_COUNT;
  const FsInterface *fs_impl = (params && params->fs) ? params->fs : &DEFAULT_FS;
  WarnFn warn = (params && params->warn) ? params->warn : default_warn;
  void *warn_ctx = params ? params->warn_ctx : NULL;

  for (size_t i = 0; i < asset_count; i++) {
    const char *src = assets[i].src;
    const char *dest = assets[i].dest;
    char *src_path = path_join(root_dir, src);
    char *dest_path = path_join(root_dir, dest);
    if (src_path && dest_path) {
      if (fs_impl->exists_sync(src_path, fs_impl->ctx)) {
        char *dest_dir = path_dirname(dest_path);
        if (dest_dir) {
          fs_impl->mkdir_sync(dest_dir, true, fs_impl->ctx);
          free(dest_dir);
        }
        fs_impl->copy_file_sync(src_path, dest_path, fs_impl->ctx);
      } else {
        const char *prefix = "[runtime-postbuild] static asset not found, skipping: ";
        size_t msg_len = strlen(prefix) + strlen(src);
        char *msg = (char *)malloc(msg_len + 1);
        if (msg) {
          memcpy(msg, prefix, strlen(prefix));
          strcpy(msg + strlen(prefix), src);
          warn(msg, warn_ctx);
          free(msg);
        }
      }
    }
    free(src_path);
    free(dest_path);
  }

  free(allocated_root);
}

void write_stable_root_runtime_aliases(const RuntimePostBuildParams *params) {
  char *allocated_root = NULL;
  const char *root_dir = (params && params->root_dir) ? params->root_dir : NULL;
  if (!root_dir) {
    allocated_root = resolve_default_root();
    root_dir = allocated_root;
  }
  const FsInterface *fs_impl = (params && params->fs) ? params->fs : &DEFAULT_FS;
  char *dist_dir = path_join(root_dir, "dist");
  if (!dist_dir) {
    free(allocated_root);
    return;
  }

  DirEntryInfo *entries = NULL;
  size_t count = 0;
  if (fs_impl->readdir_sync(dist_dir, &entries, &count, fs_impl->ctx) != 0) {
    free(dist_dir);
    free(allocated_root);
    return;
  }

  for (size_t i = 0; i < count; i++) {
    if (!entries[i].is_file || !entries[i].name) {
      continue;
    }
    char *base = NULL;
    if (!match_root_runtime_alias(entries[i].name, &base)) {
      continue;
    }
    size_t alias_name_len = strlen(base) + 3;
    char *alias_name = (char *)malloc(alias_name_len + 1);
    if (alias_name) {
      snprintf(alias_name, alias_name_len + 1, "%s.js", base);
      char *alias_path = path_join(dist_dir, alias_name);
      if (alias_path) {
        size_t content_len = strlen("export * from \"./\";\n") + strlen(entries[i].name);
        char *content = (char *)malloc(content_len + 1);
        if (content) {
          snprintf(content, content_len + 1, "export * from \"./%s\";\n", entries[i].name);
          write_text_file_if_changed(alias_path, content);
          free(content);
        }
        free(alias_path);
      }
      free(alias_name);
    }
    free(base);
  }

  if (fs_impl->free_entries) {
    fs_impl->free_entries(entries, count, fs_impl->ctx);
  }
  free(dist_dir);
  free(allocated_root);
}

void run_runtime_post_build(const RuntimePostBuildParams *params) {
  copy_plugin_sdk_root_alias(params);
  copy_bundled_plugin_metadata(params);
  write_official_channel_catalog(params);
  stage_bundled_plugin_runtime_deps(params);
  stage_bundled_plugin_runtime(params);
  write_stable_root_runtime_aliases(params);
  copy_static_extension_assets(params);
}

int main(void) {
  run_runtime_post_build(NULL);
  return 0;
}
