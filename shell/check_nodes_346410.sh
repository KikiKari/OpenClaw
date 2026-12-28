#!/usr/bin/env bash
# abstraction-provenance: {"artifact_sha256": "793af142a60771e6501072ba17bdf1da0b340e52f077bf9a2ddc0ceb32278381", "source_sha256": "346410da3c81dbcb8b9af0c9eb9c7f689cacedfa73123affe743e6334789d4ed", "target_language": "shell"}
# check_nodes.py — portiert nach shell
# Quelle: python, workspace@local:skills/multi-nodes-utils/scripts/check_nodes.py
# Erzeugt: 2026-12-28 durch ABSTRACTIONS_MANAGER.py

set -euo pipefail

# Node-Status Checker - Prüft Verfügbarkeit aller Nodes

# Node-Konfiguration (sollte aus config file geladen werden)
declare -A NODES=(
    ["node1"]="always_available:true capacity:medium priority:3 description:Gateway"
    ["node2"]="always_available:false capacity:high priority:1 description:ARM Server"
    ["node3"]="always_available:false capacity:medium priority:4 description:AMD Server"
    ["node4"]="always_available:false capacity:low priority:5 device:Redmi Note 11S"
    ["node5"]="always_available:false capacity:high priority:2 device:openclaw-node5-abstractions (Lenovo)"
    ["node6"]="always_available:false device:Lenovo (Docker)"
)

declare -A NODE_NAMES=(
    ["node2"]="openclaw-node2 arm64-node v2202604104722449961 v2202604104722449961.taild25fea.ts.net 100.82.198.122"
    ["node3"]="openclaw-node3 openclaw-node3.taild25fea.ts.net 100.73.154.125"
    ["node4"]="openclaw-node4 redmi-note-11s redmi-note-11s.taild25fea.ts.net 100.94.134.39"
    ["node5"]="openclaw-node5-abstractions 7d874bdba2feb66572397b38f6749ac5f910c1e3ba28f85c27929a3ad9103202"
    ["node6"]="openclaw-node6"
)

# Hilfsfunktion: Wert aus NODES-Zeichenkette extrahieren
get_node_config() {
    local node_id="$1"
    local key="$2"
    local config="${NODES[$node_id]}"
    local value=""
    
    # Zerlege in Schlüssel-Wert-Paare
    IFS=' ' read -ra pairs <<< "$config"
    for pair in "${pairs[@]}"; do
        local k="${pair%%:*}"
        local v="${pair#*:}"
        if [[ "$k" == "$key" ]]; then
            value="$v"
            break
        fi
    done
    echo "$value"
}

# Hilfsfunktion: Prüft, ob ein String in einer Liste enthalten ist
contains_word() {
    local word="$1"
    shift
    for item in "$@"; do
        if [[ "${item,,}" == "${word,,}" ]]; then
            return 0
        fi
    done
    return 1
}

# Hilfsfunktion: Extrahiert JSON-Werte mit grep/sed (ohne jq)
extract_json_value() {
    local json="$1"
    local key="$2"
    # Extrahiere den Wert für den gegebenen Schlüssel
    echo "$json" | grep -oP "\"$key\"\\s*:\\s*\"\\K[^\"]*" | head -n1
}

# Hilfsfunktion: Extrahiert boolesche Werte aus JSON
extract_json_bool() {
    local json="$1"
    local key="$2"
    local value
    value=$(echo "$json" | grep -oP "\"$key\"\\s*:\\s*\\K(true|false)" | head -n1)
    if [[ "$value" == "true" ]]; then
        echo "true"
    else
        echo "false"
    fi
}

