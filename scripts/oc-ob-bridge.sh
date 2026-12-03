#!/bin/bash
# Opencode-OpenBot Bridge
# Run opencode agents as workflow steps in openbot

set -e

BRIDGE_DIR=~/freellmapi-system/openbot/Shared/bridge
mkdir -p "$BRIDGE_DIR"/{workflows,agents,results}

# Run opencode agent and capture output for openbot workflow
run_opencode_agent() {
    local agent=$1
    local prompt=$2
    local model=${3:-"freellmapi/auto"}
    local timeout=${4:-300}
    
    local run_id="oc_$(date +%s)_$$"
    local result_file="$BRIDGE_DIR/results/${run_id}.json"
    
    echo "🔄 Running opencode agent: $agent (run: $run_id)"
    
    local output
    local error
    local exit_code
    
    output=$(timeout "$timeout" opencode run --pure --agent "$agent" -m "$model" "$prompt" 2>&1) || {
        exit_code=$?
        error="$output"
        output=""
    }
    exit_code=${exit_code:-0}
    
    python3 <<PYEOF
import json, os, sys
result = {
    "run_id": "$run_id",
    "agent": "$agent",
    "model": "$model",
    "prompt": """$prompt""",
    "output": """$output""",
    "error": """$error""",
    "exit_code": $exit_code,
    "timestamp": "$(date -u +%Y-%m-%dT%H:%M:%SZ)",
    "system": "opencode"
}
with open('$result_file', 'w') as f:
    json.dump(result, f, indent=2)
print(f"Result saved: $result_file")
PYEOF
    
    if [[ $exit_code -eq 0 ]]; then
        echo "✅ Opencode agent completed successfully"
        echo "$output"
    else
        echo "❌ Opencode agent failed (exit code: $exit_code)"
        echo "$error"
    fi
    
    return $exit_code
}

# Run openbot agent and capture output for opencode workflow
run_openbot_agent() {
    local agent=$1
    local prompt=$2
    local timeout=${3:-300}
    
    local run_id="ob_$(date +%s)_$$"
    local result_file="$BRIDGE_DIR/results/${run_id}.json"
    
    echo "🔄 Running openbot agent: $agent (run: $run_id)"
    
    local output
    local error
    local exit_code
    
    output=$(timeout "$timeout" "$HOME/freellmapi-system/scripts/openbot-advanced.sh" run "$agent" "$prompt" 2>&1) || {
        exit_code=$?
        error="$output"
        output=""
    }
    exit_code=${exit_code:-0}
    
    python3 <<PYEOF
import json, os, sys
result = {
    "run_id": "$run_id",
    "agent": "$agent",
    "prompt": """$prompt""",
    "output": """$output""",
    "error": """$error""",
    "exit_code": $exit_code,
    "timestamp": "$(date -u +%Y-%m-%dT%H:%M:%SZ)",
    "system": "openbot"
}
with open('$result_file', 'w') as f:
    json.dump(result, f, indent=2)
print(f"Result saved: $result_file")
PYEOF
    
    if [[ $exit_code -eq 0 ]]; then
        echo "✅ OpenBot agent completed successfully"
        echo "$output"
    else
        echo "❌ OpenBot agent failed (exit code: $exit_code)"
        echo "$error"
    fi
    
    return $exit_code
}

# Create hybrid workflow: opencode -> openbot -> opencode
hybrid_workflow() {
    local name=$1
    shift
    local steps=("$@")
    
    local workflow_id="hybrid_$(date +%s)_$$"
    local workflow_file="$BRIDGE_DIR/workflows/${workflow_id}.json"
    
    echo "🔀 Starting hybrid workflow: $name (id: $workflow_id)"
    
    local context=""
    local step_results=()
    
    for step in "${steps[@]}"; do
        IFS=':' read -r system agent prompt <<< "$step"
        
        local rendered_prompt="$prompt"
        if [[ -n "$context" ]]; then
            rendered_prompt="${prompt}

Previous context:
$context"
        fi
        
        echo "📋 Step: $system/$agent"
        
        local result_file=""
        if [[ "$system" == "opencode" ]]; then
            run_opencode_agent "$agent" "$rendered_prompt"
            local exit_code=$?
            result_file=$(ls -t "$BRIDGE_DIR/results"/oc_*.json | head -1)
        elif [[ "$system" == "openbot" ]]; then
            run_openbot_agent "$agent" "$rendered_prompt"
            local exit_code=$?
            result_file=$(ls -t "$BRIDGE_DIR/results"/ob_*.json | head -1)
        else
            echo "❌ Unknown system: $system"
            return 1
        fi
        
        if [[ $exit_code -ne 0 ]]; then
            echo "❌ Workflow step failed"
            return 1
        fi
        
        local output=$(cat "$result_file" | python3 -c "import sys,json; d=json.load(sys.stdin); print(d.get('output',''))")
        context="$context
--- $system/$agent output ---
$output"
        step_results+=("$result_file")
    done
    
    python3 <<PYEOF
import json, os, sys
summary = {
    "workflow_id": "$workflow_id",
    "name": "$name",
    "steps": len("${steps[@]}"),
    "step_results": "${step_results[@]}",
    "final_context": """$context""",
    "timestamp": "$(date -u +%Y-%m-%dT%H:%M:%SZ)"
}
with open('$workflow_file', 'w') as f:
    json.dump(summary, f, indent=2)
print(f"Workflow summary saved: $workflow_file")
PYEOF
    
    echo "✅ Hybrid workflow completed: $workflow_id"
    echo "$context"
}

