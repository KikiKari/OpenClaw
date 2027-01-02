#!/usr/bin/env tcl8.6
# abstraction-provenance: {"artifact_sha256": "92135f3347df56cd466d53d3258da713506dcc3389dea107061ed05d8474951a", "source_sha256": "c68129cb81421b5e40a7a2af667b4af2f8238b64a02c9336097587d0be4d9bf6", "target_language": "tcl"}
# linear-project-read.py — portiert nach tcl
# Quelle: python, Manager: linear-project-read.py
# Erzeugt: 2027-01-02 durch ABSTRACTIONS_MANAGER.py

package require json
package require url
set key [env LINEAR_API]
if {$key eq ""} {
    puts stderr "LINEAR_API is not set in this shell."
    exit 1
}
proc query {document variables} {
    set data [string map -replace "{" "[{" -replace "}" "}]" $document]
    set json_str "{\"query\":$data,\"variables\":$variables}"
    set req [url::open "https://api.linear.app/graphql" -method POST -timeout 30]
    url::set-header $req Authorization $key
    url::set-header $req Content-Type application/json
    url::put $req $json_str
    set response [url::read $req]
    if {$response eq ""} {
        puts stderr "Failed to fetch data."
        exit 1
    }
    set result [json::decode $response]
    if {[llength $result(errors)] > 0} {
        puts stderr [json::encode $result(errors)]
        exit 1
    }
    return [lindex $result data 0]
}
set project_query "query(\$after: String) { projects(first: 100, after: \$after) { nodes { id name slugId url } pageInfo { hasNextPage endCursor } } }"
set cursor ""
set project ""
while 1 {
    set page [query $project_query "{\"after\": \"$cursor\"}"]
    lassign [lindex $page projects 0] nodes pageInfo
    foreach node $nodes {
        if {$node(slugId) eq "d6a29bedb6a1"} {
            set project $node
            break
        }
    }
    if {$project ne "" || [lindex $page pageInfo 0](hasNextPage) eq 0} {
        break
    }
    set cursor [lindex $page pageInfo 0](endCursor)
}
if {$project eq ""} {
    puts stderr "Project d6a29bedb6a1 not found or inaccessible."
    exit 1
}
set issues_query "query(\$id: String!, \$after: String) { project(id: \$id) { issues(first: 100, after: \$after) { nodes { identifier title description url state { name type } } pageInfo { hasNextPage endCursor } } } }"
set cursor ""
set issues {}
while 1 {
    set page [query $issues_query "{\"id\": \"$project(id)\", \"after\": \"$cursor\"}"]
    lappend issues [lindex $page project 0](issues)
    if {[lindex $page pageInfo 0](hasNextPage) eq 0} {
        break
    }
    set cursor [lindex $page pageInfo 0](endCursor)
}
puts [json::encode "{\"project\":$project,\"issues\":$issues}" -indent 2]