fetch_node_status() {
    # Return mapped OpenClaw connection states; empty string indicates lookup failure.
    local result
    local payload
    local nodes_json
    local i
    local item
    local connected
    local display_name
    local node_id
    local remote_ip
    local names
    local node
    local aliases
    local alias
    
    # Initialisiere Status als false für alle Nodes
    declare -A states
    for node in "${!NODE_NAMES[@]}"; do
        states[$node]="false"
    done
    
    # Rufe openclaw nodes status ab
    if ! result=$(timeout 10 openclaw nodes status --json 2>/dev/null); then
        echo ""
        return
    fi
    
    # Prüfe, ob JSON gültig ist
    if ! echo "$result" | grep -q "nodes"; then
        echo ""
        return
    fi
    
    # Extrahiere die Nodes-Liste
    nodes_json=$(echo "$result" | grep -oP '\[\s*\{.*\}\s*\]' | head -n1)
    
    # Wenn keine Liste gefunden wurde, versuche Array-ähnliche Struktur
    if [[ -z "$nodes_json" ]]; then
        # Versuche alternative Extraktion
        nodes_json=$(echo "$result" | sed -n '/"nodes":\s*\[/,/\]/p' | head -n100)
        if [[ -z "$nodes_json" ]]; then
            echo ""
            return
        fi
    fi
    
    # Iteriere über die Nodes (sehr einfach: pro "connected"-Feld prüfen)
    # Da wir keine echte JSON-Bibliothek haben, parsen wir grob
    local temp_file
    temp_file=$(mktemp)
    echo "$nodes_json" > "$temp_file"
    
    # Extrahiere alle Node-Objekte (vereinfacht: pro "connected"-Eintrag)
    local node_count
    node_count=$(grep -o '"connected"' "$temp_file" | wc -l)
    
    for ((i=0; i<node_count; i++)); do
        # Extrahiere das nächste Node-Objekt (sehr vereinfacht)
        # Wir extrahieren den nächsten Abschnitt bis zum nächsten "connected"-Feld
        local node_block
        node_block=$(sed -n '/{/,/}/p' "$temp_file" | head -n20)
        
        # Extrahiere Werte
        connected=$(extract_json_bool "$node_block" "connected")
        display_name=$(extract_json_value "$node_block" "displayName")
        node_id=$(extract_json_value "$node_block" "nodeId")
        remote_ip=$(extract_json_value "$node_block" "remoteIp")
        
        # Wenn verbunden, prüfen wir die Aliase
        if [[ "$connected" == "true" ]]; then
            # Erstelle Liste aller Namen (in Kleinbuchstaben)
            names=""
            [[ -n "$display_name" ]] && names="$names ${display_name,,}"
            [[ -n "$node_id" ]] && names="$names ${node_id,,}"
            [[ -n "$remote_ip" ]] && names="$names ${remote_ip,,}"
            
            # Prüfe jeden Node
            for node in "${!NODE_NAMES[@]}"; do
                if [[ "${states[$node]}" == "false" ]]; then
                    aliases=(${NODE_NAMES[$node]})
                    for alias in "${aliases[@]}"; do
                        if contains_word "$alias" $names; then
                            states[$node]="true"
                            break
                        fi
                    done
                fi
            done
        fi
    done
    
    rm -f "$temp_file"
    
    # node1 ist immer online (erfolgreiche Gateway-Statusanfrage)
    states["node1"]="true"
    
    # Ausgabe als JSON-ähnliche Zeichenkette: node1:true node2:false ...
    for node in "${!states[@]}"; do
        echo "$node:${states[$node]}"
    done
}

check_node_status() {
    local node_id="$1"
    local states_str="$2"
    
    # Wenn states_str leer ist, rufe fetch_node_status auf
    if [[ -z "$states_str" ]]; then
        states_str=$(fetch_node_status)
    fi
    
    # Wenn fetch_node_status fehlgeschlagen ist
    if [[ -z "$states_str" ]]; then
        echo "{\"id\": \"$node_id\", \"online\": false, \"available\": false, \"response\": \"Status unbekannt\"}"
        return
    fi
    
    # Suche den Status für diesen Node
    local online="false"
    while IFS=: read -r n s; do
        if [[ "$n" == "$node_id" ]]; then
            online="$s"
            break
        fi
    done <<< "$states_str"
    
    local response
    if [[ "$online" == "true" ]]; then
        response="Verbunden"
    else
        response="Nicht verbunden"
    fi
    
    echo "{\"id\": \"$node_id\", \"online\": $online, \"available\": $online, \"response\": \"$response\"}"
}

print_table() {
    local nodes_json="$1"
    
    echo ""
    echo "=========================================================================================="
    printf "%-8s %-12s %-12s %-10s %-10s %s\n" "Node" "Status" "Verfügbar" "Kapazität" "Priorität" "Gerät/Beschreibung"
    echo "=========================================================================================="
    
    # Parse nodes_status JSON
    local node_ids
    node_ids=$(echo "$nodes_json" | grep -oP '"id":\s*"\K[^"]+' | sort)
    
    for node_id in $node_ids; do
        # Extrahiere Status für diesen Node
        local status_json
        status_json=$(echo "$nodes_json" | grep -A5 "\"id\": \"$node_id\"" | head -n6)
        
        local online
        online=$(echo "$status_json" | grep -oP '"online":\s*\K(true|false)')
        
        local status_icon
        if [[ "$online" == "true" ]]; then
            status_icon="🟢 Online"
        else
            status_icon="🔴 Offline"
        fi
        
        local avail_icon
        if [[ "$online" == "true" ]]; then
            avail_icon="✅ Ja"
        else
            avail_icon="❌ Nein"
        fi
        
        local capacity
        capacity=$(get_node_config "$node_id" "capacity")
        [[ -z "$capacity" ]] && capacity="unknown"
        
        local priority
        priority=$(get_node_config "$node_id" "priority")
        [[ -z "$priority" ]] && priority="-"
        
        local device
        device=$(get_node_config "$node_id" "device")
        if [[ -z "$device" ]]; then
            device=$(get_node_config "$node_id" "description")
        fi
        
        printf "%-8s %-12s %-12s %-10s %-10s %s\n" "$node_id" "$status_icon" "$avail_icon" "$capacity" "$priority" "$device"
    done
    
    echo "=========================================================================================="
    printf "\nGeprüft am: %s\n" "$(date '+%Y-%m-%d %H:%M:%S')"
}

