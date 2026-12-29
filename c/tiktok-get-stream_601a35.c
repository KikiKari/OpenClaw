// abstraction-provenance: {"artifact_sha256": "f1d1f50e8e572da46630127c8a879234a0487131fd1dd1e4de85e73eabbb6998", "source_sha256": "601a359ab9844f73b89e1e955e7b86d167e2f656a69150775789ece8be93b965", "target_language": "c"}
// tiktok-get-stream.js — portiert nach c
// Quelle: javascript, workspace@local:skills/tiktok-live/scripts/tiktok-get-stream.js
// Erzeugt: 2026-12-29 durch ABSTRACTIONS_MANAGER.py

#include <ctype.h>
#include <errno.h>
#include <fcntl.h>
#include <math.h>
#include <signal.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/stat.h>
#include <sys/types.h>
#include <sys/wait.h>
#include <time.h>
#include <unistd.h>

#define MAX_CHECKER_OUTPUT (1024 * 1024)

static char *json_escape(const char *s) {
    size_t len = strlen(s);
    char *out = malloc(len * 6 + 1);
    if (!out) return NULL;

    char *p = out;
    for (const unsigned char *q = (const unsigned char *)s; *q; ++q) {
        switch (*q) {
            case '"':  *p++ = '\\'; *p++ = '"'; break;
            case '\\': *p++ = '\\'; *p++ = '\\'; break;
            case '\b': *p++ = '\\'; *p++ = 'b'; break;
            case '\f': *p++ = '\\'; *p++ = 'f'; break;
            case '\n': *p++ = '\\'; *p++ = 'n'; break;
            case '\r': *p++ = '\\'; *p++ = 'r'; break;
            case '\t': *p++ = '\\'; *p++ = 't'; break;
            default:
                if (*q < 0x20) {
                    sprintf(p, "\\u%04x", *q);
                    p += 6;
                } else {
                    *p++ = (char)*q;
                }
        }
    }
    *p = '\0';
    return out;
}

static void print_timestamp(char *buffer, size_t size) {
    time_t now = time(NULL);
    struct tm tm_now;
    gmtime_r(&now, &tm_now);
    strftime(buffer, size, "%Y-%m-%dT%H:%M:%SZ", &tm_now);
}

static char *executable_directory(const char *argv0) {
    char path[4096];
    ssize_t n = readlink("/proc/self/exe", path, sizeof(path) - 1);
    if (n >= 0) {
        path[n] = '\0';
    } else {
        if (strlen(argv0) >= sizeof(path)) return NULL;
        strcpy(path, argv0);
    }

    char *slash = strrchr(path, '/');
    if (!slash) {
        if (!getcwd(path, sizeof(path))) return NULL;
    } else if (slash == path) {
        slash[1] = '\0';
    } else {
        *slash = '\0';
    }
    return strdup(path);
}

static char *join_path(const char *directory, const char *filename) {
    size_t size = strlen(directory) + strlen(filename) + 2;
    char *path = malloc(size);
    if (path) snprintf(path, size, "%s/%s", directory, filename);
    return path;
}

static char *read_file_limited(const char *path, size_t limit) {
    FILE *f = fopen(path, "rb");
    if (!f) return strdup("");
    char *buffer = malloc(limit + 1);
    if (!buffer) {
        fclose(f);
        return NULL;
    }
    size_t n = fread(buffer, 1, limit + 1, f);
    fclose(f);
    if (n > limit) {
        free(buffer);
        return NULL;
    }
    buffer[n] = '\0';
    return buffer;
}

static int parse_is_live(const char *text) {
    if (!text || !*text) return -1;

    const char *start = strchr(text, '{');
    const char *end = strrchr(text, '}');
    if (!start || !end || end < start) return -1;

    const char *key = strstr(start, "\"isLive\"");
    if (!key || key > end) return 0;

    const char *colon = strchr(key, ':');
    if (!colon || colon > end) return -1;
    ++colon;
    while (colon < end && isspace((unsigned char)*colon)) ++colon;
    if (colon + 4 <= end && strncmp(colon, "true", 4) == 0) return 1;
    if (colon + 5 <= end && strncmp(colon, "false", 5) == 0) return 0;
    return -1;
}

