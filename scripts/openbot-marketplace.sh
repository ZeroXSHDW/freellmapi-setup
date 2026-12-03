#!/bin/bash
# OpenBot Agent Marketplace & Plugin System
# Extensible agent framework with custom agents, tools, and skills

set -e

MARKETPLACE_DIR=~/freellmapi-system/openbot/Shared/marketplace
AGENTS_DIR=~/freellmapi-system/openbot/Agents
TOOLS_DIR=~/freellmapi-system/openbot/Shared/tools
SHARED_TOOLS_DIR=~/freellmapi-system/openbot/Shared/tools
SKILLS_DIR=~/freellmapi-system/openbot/Shared/skills
SHARED_SKILLS_DIR=~/freellmapi-system/openbot/Shared/templates/skills

mkdir -p "$MARKETPLACE_DIR"/{agents,tools,skills,registries}
mkdir -p "$TOOLS_DIR"
mkdir -p "$SKILLS_DIR"

usage() {
    cat <<EOF
Usage: $0 <command> [args]

╔═══════════════════════════════════════════════════════════════════╗
║              OpenBot Agent Marketplace & Plugin System             ║
╚═══════════════════════════════════════════════════════════════════╝

Agent Management:
  agent-install <name> [source]  - Install agent from marketplace/registry
  agent-create <name>            - Create custom agent interactively
  agent-publish <name>           - Publish agent to local registry
  agent-list                     - List installed agents
  agent-info <name>              - Show agent details
  agent-remove <name>            - Remove agent

Tool Management:
  tool-create <name>             - Create custom tool
  tool-install <name> [source]   - Install tool
  tool-list                      - List available tools
  tool-test <name>               - Test tool execution

Skill Management:
  skill-create <name>            - Create skill (reusable capability)
  skill-install <name> [source]  - Install skill
  skill-list                     - List skills
  skill-attach <agent> <skill>   - Attach skill to agent

Registry:
  registry-add <name> <url>      - Add agent registry
  registry-list                  - List registries
  registry-search <query>        - Search across registries

Templates:
  template-create <name>         - Create agent template
  template-list                  - List templates
  template-use <template> <name> - Create agent from template

Examples:
  $0 agent-create my-coder
  $0 tool-create shell-exec
  $0 skill-create code-review
  $0 registry-add community https://github.com/user/agents
  $0 agent-install security-auditor community
EOF
}

# ===== Registry Management =====

REGISTRY_FILE="$MARKETPLACE_DIR/registries.json"

registry_add() {
    local name=$1
    local url=$2
    if [[ -z "$name" || -z "$url" ]]; then
        echo "Usage: $0 registry-add <name> <url>"
        exit 1
    fi
    
    python3 <<PYEOF
import json, os
f = '$REGISTRY_FILE'
data = {}
if os.path.exists(f):
    with open(f) as fp:
        data = json.load(fp)
data['$name'] = {'url': '$url', 'added': '$(date -u +%Y-%m-%dT%H:%M:%SZ)'}
with open(f, 'w') as fp:
    json.dump(data, fp, indent=2)
print(f"✅ Added registry: $name -> $url")
PYEOF
}

registry_list() {
    echo "📋 Agent Registries:"
    python3 <<PYEOF
import json, os
f = '$REGISTRY_FILE'
if os.path.exists(f):
    with open(f) as fp:
        data = json.load(fp)
    for name, info in data.items():
        print(f"  {name}: {info['url']} (added: {info['added']})")
else:
    print("  (none)")
PYEOF
}

registry_search() {
    local query=$1
    if [[ -z "$query" ]]; then
        echo "Usage: $0 registry-search <query>"
        exit 1
    fi
    echo "🔍 Searching for: $query"
    # Would search remote registries
    echo "  (Search across registries not yet implemented)"
}

# ===== Agent Templates =====

TEMPLATE_DIR="$MARKETPLACE_DIR/templates"
SHARED_TEMPLATES_DIR=~/freellmapi-system/openbot/Shared/templates/agents

