#!/usr/bin/env tclsh
# abstraction-provenance: {"artifact_sha256": "8780863d9826dd5c492dfb24e2684589a29509e942774f5f45eb796d3cdbcb5f", "source_sha256": "d3cdbbce0dcdb8c5bd1eb13286a0297d8783368acbf6061af1fcdc3f65ae4cf6", "target_language": "tcl"}
# process-pond-textures.py — portiert nach tcl
# Quelle: python, Onboarding@main:scripts/process-pond-textures.py
# Erzeugt: 2027-01-02 durch ABSTRACTIONS_MANAGER.py

# Chroma-key pond textures to add a clean alpha channel.
#
# The leaf/blossom source webps ship on solid backgrounds (dark green or white)
# rather than transparency, so `alphaTest` clipping in three.js has nothing to
# key on. This produces RGBA PNGs with a soft alpha mask so the R3F planes clip
# to the real silhouette.

package require Tk
package require img::png
package require img::jpeg
package require img::gif
package require img::tiff
package require img::bmp
package require img::ppm
package require img::webp

set BASE "public/media/pond"
set OUT "public/media/pond/processed"

# Create output directory if it doesn't exist
if {[file exists $OUT] == 0} {
    file mkdir $OUT
}

# Helper: Gaussian blur approximation using convolution
proc gaussianBlur {img radius} {
    # Simple 3x3 Gaussian kernel approximation
    set kernel {
        1 2 1
        2 4 2
        1 2 1
    }
    set scale 16.0
    set size [expr {int($radius) * 2 + 1}]
    if {$size < 3} {
        return $img
    }
    # Use built-in blur if available (Tk 8.7+), otherwise do simple blur
    if {[info commands ::tk::unsupported::BlurImage] ne ""} {
        return [::tk::unsupported::BlurImage $img $radius]
    }
    # Fallback: simple box blur (approximation)
    set w [image width $img]
    set h [image height $img]
    set tmp [image create photo -format png]
    $tmp copy $img
    for {set i 0} {$i < 2} {incr i} {
        for {set x 1} {$x < $w-1} {incr x} {
            for {set y 1} {$y < $h-1} {incr y} {
                set r [expr {([image get $tmp $x-1 $y-1] + [image get $tmp $x $y-1] + [image get $tmp $x+1 $y-1] + \
                              [image get $tmp $x-1 $y]   + [image get $tmp $x $y]   + [image get $tmp $x+1 $y]   + \
                              [image get $tmp $x-1 $y+1] + [image get $tmp $x $y+1] + [image get $tmp $x+1 $y+1]) / 9.0}]
                $tmp put [list [format #%02x%02x%02x $r $r $r]] -to $x $y
            }
        }
    }
    return $tmp
}

# Helper: Get bounding box of non-zero pixels
proc getbbox {img} {
    set w [image width $img]
    set h [image height $img]
    set minX $w
    set minY $h
    set maxX 0
    set maxY 0
    set found 0
    for {set y 0} {$y < $h} {incr y} {
        for {set x 0} {$x < $w} {incr x} {
            set val [image get $img $x $y]
            if {$val > 0} {
                set found 1
                if {$x < $minX} {set minX $x}
                if {$x > $maxX} {set maxX $x}
                if {$y < $minY} {set minY $y}
                if {$y > $maxY} {set maxY $y}
            }
        }
    }
    if {$found} {
        return [list $minX $minY [expr {$maxX + 1}] [expr {$maxY + 1}]]
    } else {
        return {}
    }
}

proc key_out {path out mode {feather 2.0}} {
    # Load image (webp support via img::webp)
    if {[catch {image create photo -file $path} im]} {
        error "Cannot load image: $path"
    }
    
    # Convert to RGB if needed
    if {[$im format] eq "P" || [$im format] eq "GIF"} {
        # Already handled by photo, but ensure RGB
    }
    
    set w [image width $im]
    set h [image height $im]
    
    # Create alpha image
    set alpha [image create photo -width $w -height $h]
    
    # Process pixels
    for {set y 0} {$y < $h} {incr y} {
        for {set x 0} {$x < $w} {incr x} {
            set pixel [$im get $x $y]
            # pixel is "R G B" string
            lassign $pixel r g b
            
            set lum [expr {($r + $g + $b) / 3.0}]
            
            if {$mode eq "green"} {
                # Dark-green background: low overall brightness AND green-dominant-but-dark.
                # Foreground leaf is much brighter / lighter green.
                # background pixels: very dark (lum < ~35) — the bg is ~(3,50,0)=17
                if {$lum < 40.0} {
                    set alphaVal 0
                } else {
                    set alphaVal 255
                }
            } elseif {$mode eq "white"} {
                # White background: near-white, low saturation.
                set mn [expr {min($r, min($g, $b))}]
                set mx [expr {max($r, max($g, $b))}]
                # background: bright and low chroma
                if {$mn > 218.0 && ($mx - $mn) < 28.0} {
                    set alphaVal 0
                } else {
                    set alphaVal 255
                }
            } else {
                error "Unknown mode: $mode"
            }
            
            $alpha put [list [format "#%02x" $alphaVal]] -to $x $y
        }
    }
    
    # Feather the mask edges to avoid hard aliasing.
    if {$feather > 0} {
        set alpha [gaussianBlur $alpha $feather]
    }
    
    # Create RGBA image
    set rgba [image create photo -width $w -height $h]
    for {set y 0} {$y < $h} {incr y} {
        for {set x 0} {$x < $w} {incr x} {
            set pixel [$im get $x $y]
            lassign $pixel r g b
            set a [image get $alpha $x $y]
            # Convert single value to actual alpha
            if {$a eq ""} {set a 255}
            set a [expr {int($a)}]
            $rgba put [list [format "#%02x%02x%02x%02x" $r $g $b $a]] -to $x $y
        }
    }
    
    # Bound to content to keep the plane tight and reduce empty texels.
    set bbox [getbbox $alpha]
    if {[llength $bbox] == 4} {
        lassign $bbox minX minY maxX maxY
        set newW [expr {$maxX - $minX}]
        set newH [expr {$maxY - $minY}]
        set cropped [image create photo -width $newW -height $newH]
        $cropped copy $rgba -from $minX $minY $maxX $maxY
        set rgba $cropped
    }
    
    # Save as PNG
    $rgba write $out -format PNG
    set size [list [image width $rgba] [image height $rgba]]
    puts "[file tail $path] -> [file tail $out] $size ($mode)"
    
    # Cleanup images
    catch {image delete $im}
    catch {image delete $alpha}
    catch {image delete $rgba}
}

# Lily pads
key_out "$BASE/blaetter/12130585.webp" "$OUT/leaf-a.png" "green"
key_out "$BASE/blaetter/48178242.webp" "$OUT/leaf-b.png" "white"

# Blossoms with white backgrounds -> clean cutouts (only these two key cleanly)
key_out "$BASE/blueten/78370994.webp" "$OUT/blossom-a.png" "white" 3.0
key_out "$BASE/blueten/70017289.webp" "$OUT/blossom-b.png" "white" 3.0

puts "done"