static int run_checker(const char *checker_path, const char *username) {
    char out_template[] = "/tmp/tiktok-checker-out-XXXXXX";
    char err_template[] = "/tmp/tiktok-checker-err-XXXXXX";
    int out_fd = mkstemp(out_template);
    int err_fd = mkstemp(err_template);
    if (out_fd < 0 || err_fd < 0) {
        if (out_fd >= 0) close(out_fd);
        if (err_fd >= 0) close(err_fd);
        if (out_fd >= 0) unlink(out_template);
        if (err_fd >= 0) unlink(err_template);
        return 0;
    }

    pid_t pid = fork();
    if (pid == 0) {
        dup2(out_fd, STDOUT_FILENO);
        dup2(err_fd, STDERR_FILENO);
        close(out_fd);
        close(err_fd);
        char *const args[] = {"node", (char *)checker_path, (char *)username, NULL};
        execvp("node", args);
        _exit(127);
    }

    close(out_fd);
    close(err_fd);
    if (pid < 0) {
        unlink(out_template);
        unlink(err_template);
        return 0;
    }

    int status = 0;
    int finished = 0;
    for (int i = 0; i < 600; ++i) {
        pid_t result = waitpid(pid, &status, WNOHANG);
        if (result == pid) {
            finished = 1;
            break;
        }
        if (result < 0 && errno != EINTR) break;
        struct timespec delay = {0, 100000000};
        nanosleep(&delay, NULL);
    }

    if (!finished) {
        kill(pid, SIGKILL);
        while (waitpid(pid, &status, 0) < 0 && errno == EINTR) {}
    }

    char *stdout_text = read_file_limited(out_template, MAX_CHECKER_OUTPUT);
    char *stderr_text = read_file_limited(err_template, MAX_CHECKER_OUTPUT);
    unlink(out_template);
    unlink(err_template);

    int live = 0;
    if (stdout_text) {
        int parsed = parse_is_live(stdout_text);
        if (parsed >= 0) {
            live = parsed;
        } else if (stderr_text) {
            live = parse_is_live(stderr_text) == 1;
        }
    } else if (stderr_text) {
        live = parse_is_live(stderr_text) == 1;
    }

    free(stdout_text);
    free(stderr_text);
    return live;
}

static const char browser_script[] =
"const {chromium}=require('playwright');\n"
"const username=process.argv[1];\n"
"const flvUrls=[];\n"
"const timestamp=()=>new Date().toISOString();\n"
"const fail=(message)=>{console.error(JSON.stringify({error:true,message,timestamp:timestamp()}));process.exit(1);};\n"
"(async()=>{\n"
" let browser;\n"
" try {\n"
"  browser=await chromium.launch({headless:true,executablePath:require('fs').existsSync('/snap/bin/chromium')?'/snap/bin/chromium':undefined});\n"
"  const context=await browser.newContext({userAgent:'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/120.0.0.0 Safari/537.36'});\n"
"  const page=await context.newPage();\n"
"  page.on('request',request=>{const url=request.url();if(url.includes('.flv')||url.includes('pull-flv'))flvUrls.push({url,type:request.resourceType(),timestamp:timestamp()});});\n"
"  try {\n"
"   await page.goto(`https://www.tiktok.com/@${username}/live`,{waitUntil:'load',timeout:60000});\n"
"   await page.waitForTimeout(3000);\n"
"   const acceptButton=await page.$('button[data-e2e=\"cookie-banner-accept\"]');\n"
"   if(acceptButton){await acceptButton.click();await page.waitForTimeout(1000);}\n"
"   await page.waitForTimeout(8000);\n"
"   await page.waitForTimeout(10000);\n"
"   const video=await page.$('video');\n"
"   if(video){await video.evaluate(v=>v.play()).catch(()=>{});await page.waitForTimeout(3000);}\n"
"   try {\n"
"    const advertised=await page.evaluate(expected=>{\n"
"     const node=document.querySelector('#SIGI_STATE');\n"
"     const info=node&&JSON.parse(node.textContent)?.LiveRoom?.liveRoomUserInfo;\n"
"     if(String(info?.user?.uniqueId||'').toLowerCase()!==expected.toLowerCase()||Number(info?.liveRoom?.status)!==2)return[];\n"
"     const urls=new Set();let visited=0;\n"
"     const domains=['tiktokcdn.com','tiktokcdn-eu.com','tiktokcdn-us.com','tiktokcdn-in.com','ttlivecdn.com'];\n"
"     function visit(value,depth){\n"
"      if(depth>20||++visited>50000||urls.size>=100)return;\n"
"      if(typeof value==='string'){\n"
"       if(value.length<524288&&/^[{[]/.test(value)){try{visit(JSON.parse(value),depth+1);}catch(_){}}\n"
"       try{const u=new URL(value),host=u.hostname.toLowerCase(),exp=Number(u.searchParams.get('expire'));\n"
"        if(u.protocol==='https:'&&!u.username&&!u.password&&domains.some(d=>host===d||host.endsWith('.'+d))&&/\\.(flv|m3u8)(?:$|\\?)/i.test(u.pathname+u.search)&&(!exp||exp*1000>Date.now()))urls.add(u.href);\n"
"       }catch(_){}\n"
"      }else if(value&&typeof value==='object')for(const item of Object.values(value))visit(item,depth+1);\n"
"     }\n"
"     visit(info.liveRoom,0);return[...urls];\n"
"    },username);\n"
"    for(const url of advertised)flvUrls.push({url,type:'metadata',timestamp:timestamp()});\n"
"   }catch(_){}\n"
"   await browser.close();browser=null;\n"
"   if(flvUrls.length){\n"
"    const uniqueUrls=[...new Map(flvUrls.map(item=>[item.url,item])).values()];\n"
"    uniqueUrls.sort((a,b)=>{\n"
"     const getQuality=url=>{\n"
"      const ranks=[['_origin.',600],['_uhd_60.',550],['_uhd.',540],['_hd_60.',500],['_hd.',450],['_sd.',350],['_ld.',250]];\n"
"      for(const [suffix,rank] of ranks)if(url.includes(suffix))return rank;\n"
"      const match=url.match(/(\\d+)p/);return match?parseInt(match[1]):0;\n"
"     };\n"
"     return getQuality(b.url)-getQuality(a.url);\n"
"    });\n"
"    console.log(JSON.stringify({username,isLive:true,streamCount:uniqueUrls.length,streams:uniqueUrls,vlcCommand:`vlc \"${uniqueUrls[0].url}\"`,timestamp:timestamp()},null,2));\n"
"    process.exit(0);\n"
"   }\n"
"   console.error(JSON.stringify({username,isLive:false,error:'No stream URLs found - user may not be live',timestamp:timestamp()}));\n"
"   process.exit(1);\n"
"  } catch(error) {\n"
"   if(browser){await browser.close().catch(()=>{});browser=null;}\n"
"   fail(error&&error.message?error.message:String(error));\n"
"  }\n"
" } catch(error) {\n"
"  if(browser)await browser.close().catch(()=>{});\n"
"  fail(error&&error.message?error.message:String(error));\n"
" }\n"
"})().catch(error=>fail(error&&error.message?error.message:String(error)));\n";