template_create() {
    local name=$1
    if [[ -z "$name" ]]; then
        echo "Usage: $0 template-create <name>"
        exit 1
    fi
    
    mkdir -p "$TEMPLATE_DIR/$name"
    
    cat > "$TEMPLATE_DIR/$name/template.json" <<TMPEOF
{
  "name": "$name",
  "description": "Custom agent template",
  "version": "1.0",
  "author": "$(whoami)",
  "created": "$(date -u +%Y-%m-%dT%H:%M:%SZ)",
  "parameters": [
    {"name": "model", "type": "string", "default": "auto", "description": "Model to use"},
    {"name": "system_prompt", "type": "string", "default": "", "description": "System prompt"}
  ],
  "files": [
    "agent.json.tmpl",
    "system_prompt.tmpl"
  ]
}
TMPEOF
    
    cat > "$TEMPLATE_DIR/$name/agent.json.tmpl" <<TMPEOF
{
  "name": "{{name}}",
  "model": "{{model}}",
  "endpoint": "http://127.0.0.1:3001/v1",
  "system_prompt": "{{system_prompt}}",
  "temperature": 0.3,
  "max_tokens": 8192,
  "tools": [],
  "skills": [],
  "memory_enabled": true,
  "created_at": "$(date -u +%Y-%m-%dT%H:%M:%SZ)"
}
TMPEOF
    
    cat > "$TEMPLATE_DIR/$name/system_prompt.tmpl" <<TMPEOF
You are a {{name}} agent. {{system_prompt}}
TMPEOF
    
    echo "✅ Created template: $name"
    echo "Edit files in: $TEMPLATE_DIR/$name/"
}

template_list() {
    echo "📋 Agent Templates:"
    for d in "$TEMPLATE_DIR"/*/ "$SHARED_TEMPLATES_DIR"/*.yaml; do
        if [[ -d "$d" ]]; then
            name=$(basename "$d")
            desc=$(cat "$d/template.json" 2>/dev/null | python3 -c "import sys,json; d=json.load(sys.stdin); print(d.get('description',''))" 2>/dev/null)
            echo "  $name - $desc"
        elif [[ -f "$d" ]]; then
            name=$(basename "$d" .yaml)
            desc=$(cat "$d" | python3 -c "import sys,yaml; d=yaml.safe_load(sys.stdin); print(d.get('description',''))" 2>/dev/null)
            echo "  $name - $desc"
        fi
    done
}

template_use() {
    local template=$1
    local name=$2
    if [[ -z "$template" || -z "$name" ]]; then
        echo "Usage: $0 template-use <template> <name>"
        exit 1
    fi
    
    template_path="$TEMPLATE_DIR/$template"
    if [[ ! -d "$template_path" ]]; then
        echo "Template not found: $template"
        exit 1
    fi
    
    # Get parameters
    read -p "Model (default: auto): " model
    model=${model:-auto}
    read -p "System prompt: " sysprompt
    
    # Render template
    agent_json=$(cat "$template_path/agent.json.tmpl" | sed "s/{{name}}/$name/g" | sed "s/{{model}}/$model/g" | sed "s/{{system_prompt}}/$sysprompt/g")
    sysprompt_rendered=$(cat "$template_path/system_prompt.tmpl" 2>/dev/null | sed "s/{{name}}/$name/g" | sed "s/{{system_prompt}}/$sysprompt/g")
    
    # Save agent
    echo "$agent_json" > "$AGENTS_DIR/$name.json"
    
    # Save system prompt if separate
    if [[ -n "$sysprompt_rendered" ]]; then
        echo "$sysprompt_rendered" > "$AGENTS_DIR/$name.system_prompt"
    fi
    
    echo "✅ Created agent '$name' from template '$template'"
}

# ===== Custom Agent Creation =====

agent_create() {
    local name=$1
    if [[ -z "$name" ]]; then
        echo "Usage: $0 agent-create <name>"
        exit 1
    fi
    
    echo "🤖 Creating custom agent: $name"
    echo ""
    
    # Interactive configuration
    read -p "Description: " description
    read -p "Model (auto/glm-5.3/gemini-2.5-flash/qwen3-coder-30-a3b-instruct/nemotron-3.5-lightning): " model
    model=${model:-auto}
    read -p "Opencode agent mapping (fast/build/coding/reasoning/vision): " opencode_agent
    opencode_agent=${opencode_agent:-fast}
    read -p "Temperature (0.0-1.0): " temperature
    temperature=${temperature:-0.3}
    read -p "Max tokens: " max_tokens
    max_tokens=${max_tokens:-8192}
    
    echo "Enter system prompt (end with Ctrl+D):"
    system_prompt=$(cat)
    
    # Tools selection
    echo ""
    echo "Available tools:"
    for f in "$TOOLS_DIR"/*.sh; do
        [[ -f "$f" ]] && echo "  $(basename "$f" .sh)"
    done
    read -p "Tools (comma-separated, or 'none'): " tools
    if [[ "$tools" == "none" ]]; then
        tools=""
    fi
    
    # Skills selection
    echo ""
    echo "Available skills:"
    for d in "$SKILLS_DIR"/*/; do
        [[ -d "$d" ]] && echo "  $(basename "$d")"
    done
    read -p "Skills (comma-separated, or 'none'): " skills
    if [[ "$skills" == "none" ]]; then
        skills=""
    fi
    
    # Create agent config
    cat > "$AGENTS_DIR/$name.json" <<AGENTEOF
{
  "name": "$name",
  "description": "$description",
  "model": "$model",
  "opencode_agent": "$opencode_agent",
  "endpoint": "http://127.0.0.1:3001/v1",
  "system_prompt": "$system_prompt",
  "temperature": $temperature,
  "max_tokens": $max_tokens,
  "tools": [$(echo "$tools" | sed 's/[^,]*/"&"/g')],
  "skills": [$(echo "$skills" | sed 's/[^,]*/"&"/g')],
  "memory_enabled": true,
  "created_at": "$(date -u +%Y-%m-%dT%H:%M:%SZ)",
  "author": "$(whoami)"
}
AGENTEOF
    
    echo "✅ Created agent: $name"
    echo "Config: $AGENTS_DIR/$name.json"
}

