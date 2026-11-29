#!/usr/bin/env tclsh
# abstraction-provenance: {"artifact_sha256": "cc2ca5fa67e4123829208fdf96d4f21644fe8cfe006ac47e1e5e43150c322cd2", "source_sha256": "985a6e74b1c93d7da6785e84948f538b4b674666c43573cc204c1a016a1871ba", "target_language": "tcl"}
# check-web-fetch-provider-boundaries.mjs — portiert nach tcl
# Quelle: javascript, workspace@local:skills/github-clones/openclaw/scripts/check-web-fetch-provider-boundaries.mjs
# Erzeugt: 2026-11-28 durch ABSTRACTIONS_MANAGER.py

package require Tcl 8.6

# Helper to resolve paths similar to Node.js path.resolve
proc path_resolve {paths} {
    set resolved [file normalize [join $paths "/"]]
    return $resolved
}

# Convert URL to file path
proc file_url_to_path {url} {
    # Remove 'file://' prefix if present
    if {[string match "file://*" $url]} {
        set url [string range $url 7 end]
    }
    return [file normalize $url]
}

# Get directory name from path
proc path_dirname {path} {
    return [file dirname $path]
}

# Join paths
proc path_join {args} {
    return [file join {*}$args]
}

# Check if a file has specific extension
proc has_extension {filename ext_set} {
    foreach ext $ext_set {
        if {[string equal [string range $filename end-[string length $ext]+1 end] $ext]} {
            return 1
        }
    }
    return 0
}

# Read all files recursively with filtering
proc collect_source_file_contents {repo_root scan_roots scan_extensions ignored_dir_names} {
    set result {}
    foreach root $scan_roots {
        set full_root [path_join $repo_root $root]
        collect_files_recursive $full_root $repo_root $scan_extensions $ignored_dir_names result
    }
    return $result
}

proc collect_files_recursive {dir repo_root scan_extensions ignored_dir_names result_var} {
    upvar $result_var result
    if {[catch {glob -directory $dir -types d -nocomplain *} dirs]} {
        set dirs {}
    }
    if {[catch {glob -directory $dir -types f -nocomplain *} files]} {
        set files {}
    }

    foreach d $dirs {
        set basename [file tail $d]
        if {$basename in $ignored_dir_names} {
            continue
        }
        collect_files_recursive $d $repo_root $scan_extensions $ignored_dir_names result
    }

    foreach f $files {
        set rel_path [string range $f [string length $repo_root]+1 end]
        if {[has_extension $rel_path $scan_extensions]} {
            if {[catch {read_file $f} content]} {
                continue
            }
            lappend result [list relativeFile $rel_path content $content]
        }
    }
}

proc read_file {filepath} {
    set fh [open $filepath r]
    set content [read $fh]
    close $fh
    return $content
}

proc write_stdout {chunk} {
    puts -nonewline stdout $chunk
}

proc write_stderr {chunk} {
    puts -nonewline stderr $chunk
}

proc collect_web_fetch_provider_boundary_violations {} {
    global repoRoot scanExtensions ignoredDirNames allowedFiles suspiciousPatterns

    set violations {}
    set files [collect_source_file_contents $repoRoot {"src"} $scanExtensions $ignoredDirNames]

    foreach file_info $files {
        array set info_arr $file_info
        set relative_file $info_arr(relativeFile)
        set content $info_arr(content)

        if {[info exists allowedFiles($relative_file)] || [string match "*.test.*" $relative_file]} {
            continue
        }

        set lines [split $content "\n"]
        set line_num 0
        foreach line $lines {
            incr line_num
            if {![string match "*firecrawl*" $line] && ![string match "*Firecrawl*" $line]} {
                continue
            }

            set matched 0
            foreach pattern $suspiciousPatterns {
                if {[regexp $pattern $line]} {
                    set matched 1
                    break
                }
            }

            if {$matched} {
                lappend violations [list file $relative_file line $line_num \
                    reason "core web-fetch runtime/tooling contains Firecrawl-specific fetch logic"]
            }
        }
    }

    # Sort by file and then line number
    set sorted_violations {}
    foreach v [lsort -command sort_violations $violations] {
        lappend sorted_violations $v
    }
    return $sorted_violations
}

proc sort_violations {a b} {
    array set arr_a $a
    array set arr_b $b
    set file_cmp [string compare $arr_a(file) $arr_b(file)]
    if {$file_cmp != 0} {
        return $file_cmp
    }
    return [expr {$arr_a(line) - $arr_b(line)}]
}

proc main {argv} {
    set json_flag [expr {[lsearch -exact $argv "--json"] != -1}]

    set violations [collect_web_fetch_provider_boundary_violations]

    if {$json_flag} {
        set json_str [json_encode_violations $violations]
        write_stdout "$json_str\n"
    } elseif {[llength $violations] > 0} {
        foreach violation $violations {
            array set v $violation
            write_stderr "$v(file):$v(line) $v(reason)\n"
        }
    }

    return [expr {[llength $violations] == 0 ? 0 : 1}]
}

proc json_encode_violations {violations} {
    set json "\["
    set first 1
    foreach v $violations {
        if {!$first} {
            append json ","
        }
        array set vi $v
        append json "\{"
        append json "\"file\":\"$vi(file)\","
        append json "\"line\":$vi(line),"
        append json "\"reason\":\"$vi(reason)\""
        append json "\}"
        set first 0
    }
    append json "\]"
    return $json
}

# Initialize globals
set script_path [file normalize $argv0]
set script_dir [file dirname $script_path]
set repoRoot [file normalize [path_join $script_dir ".."]]

array set scanExtensions {.ts 1 .js 1 .mjs 1 .cjs 1}
array set ignoredDirNames {.artifacts 1 .git 1 .turbo 1 build 1 coverage 1 dist 1 extensions 1 node_modules 1}
array set allowedFiles {
    src/agents/tools/web-fetch.test-harness.ts 1
    src/config/legacy-web-fetch.ts 1
    src/config/zod-schema.agent-runtime.ts 1
    src/secrets/target-registry-data.ts 1
}

set suspiciousPatterns {
    {fetchFirecrawlContent}
    {firecrawl-fetch-provider\.js}
    {createFirecrawlWebFetchProvider}
    {providerId:\s*"firecrawl"}
    {provider:\s*"firecrawl"}
    {id:\s*"firecrawl"}
}

# Run as script
if {[info script] eq $argv0} {
    set exit_code [main $argv]
    if {$exit_code != 0} {
        exit $exit_code
    }
}