print_json() {
    local nodes_json="$1"
    local timestamp
    timestamp=$(date -Iseconds)
    
    echo "{"
    echo "  \"timestamp\": \"$timestamp\","
    echo "  \"nodes\": {"
    
    local node_ids
    node_ids=$(echo "$nodes_json" | grep -oP '"id":\s*"\K[^"]+' | sort)
    local count
    count=$(echo "$node_ids" | wc -l)
    local i=0
    
    for node_id in $node_ids; do
        ((i++))
        # Extrahiere Status für diesen Node
        local status_json
        status_json=$(echo "$nodes_json" | grep -A5 "\"id\": \"$node_id\"" | head -n6)
        
        # Extrahiere config
        local config_json
        config_json="{"
        local capacity
        capacity=$(get_node_config "$node_id" "capacity")
        [[ -n "$capacity" ]] && config_json="$config_json \"capacity\": \"$capacity\","
        local priority
        priority=$(get_node_config "$node_id" "priority")
        [[ -n "$priority" ]] && config_json="$config_json \"priority\": \"$priority\","
        local device
        device=$(get_node_config "$node_id" "device")
        [[ -n "$device" ]] && config_json="$config_json \"device\": \"$device\","
        local description
        description=$(get_node_config "$node_id" "description")
        [[ -n "$description" ]] && config_json="$config_json \"description\": \"$description\","
        local always_available
        always_available=$(get_node_config "$node_id" "always_available")
        [[ -n "$always_available" ]] && config_json="$config_json \"always_available\": $always_available,"
        
        # Entferne letztes Komma und schließe
        config_json="${config_json%,}"
        config_json="$config_json }"
        
        # Format status_json für JSON
        local status_formatted
        status_formatted=$(echo "$status_json" | sed 's/^\s*//' | tr '\n' ' ' | sed 's/\s\+/ /g')
        
        if [[ $i -lt $count ]]; then
            echo "    \"$node_id\": {"
            echo "      \"status\": $status_formatted,"
            echo "      \"config\": $config_json"
            echo "    },"
        else
            echo "    \"$node_id\": {"
            echo "      \"status\": $status_formatted,"
            echo "      \"config\": $config_json"
            echo "    }"
        fi
    done
    
    echo "  }"
    echo "}"
}

main() {
    # Argumente parsen
    local format="table"
    local save_file=""
    
    while [[ $# -gt 0 ]]; do
        case "$1" in
            --format|-f)
                format="$2"
                shift 2
                ;;
            --save|-s)
                save_file="$2"
                shift 2
                ;;
            *)
                shift
                ;;
        esac
    done
    
    echo "🔍 Prüfe Node-Status..."
    
    # Prüfe alle Nodes
    local nodes_status="[]"
    local node_ids
    node_ids=$(echo "${!NODES[@]}" | tr ' ' '\n' | sort)
    
    for node_id in $node_ids; do
        echo -n "  → $node_id... "
        local status
        status=$(check_node_status "$node_id")
        
        # Füge zum Array hinzu
        if [[ "$nodes_status" == "[]" ]]; then
            nodes_status="[$status"
        else
            nodes_status="$nodes_status, $status"
        fi
        
        # Prüfe online-Status für Ausgabe
        local online
        online=$(echo "$status" | grep -oP '"online":\s*\K(true|false)')
        if [[ "$online" == "true" ]]; then
            echo "✓"
        else
            echo "✗"
        fi
    done
    
    if [[ "$nodes_status" != "[]" ]]; then
        nodes_status="$nodes_status]"
    fi
    
    # Ausgabe
    if [[ "$format" == "table" ]]; then
        print_table "$nodes_status"
    else
        print_json "$nodes_status"
    fi
    
    # Speichern
    if [[ -n "$save_file" ]]; then
        local timestamp
        timestamp=$(date -Iseconds)
        local output_json
        output_json="{"
        output_json="$output_json \"timestamp\": \"$timestamp\","
        output_json="$output_json \"nodes\": {"
        
        # Extrahiere node_ids aus nodes_status
        local node_ids
        node_ids=$(echo "$nodes_status" | grep -oP '"id":\s*"\K[^"]+' | sort)
        local count
        count=$(echo "$node_ids" | wc -l)
        local i=0
        
        for node_id in $node_ids; do
            ((i++))
            # Extrahiere Status für diesen Node
            local status_json
            status_json=$(echo "$nodes_status" | grep -A5 "\"id\": \"$node_id\"" | head -n6)
            
            if [[ $i -lt $count ]]; then
                output_json="$output_json \"$node_id\": $status_json,"
            else
                output_json="$output_json \"$node_id\": $status_json"
            fi
        done
        
        output_json="$output_json }"
        output_json="$output_json }"
        
        echo "$output_json" > "$save_file"
        echo ""
        echo "💾 Gespeichert: $save_file"
    fi
    
    # Zusammenfassung
    local online_count
    online_count=$(echo "$nodes_status" | grep -oP '"online":\s*true' | wc -l)
    local total_count
    total_count=$(echo "$nodes_status" | grep -oP '"id":' | wc -l)
    
    echo ""
    echo "📊 Zusammenfassung: $online_count/$total_count Nodes online"
}

main "$@"