agent_info() {
    local name=$1
    if [[ -z "$name" ]]; then
        echo "Usage: $0 agent-info <name>"
        exit 1
    fi
    
    config_file="$AGENTS_DIR/$name.json"
    if [[ -f "$config_file" ]]; then
        cat "$config_file" | python3 -m json.tool
    else
        echo "Agent not found: $name"
    fi
}

agent_list() {
    echo "🤖 Installed Agents:"
    for f in "$AGENTS_DIR"/*.json; do
        if [[ -f "$f" ]]; then
            name=$(basename "$f" .json)
            desc=$(cat "$f" | python3 -c "import sys,json; d=json.load(sys.stdin); print(d.get('description', d.get('model','')))" 2>/dev/null)
            model=$(cat "$f" | python3 -c "import sys,json; d=json.load(sys.stdin); print(d.get('model',''))" 2>/dev/null)
            opencode_agent=$(cat "$f" | python3 -c "import sys,json; d=json.load(sys.stdin); print(d.get('opencode_agent',''))" 2>/dev/null)
            echo "  $name ($model) -> opencode:$opencode_agent"
            echo "    $desc"
        fi
    done
}

agent_remove() {
    local name=$1
    if [[ -z "$name" ]]; then
        echo "Usage: $0 agent-remove <name>"
        exit 1
    fi
    
    rm -f "$AGENTS_DIR/$name.json" "$AGENTS_DIR/$name.system_prompt"
    echo "✅ Removed agent: $name"
}

# ===== Tool Management =====

tool_create() {
    local name=$1
    if [[ -z "$name" ]]; then
        echo "Usage: $0 tool-create <name>"
        exit 1
    fi
    
    echo "🔧 Creating tool: $name"
    read -p "Description: " description
    read -p "Command (use \$ARGS for arguments): " command
    
    cat > "$TOOLS_DIR/$name.sh" <<TOOLEOF
#!/bin/bash
# Tool: $name
# Description: $description

set -e

ARGS="\$*"

$command
TOOLEOF
    
    chmod +x "$TOOLS_DIR/$name.sh"
    
    # Create manifest
    cat > "$TOOLS_DIR/$name.json" <<TOOLEOF
{
  "name": "$name",
  "description": "$description",
  "command": "$command",
  "created": "$(date -u +%Y-%m-%dT%H:%M:%SZ)",
  "author": "$(whoami)"
}
TOOLEOF
    
    echo "✅ Created tool: $name"
    echo "File: $TOOLS_DIR/$name.sh"
}

tool_list() {
    echo "🔧 Available Tools:"
    for f in "$TOOLS_DIR"/*.json "$SHARED_TOOLS_DIR"/*.sh; do
        if [[ -f "$f" ]]; then
            if [[ "$f" == *.json ]]; then
                name=$(basename "$f" .json)
                desc=$(cat "$f" | python3 -c "import sys,json; d=json.load(sys.stdin); print(d.get('description',''))" 2>/dev/null)
            else
                name=$(basename "$f" .sh)
                desc=$(head -5 "$f" | grep -E '^# Description:' | sed 's/^# Description: //')
            fi
            echo "  $name - $desc"
        fi
    done
}

tool_test() {
    local name=$1
    shift
    if [[ -z "$name" ]]; then
        echo "Usage: $0 tool-test <name> [args]"
        exit 1
    fi
    
    tool_file="$TOOLS_DIR/$name.sh"
    if [[ ! -f "$tool_file" ]]; then
        echo "Tool not found: $name"
        exit 1
    fi
    
    echo "🧪 Testing tool: $name"
    bash "$tool_file" "$@"
}

# ===== Skill Management =====

skill_create() {
    local name=$1
    if [[ -z "$name" ]]; then
        echo "Usage: $0 skill-create <name>"
        exit 1
    fi
    
    skill_dir="$SKILLS_DIR/$name"
    mkdir -p "$skill_dir"
    
    echo "🎯 Creating skill: $name"
    read -p "Description: " description
    read -p "Type (prompt/tool/workflow/mcp): " type
    type=${type:-prompt}
    
    case "$type" in
        prompt)
            echo "Enter skill prompt (end with Ctrl+D):"
            prompt=$(cat)
            cat > "$skill_dir/prompt.txt" <<SKLEOF
$prompt
SKLEOF
            ;;
        tool)
            read -p "Tool command: " command
            cat > "$skill_dir/tool.sh" <<SKLEOF
#!/bin/bash
$command
SKLEOF
            chmod +x "$skill_dir/tool.sh"
            ;;
        workflow)
            read -p "Workflow file (relative to skills dir): " workflow
            cp "$workflow" "$skill_dir/workflow.yaml"
            ;;
        mcp)
            read -p "MCP server name: " mcp_name
            cat > "$skill_dir/mcp.json" <<SKLEOF
{"server": "$mcp_name"}
SKLEOF
            ;;
    esac
    
    cat > "$skill_dir/skill.json" <<SKLEOF
{
  "name": "$name",
  "description": "$description",
  "type": "$type",
  "created": "$(date -u +%Y-%m-%dT%H:%M:%SZ)",
  "author": "$(whoami)"
}
SKLEOF
    
    echo "✅ Created skill: $name"
}

skill_list() {
    echo "🎯 Available Skills:"
    for d in "$SKILLS_DIR"/*/ "$SHARED_SKILLS_DIR"/*.yaml; do
        if [[ -d "$d" ]]; then
            name=$(basename "$d")
            desc=$(cat "$d/skill.json" 2>/dev/null | python3 -c "import sys,json; d=json.load(sys.stdin); print(d.get('description',''))" 2>/dev/null)
            type=$(cat "$d/skill.json" 2>/dev/null | python3 -c "import sys,json; d=json.load(sys.stdin); print(d.get('type',''))" 2>/dev/null)
            echo "  $name [$type] - $desc"
        elif [[ -f "$d" ]]; then
            name=$(basename "$d" .yaml)
            desc=$(cat "$d" | python3 -c "import sys,yaml; d=yaml.safe_load(sys.stdin); print(d.get('description',''))" 2>/dev/null)
            type=$(cat "$d" | python3 -c "import sys,yaml; d=yaml.safe_load(sys.stdin); print(d.get('category',''))" 2>/dev/null)
            echo "  $name [$type] - $desc"
        fi
    done
}

skill_attach() {
    local agent=$1
    local skill=$2
    if [[ -z "$agent" || -z "$skill" ]]; then
        echo "Usage: $0 skill-attach <agent> <skill>"
        exit 1
    fi
    
    config_file="$AGENTS_DIR/$agent.json"
    skill_dir="$SKILLS_DIR/$skill"
    
    if [[ ! -f "$config_file" ]]; then
        echo "Agent not found: $agent"
        exit 1
    fi
    if [[ ! -d "$skill_dir" ]]; then
        echo "Skill not found: $skill"
        exit 1
    fi
    
    python3 <<PYEOF
import json
with open('$config_file', 'r') as f:
    config = json.load(f)

skills = config.get('skills', [])
if '$skill' not in skills:
    skills.append('$skill')
    config['skills'] = skills
    with open('$config_file', 'w') as f:
        json.dump(config, f, indent=2)
    print(f"✅ Attached skill '$skill' to agent '$agent'")
else:
    print(f"Skill already attached")
PYEOF
}

# ===== Main =====

case "${1:-}" in
    # Registry
    registry-add) registry_add "$2" "$3" ;;
    registry-list) registry_list ;;
    registry-search) registry_search "$2" ;;
    
    # Templates
    template-create) template_create "$2" ;;
    template-list) template_list ;;
    template-use) template_use "$2" "$3" ;;
    
    # Agents
    agent-create) agent_create "$2" ;;
    agent-info) agent_info "$2" ;;
    agent-list) agent_list ;;
    agent-remove) agent_remove "$2" ;;
    
    # Tools
    tool-create) tool_create "$2" ;;
    tool-list) tool_list ;;
    tool-test) tool_test "$2" "${@:3}" ;;
    
    # Skills
    skill-create) skill_create "$2" ;;
    skill-list) skill_list ;;
    skill-attach) skill_attach "$2" "$3" ;;
    
    *) usage; exit 1 ;;
esac