int main(int argc, char **argv) {
    if (argc < 2 || !argv[1][0]) {
        fprintf(stderr, "Usage: node tiktok-get-stream.js <username>\n");
        return 1;
    }

    const char *raw_username = argv[1];
    while (*raw_username == '@') ++raw_username;
    if (!*raw_username) {
        fprintf(stderr, "Username must not be empty\n");
        return 1;
    }

    const char *load_limit_text = getenv("TIKTOK_MAX_LOAD_PER_CPU");
    if (load_limit_text && *load_limit_text) {
        char *end = NULL;
        errno = 0;
        double limit = strtod(load_limit_text, &end);
        if (end != load_limit_text && *end == '\0' && errno != ERANGE &&
            isfinite(limit) && limit > 0) {
            long cpu_count = sysconf(_SC_NPROCESSORS_ONLN);
            if (cpu_count < 1) cpu_count = 1;
            double load[3];
            if (getloadavg(load, 3) >= 1) {
                double normalized_load = load[0] / (double)cpu_count;
                if (normalized_load > limit) {
                    fprintf(stderr, "NODE_BUSY normalizedLoad=%.2f limit=%.2f\n",
                            normalized_load, limit);
                    return 75;
                }
            }
        }
    }

    char *directory = executable_directory(argv[0]);
    char *checker_path = directory ? join_path(directory, "tiktok-check-profile.js") : NULL;
    if (!checker_path) {
        fprintf(stderr, "Unable to determine checker path\n");
        free(directory);
        return 1;
    }

    if (!run_checker(checker_path, raw_username)) {
        char *escaped_username = json_escape(raw_username);
        char timestamp[32];
        print_timestamp(timestamp, sizeof(timestamp));
        if (escaped_username) {
            fprintf(stderr,
                    "{\"username\":\"%s\",\"isLive\":false,\"error\":\"User is not currently live.\",\"timestamp\":\"%s\"}\n",
                    escaped_username, timestamp);
        }
        free(escaped_username);
        free(checker_path);
        free(directory);
        return 1;
    }

    free(checker_path);
    free(directory);

    pid_t pid = fork();
    if (pid == 0) {
        char *const args[] = {"node", "-e", (char *)browser_script, (char *)raw_username, NULL};
        execvp("node", args);
        fprintf(stderr, "Unable to start node: %s\n", strerror(errno));
        _exit(127);
    }
    if (pid < 0) {
        fprintf(stderr, "Unable to start browser helper: %s\n", strerror(errno));
        return 1;
    }

    int status;
    while (waitpid(pid, &status, 0) < 0) {
        if (errno != EINTR) return 1;
    }
    if (WIFEXITED(status)) return WEXITSTATUS(status);
    if (WIFSIGNALED(status)) return 128 + WTERMSIG(status);
    return 1;
}
