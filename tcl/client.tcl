#!/usr/bin/env tclsh
# abstraction-provenance: {"artifact_sha256": "5e4520b847c8d6f6024ab84fc42ae28441b480465c828223493e3ca21c9c0f87", "source_sha256": "f7457ec6452a4969ad6708091f75664b03dee50579a9e0760734e91cbf81285d", "target_language": "tcl"}
# client.py — portiert nach tcl
# Quelle: python, OpenClaw@main:openclaw/client.py
# Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

package require http
package require json

# HTTP client for a single OpenClaw gateway node.
oo::class create GatewayClient {
    variable url timeout

    constructor {u {t 5}} {
        set url [string trimright $u "/"]
        set timeout $t
    }

    method health {} {
        set token [http::geturl "${url}/health" -timeout [expr {$timeout * 1000}]]
        set response [http::data $token]
        http::cleanup $token
        return [json::json2dict $response]
    }

    method send {payload {endpoint "/api/agent"}} {
        set data [json::dict2json $payload]
        set headers [list Content-Type application/json]
        set token [http::geturl "${url}${endpoint}" \
            -method POST \
            -headers $headers \
            -query $data \
            -timeout [expr {$timeout * 1000}]]
        set response [http::data $token]
        http::cleanup $token
        return [json::json2dict $response]
    }
}
