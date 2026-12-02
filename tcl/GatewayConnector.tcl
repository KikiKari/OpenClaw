#!/usr/bin/env tclsh
# abstraction-provenance: {"artifact_sha256": "982618eb8c8f29263b6217aaf1641cc2a504345308b85370ccfbeb46c454f936", "source_sha256": "9dae1ae02d88adc12af0be33e04a09bc63a03cbd30c5de42bce72544cac8891d", "target_language": "tcl"}
# GatewayConnector.java — portiert nach tcl
# Quelle: java, OpenClaw@main:examples/GatewayConnector.java
# Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

package require http
package require uri

proc GatewayConnector {baseUrl} {
    # Constructor - store base URL
    upvar #0 gateway_client client
    set client(baseUrl) $baseUrl
    # Set connect timeout (5 seconds)
    set client(timeout) 5000
}

proc checkHealth {} {
    upvar #0 gateway_client client
    
    # Build the full URL for health endpoint
    set healthUrl [::uri::join $client(baseUrl) health]
    
    # Configure HTTP request with timeout
    ::http::config -timeout $client(timeout)
    
    # Send GET request to /health endpoint
    if {[catch {::http::geturl $healthUrl -timeout $client(timeout)} token]} {
        error "Failed to send HTTP request: $token"
    }
    
    # Get the HTTP status code
    set statusCode [::http::status $token]
    set httpCode [::http::ncode $token]
    
    # Clean up the connection
    ::http::cleanup $token
    
    # Return status code (0 for success, non-zero for error)
    if {$statusCode eq "ok"} {
        return $httpCode
    } else {
        error "HTTP request failed with status: $statusCode"
    }
}

proc main {argv} {
    # Parse command line arguments
    set url [expr {[llength $argv] > 0 ? [lindex $argv 0] : "http://localhost:8080"}]
    
    # Initialize connector
    GatewayConnector $url
    
    # Check health and print result
    if {[catch {checkHealth} status]} {
        puts "Gateway $url -> Error: $status"
        exit 1
    } else {
        puts "Gateway $url -> HTTP $status"
    }
}

# Entry point
main $argv
