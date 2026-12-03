#!/bin/bash
# Unified Agent Registry Manager
# Single source of truth for agents across opencode and openbot

set -e

REGISTRY_DIR=~/freellmapi-system/openbot/Shared/registry
OPENCODE_DIR=~/.config/opencode
OPENBOT_DIR=~/freellmapi-system/openbot

usage() {
    cat <<EOF
Unified Agent Registry

Usage: $0 <command> [args]

Commands:
  register <agent.json>        - Register agent from JSON definition
  create <name>                - Create new agent interactively
  list [type]                  - List agents (opencode|openbot|unified|all)
  get <name>                   - Get agent definition
  sync                         - Sync agents to opencode and openbot
  validate <name>              - Validate agent definition
  export <name> [format]       - Export agent (opencode|openbot|unified)
  template <name>              - Create from template
  search <capability>          - Find agents by capability
  remove <name>                - Remove agent
  diff                         - Show differences between systems

Agent JSON Schema:
  See $REGISTRY_DIR/agent.schema.json

Examples:
  $0 register my-agent.json
  $0 create senior-architect
  $0 list unified
  $0 sync
  $0 export researcher opencode
EOF
}

validate_agent() {
    local agent_file=$1
    python3 -c "
import json, jsonschema
with open('$REGISTRY_DIR/agent.schema.json') as f:
    schema = json.load(f)
with open('$agent_file') as f:
    agent = json.load(f)
try:
    jsonschema.validate(agent, schema)
    print('✅ Valid agent definition')
except jsonschema.ValidationError as e:
    print(f'❌ Validation error: {e.message}')
    exit(1)
"
}

register_agent() {
    local agent_file=$1
    if [[ ! -f "$agent_file" ]]; then
        echo "File not found: $agent_file"
        exit 1
    fi
    
    validate_agent "$agent_file"
    
    local name=$(cat "$agent_file" | python3 -c "import sys,json; print(json.load(sys.stdin)['name'])")
    cp "$agent_file" "$REGISTRY_DIR/agents/$name.json"
    echo "✅ Registered agent: $name"
}

create_agent() {
    local name=$1
    if [[ -z "$name" ]]; then
        echo "Usage: $0 create <name>"
        exit 1
    fi
    
    local agent_file="$REGISTRY_DIR/agents/$name.json"
    if [[ -f "$agent_file" ]]; then
        echo "Agent exists: $name"
        exit 1
    fi
    
    cat > "$agent_file" <<EOF
{
  "name": "$name",
  "description": "Auto-generated agent - edit this file",
  "type": "unified",
  "version": "1.0.0",
  "author": "FreeLLMAPI",
  "license": "MIT",
  "tags": [],
  "capabilities": ["coding"],
  "model_preferences": {
    "primary": "freellmapi/auto",
    "reasoning": "freellmapi/auto",
    "fallback": ["freellmapi/qwen3.8-27b", "freellmapi/nemotron-3.5-lightning"]
  },
  "tools": ["shell-exec", "file-read", "file-write", "code-search"],
  "prompts": {
    "system": "You are a helpful AI assistant."
  },
  "parameters": {},
  "opencode_config": {
    "agent_name": "$name",
    "model": "freellmapi/auto",
    "tools": ["read", "write", "edit", "bash", "grep", "glob"]
  },
  "openbot_config": {
    "agent_id": "$name",
    "system_prompt": "You are a helpful AI assistant.",
    "skills": []
  }
}
EOF
    echo "✅ Created agent template: $agent_file"
    echo "Edit this file to customize the agent"
}