# Convert opencode agent to openbot workflow step
opencode_to_workflow_step() {
    local agent=$1
    local prompt_template=$2
    local step_id=$3
    
    cat <<EOF
  - id: $step_id
    agent: opencode-$agent
    prompt: |
      $prompt_template
    system: opencode
EOF
}

# Convert openbot agent to opencode-compatible format
openbot_to_opencode() {
    local agent=$1
    
    local agent_file=~/freellmapi-system/openbot/Agents/${agent}.json
    if [[ ! -f "$agent_file" ]]; then
        echo "Agent not found: $agent"
        return 1
    fi
    
    python3 <<PYEOF
import json, os
with open('$agent_file') as f:
    agent_data = json.load(f)

oc_config = {
    "name": agent_data.get('name', '$agent'),
    "model": agent_data.get('model', 'freellmapi/auto'),
    "description": agent_data.get('description', ''),
    "tools": ["read", "write", "edit", "bash", "grep", "glob", "web_fetch", "web_search"]
}

print(json.dumps(oc_config, indent=2))
PYEOF
}

# Sync agent capabilities between systems
sync_capabilities() {
    echo "🔄 Syncing agent capabilities..."
    
    local oc_agents=$(cat ~/.config/opencode/opencode.json | python3 -c "
import sys,json
d=json.load(sys.stdin)
for k,v in d.get('agents',{}).items():
    print(f'{k}:{v.get(\"model\",\"freellmapi/auto\")}:{v.get(\"description\",\"\")}')
")
    
    for f in ~/freellmapi-system/openbot/Agents/*.json; do
        if [[ -f "$f" ]]; then
            local name=$(basename "$f" .json)
            local model=$(cat "$f" | python3 -c "import sys,json; print(json.load(sys.stdin).get('model','freellmapi/auto'))")
            local desc=$(cat "$f" | python3 -c "import sys,json; print(json.load(sys.stdin).get('description',''))")
            echo "$name:$model:$desc"
        fi
    done
    
    echo "✅ Capability sync complete"
}

# Create unified workflow from template
create_unified_workflow() {
    local template=$1
    local name=$2
    
    case "$template" in
        "research-implement-review")
            cat > "$BRIDGE_DIR/workflows/${name}.yaml" <<'WORKFLOW'
name: research-implement-review
description: Research -> Implement -> Review cycle
steps:
  - id: research
    system: openbot
    agent: researcher
    prompt: "Research {{topic}} thoroughly. Provide findings, sources, and recommendations."
    output: research_findings
    
  - id: plan
    system: openbot
    agent: planner
    prompt: "Create implementation plan based on research: {{research_findings}}"
    output: implementation_plan
    
  - id: implement
    system: opencode
    agent: coding
    prompt: "Implement the plan: {{implementation_plan}}. Write clean, tested code."
    output: implementation
    
  - id: review
    system: openbot
    agent: reviewer
    prompt: "Review the implementation: {{implementation}}. Check for correctness, security, performance, maintainability."
    output: review_results
    
  - id: refine
    system: opencode
    agent: coding
    prompt: "Refine implementation based on review: {{review_results}}. Fix all issues."
    output: refined_implementation

outputs: [refined_implementation, review_results]
WORKFLOW
            echo "✅ Created workflow: $name"
            ;;
        "design-code-test")
            cat > "$BRIDGE_DIR/workflows/${name}.yaml" <<'WORKFLOW'
name: design-code-test
description: Design -> Code -> Test cycle
steps:
  - id: design
    system: openbot
    agent: architect
    prompt: "Design system for: {{requirements}}. Create architecture, API specs, data models."
    output: design
    
  - id: code
    system: opencode
    agent: coding
    prompt: "Implement the design: {{design}}. Follow best practices."
    output: code
    
  - id: test
    system: openbot
    agent: tester
    prompt: "Create comprehensive tests for: {{code}}. Include unit, integration, edge cases."
    output: tests
    
  - id: verify
    system: opencode
    agent: tester
    prompt: "Run tests and fix any failures: {{tests}}"
    output: verified_code

outputs: [verified_code, tests]
WORKFLOW
            echo "✅ Created workflow: $name"
            ;;
        *)
            echo "Unknown template: $template"
            echo "Available: research-implement-review, design-code-test"
            return 1
            ;;
    esac
}

# Run unified workflow
run_unified_workflow() {
    local workflow_file=$1
    shift
    local params=("$@")
    
    if [[ ! -f "$workflow_file" ]]; then
        echo "Workflow file not found: $workflow_file"
        return 1
    fi
    
    # Write Python script to temp file to avoid heredoc issues
    local py_script="/tmp/run_unified_workflow_$(date +%s)_$$.py"
    cat > "$py_script" << 'PYEOF'
import yaml, subprocess, sys, os, json, time
from datetime import datetime

workflow_file = sys.argv[1]
params = sys.argv[2:]

with open(workflow_file) as f:
    workflow = yaml.safe_load(f)

param_dict = {}
for p in params:
    if '=' in p:
        k, v = p.split('=', 1)
        param_dict[k] = v

print(f"Running workflow: {workflow.get('name')}")
print(f"Params: {param_dict}")

context = param_dict.copy()
step_results = {}

def render(template, ctx):
    import re
    def repl(m):
        key = m.group(1)
        return str(ctx.get(key, f'{{{{{key}}}}}'))
    return re.sub(r'\{\{(\w+)\}\}', repl, template)

for step in workflow.get('steps', []):
    step_id = step['id']
    system = step.get('system', 'openbot')
    agent = step['agent']
    prompt = render(step['prompt'], {**context, **step_results})
    output_key = step.get('output', step_id)
    
    print(f"\n📋 Step {step_id}: {system}/{agent}")
    
    if system == 'opencode':
        cmd = ['opencode', 'run', '--pure', '--agent', agent, '-m', 'freellmapi/auto', prompt]
    else:
        cmd = ['/Users/user/freellmapi-system/scripts/openbot-advanced.sh', 'run', agent, prompt]
    
    try:
        result = subprocess.run(cmd, capture_output=True, text=True, timeout=300)
        output = result.stdout
        error = result.stderr
        code = result.returncode
    except subprocess.TimeoutExpired:
        output = ""
        error = "Timeout"
        code = 124
    
    if code != 0:
        print(f"❌ Step failed: {error}")
        sys.exit(1)
    
    print(f"✅ Step completed")
    step_results[step_id] = output
    if output_key:
        step_results[output_key] = output
    context[output_key] = output

print("\n=== Workflow Complete ===")
for out in workflow.get('outputs', []):
    if out in step_results:
        print(f"\n--- {out} ---")
        print(step_results[out][:500] + ("..." if len(step_results[out]) > 500 else ""))

results_dir = os.path.expanduser('$BRIDGE_DIR/results')
os.makedirs(results_dir, exist_ok=True)
run_id = f"unified_{int(time.time())}_{os.getpid()}"
with open(os.path.join(results_dir, f'{run_id}.json'), 'w') as f:
    json.dump({
        'run_id': run_id,
        'workflow': workflow.get('name'),
        'context': context,
        'step_results': step_results,
        'timestamp': datetime.now().isoformat()
    }, f, indent=2)

print(f"\n✅ Workflow completed, results saved")
PYEOF
    
    python3 "$py_script" "$workflow_file" "$@"
    local exit_code=$?
    rm -f "$py_script"
    return $exit_code
}

usage() {
    cat <<EOF
Opencode-OpenBot Bridge

Usage: $0 <command> [args]

Commands:
  oc-run <agent> <prompt> [model] [timeout]     - Run opencode agent
  ob-run <agent> <prompt> [timeout]             - Run openbot agent
  hybrid <name> <system:agent:prompt> [...]     - Run hybrid workflow
  oc-to-step <agent> <prompt> <step_id>         - Generate workflow step for opencode agent
  ob-to-oc <agent>                              - Convert openbot agent to opencode config
  sync-caps                                     - Sync capabilities between systems
  create-workflow <template> <name>             - Create unified workflow from template
  run-workflow <file> [params]                  - Run unified workflow

Templates:
  research-implement-review  - Research -> Plan -> Implement -> Review -> Refine
  design-code-test           - Design -> Code -> Test -> Verify

Examples:
  $0 oc-run coding "Write a REST API in Python"
  $0 ob-run researcher "Research AI agents"
  $0 hybrid "my-flow" "openbot:researcher:Research X" "opencode:coding:Implement X"
  $0 create-workflow research-implement-review my-research
  $0 run-workflow ~/freellmapi-system/openbot/Shared/bridge/workflows/my-research.yaml topic="AI agents"
EOF
}

case "${1:-}" in
    oc-run) run_opencode_agent "$2" "$3" "$4" "$5" ;;
    ob-run) run_openbot_agent "$2" "$3" "$4" ;;
    hybrid) hybrid_workflow "$2" "${@:3}" ;;
    oc-to-step) opencode_to_workflow_step "$2" "$3" "$4" ;;
    ob-to-oc) openbot_to_opencode "$2" ;;
    sync-caps) sync_capabilities ;;
    create-workflow) create_unified_workflow "$2" "$3" ;;
    run-workflow) run_unified_workflow "$2" "${@:3}" ;;
    *) usage; exit 1 ;;
esac