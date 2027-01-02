#!/usr/bin/env tclsh
# abstraction-provenance: {"artifact_sha256": "4b3eb9e5a10f3e82b2ace7e9789137671633bb7f2b028a81c77b16186a13cf53", "source_sha256": "77cc8fde29a4ad93f3c7c8d4466355db433ebed63eb31238663e5f9318d6debd", "target_language": "tcl"}
# package_artifacts.py — portiert nach tcl
# Quelle: python, Projects@TikTok-Live-Companion:plugin-source/scripts/package_artifacts.py
# auch in: Projects@vercel/install-and-configure-vercel-s-8vf8rt:plugin-source/scripts/package_artifacts.py
# Erzeugt: 2027-01-02 durch ABSTRACTIONS_MANAGER.py

package require Tcl 8.6
package require fileutil
package require json
package require zipfile

# Helper: get the directory of the current script
set scriptDir [file dirname [info script]]
set ROOT [file normalize [file dirname $scriptDir]]
set PROJECT_ROOT [file normalize [file dirname $ROOT]]

# Excluded parts for file filtering
set EXCLUDED_PARTS [list __pycache__ .gradle .kotlin .cxx build DerivedData xcuserdata Pods]

# Helper: check if path contains excluded parts
proc containsExcludedPart {path parts} {
    foreach part $parts {
        if {[lsearch -exact $path $part] >= 0} {
            return 1
        }
    }
    return 0
}

# Helper: add tree to zip archive
proc add_tree {archive source prefix} {
    global EXCLUDED_PARTS
    set source [file normalize $source]
    set files [lsort [fileutil::find $source]]
    foreach path $files {
        if {![file isfile $path]} continue
        set parts [split [file normalize $path] "/"]
        if {[containsExcludedPart $parts $EXCLUDED_PARTS]} continue
        set ext [file extension $path]
        if {$ext eq ".pyc" || $ext eq ".aar"} continue
        set relative [file relative $source $path]
        set archivePath [file join $prefix $relative]
        set archivePath [string map {\\ /} $archivePath]
        set isExecutable 0
        if {[file tail $path] eq "gradlew"} {
            set isExecutable 1
        }
        set mode [expr {$isExecutable ? 0755 : 0644}]
        $archive add $path -archiveName $archivePath -mode $mode -compress 9
    }
}

# Argument parsing
set parser [::argparse::parser \
    -description "Package TikTok LIVE Companion artifacts." \
    -arguments {
        {--output-dir Path required}
        {--android-apk Path optional}
        {--android-source Path optional $PROJECT_ROOT/mobile/android}
        {--ios-source Path optional $PROJECT_ROOT/mobile/ios}
        {--native-shared-source Path optional $PROJECT_ROOT/mobile/shared}
    }
]

set args [$parser parse]

# Ensure output directory exists
set outputDir [file normalize $args(output-dir)]
file mkdir $outputDir

# Load manifest and get version
set manifestFile [file join $ROOT browser-extension manifest.json]
if {![file exists $manifestFile]} {
    error "manifest.json not found at $manifestFile"
}
set manifest [json::json2dict [::fileutil::readFile $manifestFile]]
set version $manifest(version)

# Define output file paths
set extensionZip [file join $outputDir "tiktok-live-companion-extension-$version.zip"]
set pluginZip [file join $outputDir "tiktok-live-companion-plugin-$version.zip"]
set serviceZip [file join $outputDir "tiktok-live-companion-service-$version.zip"]
set iosSourceZip [file join $outputDir "tiktok-live-companion-ios-$version-source.zip"]
set androidSourceZip [file join $outputDir "tiktok-live-companion-android-$version-source.zip"]
set androidApk [file join $outputDir "tiktok-live-companion-android-$version.apk"]
set extensionDir [file join $outputDir "tiktok-live-companion-extension-$version"]
set checksumFile [file join $outputDir "tiktok-live-companion-$version-SHA256.txt"]

