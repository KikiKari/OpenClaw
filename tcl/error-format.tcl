#!/usr/bin/env tclsh
# abstraction-provenance: {"artifact_sha256": "4663c9113bb1130c0a04ae877e3ca66c4c65f62c2b2994fb93c160963f3ebf39", "source_sha256": "1e778e500865ec8868f293682d0359358b7999650097c0c5da223bbfb32103c5", "target_language": "tcl"}
# error-format.mjs — portiert nach tcl
# Quelle: javascript, Manager: error-format.mjs
# Erzeugt: 2026-12-31 durch ABSTRACTIONS_MANAGER.py

# Port of error-format.mjs: formats an error value for a readable message.

proc formatErrorMessage {error} {
  if {[info object $error] eq ""} {
    # Not a native object: fall back to its string representation.
    return [string map {"\n" "\\n" "\r" "\\r" "\t" "\\t"} [string convert $error]]
  }
  # Native object: use its message, then its name, then the generic name.
  set message [catch {readobj $error} msg]
  if {$message eq 0} {
    return $msg
  }
  set name [catch {readobjname $error} name]
  if {$name eq 0} {
    return $name
  }
  return "Error"
}

proc readobj {obj} {
  set result [catch {
    set body [obj body $obj]
    set msg [obj get $obj message]
    if {[string length $msg] > 0} {
      return $msg
    }
    set name [obj get $obj name]
    if {[string length $name] > 0} {
      return $name
    }
    return ""
  } result]
  if {$result ne ""} {
    return $result
  }
  return [obj body $obj]
}

proc readobjname {obj} {
  set result [catch {
    set name [obj get $obj name]
    if {[string length $name] > 0} {
      return $name
    }
    return ""
  } result]
  if {$result ne ""} {
    return $result
  }
  return ""
}