list_agents() {
    local filter="${1:-all}"
    echo "📋 Registered Agents:"
    for f in "$REGISTRY_DIR/agents"/*.json; do
        if [[ -f "$f" ]]; then
            local name=$(basename "$f" .json)
            local type=$(cat "$f" | python3 -c "import sys,json; print(json.load(sys.stdin).get('type','unknown'))")
            local desc=$(cat "$f" | python3 -c "import sys,json; print(json.load(sys.stdin).get('description',''))")
            local caps=$(cat "$f" | python3 -c "import sys,json; d=json.load(sys.stdin); print(', '.join(d.get('capabilities',[])))")
            
            if [[ "$filter" == "all" ]] || [[ "$filter" == "$type" ]]; then
                echo "  $name ($type) - $desc"
                echo "    Capabilities: $caps"
            fi
        fi
    done
}

get_agent() {
    local name=$1
    local agent_file="$REGISTRY_DIR/agents/$name.json"
    if [[ ! -f "$agent_file" ]]; then
        echo "Agent not found: $name"
        exit 1
    fi
    cat "$agent_file" | python3 -m json.tool
}

sync_to_opencode() {
    echo "🔄 Syncing agents to opencode..."
    
    # Read opencode config
    local config_file="$OPENCODE_DIR/opencode.json"
    if [[ ! -f "$config_file" ]]; then
        echo "Opencode config not found: $config_file"
        return 1
    fi
    
    # Generate agent configs for opencode
    local temp_dir=$(mktemp -d)
    for f in "$REGISTRY_DIR/agents"/*.json; do
        if [[ -f "$f" ]]; then
            local name=$(basename "$f" .json)
            local type=$(cat "$f" | python3 -c "import sys,json; print(json.load(sys.stdin).get('type',''))")
            
            if [[ "$type" == "opencode" ]] || [[ "$type" == "unified" ]]; then
                local oc_name=$(cat "$f" | python3 -c "import sys,json; d=json.load(sys.stdin); print(d.get('opencode_config',{}).get('agent_name', d['name']))")
                local model=$(cat "$f" | python3 -c "import sys,json; d=json.load(sys.stdin); print(d.get('opencode_config',{}).get('model', d.get('model_preferences',{}).get('primary','freellmapi/auto')))")
                local tools=$(cat "$f" | python3 -c "import sys,json; d=json.load(sys.stdin); import json as j; print(j.dumps(d.get('opencode_config',{}).get('tools', ['read','write','edit','bash','grep','glob'])))")
                
                cat > "$temp_dir/$oc_name.json" <<EOF
{
  "name": "$oc_name",
  "model": "$model",
  "tools": $tools,
  "description": "$(cat "$f" | python3 -c "import sys,json; print(json.load(sys.stdin).get('description',''))" | sed 's/"/\\"/g')"
}
EOF
            fi
        fi
    done
    
    echo "Generated opencode agent configs in $temp_dir"
    echo "Manual step: Add these to $config_file under 'agents' section"
}

sync_to_openbot() {
    echo "🔄 Syncing agents to openbot..."
    
    local agents_dir="$OPENBOT_DIR/Agents"
    mkdir -p "$agents_dir"
    
    for f in "$REGISTRY_DIR/agents"/*.json; do
        if [[ -f "$f" ]]; then
            local name=$(basename "$f" .json)
            local type=$(cat "$f" | python3 -c "import sys,json; print(json.load(sys.stdin).get('type',''))")
            
            if [[ "$type" == "openbot" ]] || [[ "$type" == "unified" ]]; then
                local ob_id=$(cat "$f" | python3 -c "import sys,json; d=json.load(sys.stdin); print(d.get('openbot_config',{}).get('agent_id', d['name']))")
                local system_prompt=$(cat "$f" | python3 -c "import sys,json; d=json.load(sys.stdin); print(d.get('openbot_config',{}).get('system_prompt', d.get('prompts',{}).get('system','')))")
                local skills=$(cat "$f" | python3 -c "import sys,json; d=json.load(sys.stdin); import json as j; print(j.dumps(d.get('openbot_config',{}).get('skills', [])))")
                local model=$(cat "$f" | python3 -c "import sys,json; d=json.load(sys.stdin); print(d.get('model_preferences',{}).get('primary','freellmapi/auto'))")
                local desc=$(cat "$f" | python3 -c "import sys,json; print(json.load(sys.stdin).get('description',''))")
                local caps=$(cat "$f" | python3 -c "import sys,json; d=json.load(sys.stdin); import json as j; print(j.dumps(d.get('capabilities',[])))")
                
                cat > "$agents_dir/$ob_id.json" <<EOF
{
  "name": "$ob_id",
  "model": "$model",
  "system_prompt": "$(echo "$system_prompt" | sed 's/"/\\\\"/g' | sed ':a;N;$!ba;s/\\n/\\\\n/g')",
  "skills": $skills,
  "description": "$(echo "$desc" | sed 's/"/\\\\"/g')",
  "capabilities": $caps
}
EOF
                echo "  ✅ Synced: $ob_id"
            fi
        fi
    done
}

sync_all() {
    sync_to_opencode
    sync_to_openbot
    echo "✅ Sync complete"
}

export_agent() {
    local name=$1
    local format="${2:-unified}"
    local agent_file="$REGISTRY_DIR/agents/$name.json"
    
    if [[ ! -f "$agent_file" ]]; then
        echo "Agent not found: $name"
        exit 1
    fi
    
    case "$format" in
        opencode)
            cat "$agent_file" | python3 -c "
import sys,json
d=json.load(sys.stdin)
oc = d.get('opencode_config',{})
print(json.dumps({
    'name': oc.get('agent_name', d['name']),
    'model': oc.get('model', d.get('model_preferences',{}).get('primary','freellmapi/auto')),
    'tools': oc.get('tools', ['read','write','edit','bash','grep','glob']),
    'description': d.get('description','')
}, indent=2))
"
            ;;
        openbot)
            cat "$agent_file" | python3 -c "
import sys,json
d=json.load(sys.stdin)
ob = d.get('openbot_config',{})
print(json.dumps({
    'name': ob.get('agent_id', d['name']),
    'model': d.get('model_preferences',{}).get('primary','freellmapi/auto'),
    'system_prompt': ob.get('system_prompt', d.get('prompts',{}).get('system','')),
    'skills': ob.get('skills', []),
    'description': d.get('description',''),
    'capabilities': d.get('capabilities',[])
}, indent=2))
"
            ;;
        unified|*)
            cat "$agent_file" | python3 -m json.tool
            ;;
    esac
}

search_agents() {
    local capability=$1
    if [[ -z "$capability" ]]; then
        echo "Usage: $0 search <capability>"
        exit 1
    fi
    
    echo "🔍 Agents with capability: $capability"
    for f in "$REGISTRY_DIR/agents"/*.json; do
        if [[ -f "$f" ]]; then
            local name=$(basename "$f" .json)
            local caps=$(cat "$f" | python3 -c "import sys,json; d=json.load(sys.stdin); print(' '.join(d.get('capabilities',[])))")
            if [[ "$caps" == *"$capability"* ]]; then
                local desc=$(cat "$f" | python3 -c "import sys,json; print(json.load(sys.stdin).get('description',''))")
                echo "  $name - $desc"
            fi
        fi
    done
}

diff_systems() {
    echo "🔍 Differences between opencode and openbot agents:"
    
    # Get opencode agents
    local oc_agents=()
    if [[ -f "$OPENCODE_DIR/opencode.json" ]]; then
        oc_agents=($(cat "$OPENCODE_DIR/opencode.json" | python3 -c "
import sys,json
d=json.load(sys.stdin)
for k in d.get('agents',{}):
    print(k)
"))
    fi
    
    # Get openbot agents
    local ob_agents=()
    for f in "$OPENBOT_DIR/Agents"/*.json; do
        if [[ -f "$f" ]]; then
            ob_agents+=($(basename "$f" .json))
        fi
    done
    
    # Get registry agents
    local reg_agents=()
    for f in "$REGISTRY_DIR/agents"/*.json; do
        if [[ -f "$f" ]]; then
            reg_agents+=($(basename "$f" .json))
        fi
    done
    
    echo "  Opencode agents: ${#oc_agents[@]} - ${oc_agents[*]}"
    echo "  OpenBot agents: ${#ob_agents[@]} - ${ob_agents[*]}"
    echo "  Registry agents: ${#reg_agents[@]} - ${reg_agents[*]}"
    
    # Find missing
    for a in "${reg_agents[@]}"; do
        if [[ ! " ${oc_agents[*]} " =~ " ${a} " ]]; then
            echo "  ⚠️  Missing in opencode: $a"
        fi
        if [[ ! " ${ob_agents[*]} " =~ " ${a} " ]]; then
            echo "  ⚠️  Missing in openbot: $a"
        fi
    done
}

case "${1:-}" in
    register) register_agent "$2" ;;
    create) create_agent "$2" ;;
    list) list_agents "$2" ;;
    get) get_agent "$2" ;;
    sync) sync_all ;;
    validate) validate_agent "$2" ;;
    export) export_agent "$2" "$3" ;;
    template) 
        local template=$2
        local name=$3
        if [[ -z "$template" || -z "$name" ]]; then
            echo "Usage: $0 template <template> <name>"
            exit 1
        fi
        cp "$REGISTRY_DIR/templates/$template.json" "$REGISTRY_DIR/agents/$name.json"
        echo "✅ Created $name from template $template"
        ;;
    search) search_agents "$2" ;;
    remove) 
        local name=$2
        rm -f "$REGISTRY_DIR/agents/$name.json"
        echo "✅ Removed agent: $name"
        ;;
    diff) diff_systems ;;
    *) usage; exit 1 ;;
esac