# Validate extension directory location
set resolvedExtensionDir [file normalize $extensionDir]
if {[file dirname $resolvedExtensionDir] ne $outputDir} {
    error "Refusing to package outside the requested output directory"
}

# Clean and copy extension directory
if {[file exists $extensionDir]} {
    file delete -force $extensionDir
}
file copy -force [file join $ROOT browser-extension] $extensionDir
file copy -force [file join $ROOT companion-service] $extensionDir/companion-service

# Write Sprachdienst-reparieren.cmd
set cmdFile [file join $extensionDir "Sprachdienst-reparieren.cmd"]
set cmdContent {@echo off\r\ncall "%~dp0companion-service\\Sprachdienst-reparieren.cmd"\r\n}
::fileutil::writeFile $cmdFile $cmdContent

# Write package.json
set packageJson [json::list2json [list \
    [list name "tiktok-live-companion-extension-package"] \
    [list private true] \
    [list version $version] \
    [list scripts [list \
        [list setup "npm --prefix companion-service run setup --"] \
        [list start "npm --prefix companion-service start"] \
        [list test "npm --prefix companion-service test"] \
    ]] \
]]
::fileutil::writeFile [file join $extensionDir package.json] "$packageJson\n"

# Create extension zip
set archive [::zipfile::zip $extensionZip "w" 9]
add_tree $archive $extensionDir ""
$archive close

# Create plugin zip
set archive [::zipfile::zip $pluginZip "w" 9]
add_tree $archive $ROOT "tiktok-live-companion"
$archive close

# Create service zip
set archive [::zipfile::zip $serviceZip "w" 9]
add_tree $archive [file join $ROOT companion-service] ""
$archive close

# Validate source directories
set iosSource [file normalize $args(ios-source)]
set androidSource [file normalize $args(android-source)]
if {![file isdirectory $iosSource] || ![file isdirectory $androidSource]} {
    error "--ios-source and --android-source must point to existing source directories"
}
set nativeShared [file normalize $args(native-shared-source)]
if {![file isfile [file join $nativeShared native tlc_peak_limiter.h]]} {
    error "Shared native limiter source is required for both mobile source packages"
}

# Create iOS source zip
set archive [::zipfile::zip $iosSourceZip "w" 9]
add_tree $archive $iosSource "TikTokLiveCompanion-iOS"
add_tree $archive $nativeShared "shared"
$archive close

# Create Android source zip
set archive [::zipfile::zip $androidSourceZip "w" 9]
add_tree $archive $androidSource "TikTokLiveCompanion-Android"
add_tree $archive $nativeShared "shared"
$archive close

# Copy APK if provided
if {[info exists args(android-apk)] && $args(android-apk) ne ""} {
    set sourceApk [file normalize $args(android-apk)]
    if {![file exists $sourceApk] || [file extension $sourceApk] ne ".apk"} {
        error "--android-apk must point to an existing APK"
    }
    if {[file normalize $sourceApk] ne [file normalize $androidApk]} {
        file copy -force $sourceApk $androidApk
    }
}

# Build artifacts list and compute checksums
set artifacts [list $extensionZip $pluginZip $serviceZip $iosSourceZip $androidSourceZip]
if {[file exists $androidApk]} {
    lappend artifacts $androidApk
}
set checksums {}
foreach artifact $artifacts {
    set digest [sha256::sha256 [::fileutil::readFile $artifact]]
    lappend checksums "$digest  [file tail $artifact]"
}
::fileutil::writeFile $checksumFile "[join $checksums \n]\n"

# Output JSON result
set result [json::list2json [list \
    [list extension_dir [file normalize $extensionDir]] \
    [list extension_zip [file normalize $extensionZip]] \
    [list plugin_zip [file normalize $pluginZip]] \
    [list service_zip [file normalize $serviceZip]] \
    [list ios_source_zip [file normalize $iosSourceZip]] \
    [list android_source_zip [file normalize $androidSourceZip]] \
    [list android_apk [file normalize $androidApk]] \
    [list checksum_file [file normalize $checksumFile]] \
    [list version $version] \
]]
puts $result
