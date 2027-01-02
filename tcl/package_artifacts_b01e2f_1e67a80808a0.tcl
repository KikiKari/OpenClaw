#!/usr/bin/env tclsh
# abstraction-provenance: {"artifact_sha256": "e312381f3a33f52d2d1dea353aef78d6bf154fe18970a7310f8bff0c28a8e24b", "source_sha256": "b01e2f07edfb8ddf536da2b96f6dbfe6fbd2dc368e850cf39570a33b70b84102", "target_language": "tcl"}
# package_artifacts.py — portiert nach tcl
# Quelle: python, Projects@vercel/install-and-configure-vercel-w-98sxlo:plugin-source/scripts/package_artifacts.py
# Erzeugt: 2027-01-02 durch ABSTRACTIONS_MANAGER.py

package require Tcl 8.6
package require fileutil
package require zipfile
package require sha256
package require json

# Set up paths
set scriptPath [file normalize [info script]]
set ROOT [file dirname [file dirname $scriptPath]]
set PROJECT_ROOT [file dirname $ROOT]

set EXCLUDED_PARTS {
    __pycache__ .gradle .kotlin .cxx build DerivedData xcuserdata Pods
}

proc add_tree {archive source prefix} {
    global EXCLUDED_PARTS

    # Get all files recursively, sorted
    set files [lsort [glob -type f -nocomplain -directory $source -tails **/*]]

    foreach path $files {
        set fullPath [file join $source $path]

        # Skip excluded parts
        set parts [split $path "/"]
        set skip 0
        foreach part $parts {
            if {[lsearch -exact $::EXCLUDED_PARTS $part] >= 0} {
                set skip 1
                break
            }
        }
        if {$skip} continue

        # Skip .pyc and .aar files
        set suffix [file extension $path]
        if {$suffix eq ".pyc" || $suffix eq ".aar"} continue

        # Build archive path
        set relative [string trimleft [file join $path] "/"]
        set archive_path [file join $prefix $relative]
        # Normalize path separators to forward slashes
        regsub -all {\\} $archive_path "/" archive_path

        # Determine permissions
        set name [file tail $path]
        set mode 0100644
        if {$name eq "gradlew"} {
            set mode 0100755
        }

        # Read file content
        set content [fileutil::readFile $fullPath binary]

        # Add to archive
        $archive add $content -name $archive_path -mode $mode -compress 9
    }
}

# Parse arguments
set parser [::argparse::parser \
    -description "Package TikTok LIVE Companion artifacts." \
]

$parser add-option --output-dir \
    -required true \
    -type path \
    -dest output_dir

$parser add-option --android-apk \
    -type path \
    -dest android_apk \
    -help "Optional verified mockDebug or shazamDebug APK"

$parser add-option --android-source \
    -type path \
    -dest android_source \
    -default [file join $PROJECT_ROOT mobile android] \
    -help "Verified Android source root"

$parser add-option --ios-source \
    -type path \
    -dest ios_source \
    -default [file join $PROJECT_ROOT mobile ios] \
    -help "Verified iOS source root"

$parser add-option --native-shared-source \
    -type path \
    -dest native_shared_source \
    -default [file join $PROJECT_ROOT mobile shared] \
    -help "Shared native audio source root"

# Parse arguments
set args [$parser parse]

# Resolve output directory
set output_dir [file normalize $args(output_dir)]
file mkdir $output_dir

# Read version from manifest
set manifest_file [file join $ROOT browser-extension manifest.json]
if {![file exists $manifest_file]} {
    error "manifest.json not found at $manifest_file"
}
set manifest_json [fileutil::readFile $manifest_file]
set manifest [::json::json2dict $manifest_json]
set version $manifest(version)

# Define output files
set extension_zip [file join $output_dir "tiktok-live-companion-extension-${version}.zip"]
set plugin_zip [file join $output_dir "tiktok-live-companion-plugin-${version}.zip"]
set service_zip [file join $output_dir "tiktok-live-companion-service-${version}.zip"]
set ios_source_zip [file join $output_dir "tiktok-live-companion-ios-${version}-source.zip"]
set android_source_zip [file join $output_dir "tiktok-live-companion-android-${version}-source.zip"]
set android_apk [file join $output_dir "tiktok-live-companion-android-${version}.apk"]
set extension_dir [file join $output_dir "tiktok-live-companion-extension-${version}"]
set checksum_file [file join $output_dir "tiktok-live-companion-${version}-SHA256.txt"]

# Validate extension_dir is under output_dir
set resolved_extension_dir [file normalize $extension_dir]
if {[string range $resolved_extension_dir 0 [string length $output_dir]] ne $output_dir} {
    error "Refusing to package outside the requested output directory"
}

# Clean and copy extension directory
if {[file exists $extension_dir]} {
    file delete -force $extension_dir
}
file copy -force [file join $ROOT browser-extension] $extension_dir
file copy -force [file join $ROOT companion-service] $extension_dir/companion-service

# Create Sprachdienst-reparieren.cmd
set cmd_file [file join $extension_dir "Sprachdienst-reparieren.cmd"]
set cmd_content {@echo off\r\ncall "%~dp0companion-service\\Sprachdienst-reparieren.cmd"\r\n}
fileutil::writeFile $cmd_file $cmd_content

# Create package.json
set package_json [::json::dict2json {
    name tiktok-live-companion-extension-package
    private true
    version $version
    scripts {
        setup {npm --prefix companion-service run setup --}
        start {npm --prefix companion-service start}
        test {npm --prefix companion-service test}
    }
}]
fileutil::writeFile [file join $extension_dir package.json] "$package_json\n"

# Create extension zip
set archive [::zipfile::zipfile create $extension_zip]
add_tree $archive $extension_dir ""
$archive close

# Create plugin zip
set archive [::zipfile::zipfile create $plugin_zip]
add_tree $archive $ROOT "tiktok-live-companion"
$archive close

# Create service zip
set archive [::zipfile::zipfile create $service_zip]
add_tree $archive [file join $ROOT companion-service] ""
$archive close

# Validate source directories
set ios_source [file normalize $args(ios_source)]
set android_source [file normalize $args(android_source)]
if {![file isdirectory $ios_source] || ![file isdirectory $android_source]} {
    error "--ios-source and --android-source must point to existing source directories"
}

set native_shared [file normalize $args(native_shared_source)]
if {![file exists [file join $native_shared native tlc_peak_limiter.h]]} {
    error "Shared native limiter source is required for both mobile source packages"
}

# Create iOS source zip
set archive [::zipfile::zipfile create $ios_source_zip]
add_tree $archive $ios_source "TikTokLiveCompanion-iOS"
add_tree $archive $native_shared "shared"
$archive close

# Create Android source zip
set archive [::zipfile::zipfile create $android_source_zip]
add_tree $archive $android_source "TikTokLiveCompanion-Android"
add_tree $archive $native_shared "shared"
$archive close

# Copy APK if provided
if {[info exists args(android_apk)] && $args(android_apk) ne ""} {
    set source_apk [file normalize $args(android_apk)]
    if {![file exists $source_apk] || [file extension $source_apk] ne ".apk"} {
        error "--android-apk must point to an existing APK"
    }
    if {[file normalize $source_apk] ne [file normalize $android_apk]} {
        file copy -force $source_apk $android_apk
    }
}

# Build artifacts list and checksums
set artifacts [list $extension_zip $plugin_zip $service_zip $ios_source_zip $android_source_zip]
if {[file exists $android_apk]} {
    lappend artifacts $android_apk
}

set checksums {}
foreach artifact $artifacts {
    set digest [sha256::sha256 -file $artifact]
    lappend checksums "$digest  [file tail $artifact]"
}
fileutil::writeFile $checksum_file "[join $checksums \n]\n"

# Output JSON result
set result [::json::dict2json {
    extension_dir [file normalize $extension_dir]
    extension_zip [file normalize $extension_zip]
    plugin_zip [file normalize $plugin_zip]
    service_zip [file normalize $service_zip]
    ios_source_zip [file normalize $ios_source_zip]
    android_source_zip [file normalize $android_source_zip]
    android_apk [expr {[file exists $android_apk] ? [file normalize $android_apk] : "null"}]
    checksum_file [file normalize $checksum_file]
    version $version
}]
puts $result
