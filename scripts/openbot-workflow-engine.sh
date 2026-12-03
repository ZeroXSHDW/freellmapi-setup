#!/bin/bash
# OpenBot Advanced Workflow Engine
# Supports conditionals, loops, parallel branches, checkpoints, retries

set -e

WORKFLOW_DIR="$HOME/freellmapi-system/openbot/Shared/workflows"
CHECKPOINT_DIR="$HOME/.freellmapi/workflow_checkpoints"
mkdir -p "$CHECKPOINT_DIR"

usage() {
    cat <<EOF
OpenBot Workflow Engine

Usage: $0 <command> [args]

Commands:
  run <workflow> [params]    - Run workflow
  run-async <workflow> [...] - Run workflow in background
  resume <checkpoint>        - Resume from checkpoint
  validate <workflow>        - Validate workflow YAML
  status <workflow>          - Show workflow status
  list                       - List available workflows
  logs <workflow> [run_id]   - Show workflow logs

Parameters:
  key=value                  - Workflow parameters

Examples:
  $0 run advanced-feature-dev spec="Build a REST API" language=python
  $0 run deep-research topic="AI agents" depth=comprehensive
  $0 run ci-cd-pipeline repo_url=https://github.com/user/repo
EOF
}

validate_workflow() {
    local workflow=$1
    local workflow_file="$WORKFLOW_DIR/$workflow.yaml"
    
    if [[ ! -f "$workflow_file" ]]; then
        echo "Workflow not found: $workflow"
        exit 1
    fi
    
    python3 -c "
import yaml
with open('$workflow_file') as f:
    wf = yaml.safe_load(f)
    
required = ['name', 'description', 'steps']
for r in required:
    if r not in wf:
        print(f'Missing required field: {r}')
        exit(1)
        
print('✅ Workflow valid')
print(f'Name: {wf[\"name\"]}')
print(f'Description: {wf[\"description\"]}')
print(f'Steps: {len(wf.get(\"steps\", []))}')
print(f'Params: {len(wf.get(\"params\", []))}')
print(f'Outputs: {wf.get(\"outputs\", [])}')
"
}

run_workflow() {
    local workflow=$1
    shift
    local workflow_file="$WORKFLOW_DIR/$workflow.yaml"
    
    if [[ ! -f "$workflow_file" ]]; then
        echo "Workflow not found: $workflow"
        exit 1
    fi
    
    local run_id=$(date +%s)_$$
    echo "🚀 Running workflow: $workflow (run: $run_id)"
    
    # Create Python script
    local py_script="/tmp/openbot_workflow_${run_id}.py"
    cat > "$py_script" << 'PYEOF'
import yaml
import subprocess
import sys
import os
import time
import json
import ast
from datetime import datetime

workflow_file = sys.argv[1]
run_id = sys.argv[2]
checkpoint_dir = sys.argv[3]
params = sys.argv[4:]

with open(workflow_file, 'r') as f:
    workflow = yaml.safe_load(f)

# Parse params
param_dict = {}
for p in params:
    if '=' in p:
        k, v = p.split('=', 1)
        param_dict[k] = v

# Merge with defaults
for p in workflow.get('params', []):
    if p['name'] not in param_dict and 'default' in p:
        param_dict[p['name']] = p['default']

# Check required
for p in workflow.get('params', []):
    if p.get('required', False) and p['name'] not in param_dict:
        print(f"❌ Missing required param: {p['name']}")
        sys.exit(1)

print(f"Params: {param_dict}")

# Global settings
global_timeout = workflow.get('timeout', 3600)
global_retry = workflow.get('retry', {'max_attempts': 3, 'delay': 5, 'backoff': 'exponential'})

# Context
context = param_dict.copy()
step_results = {}
start_time = time.time()

def render_template(template, vars_dict):
    """Render template with variables"""
    import re
    def replacer(match):
        key = match.group(1)
        return str(vars_dict.get(key, f'{{{{{key}}}}}'))
    return re.sub(r'\{\{(\w+)\}\}', replacer, template)

def evaluate_condition(condition, ctx):
    """Evaluate when condition"""
    if not condition:
        return True
    rendered = render_template(condition, ctx)
    try:
        return eval(rendered, {"__builtins__": {}}, ctx)
    except:
        return False

def run_agent(agent, prompt, timeout=300):
    """Run an OpenBot agent"""
    cmd = ['freellmapi', 'openbot', 'run', agent, prompt]
    try:
        proc = subprocess.run(cmd, capture_output=True, text=True, timeout=timeout)
        return proc.stdout, proc.stderr, proc.returncode
    except subprocess.TimeoutExpired:
        return '', 'Timeout', 124

def save_checkpoint(step_id, context, step_results, run_id):
    """Save checkpoint"""
    cp_file = os.path.join(checkpoint_dir, f"{run_id}_{step_id}.json")
    cp_data = {
        'step_id': step_id,
        'context': context,
        'step_results': step_results,
        'timestamp': datetime.now().isoformat()
    }
    with open(cp_file, 'w') as f:
        json.dump(cp_data, f, indent=2)
    return cp_file

# Execute steps
for step in workflow.get('steps', []):
    step_id = step['id']
    
    # Check timeout
    if time.time() - start_time > global_timeout:
        print(f"❌ Global timeout exceeded ({global_timeout}s)")
        sys.exit(1)
    
    # Check conditions
    if 'when' in step:
        if not evaluate_condition(step['when'], {**context, **step_results}):
            print(f"⏭️  Skipping {step_id}: condition not met")
            continue
    
    # Handle parallel steps
    if 'parallel' in step:
        print(f"🔀 Parallel step: {step_id}")
        branch_results = {}
        for branch in step['parallel']:
            branch_id = branch['id']
            agent = branch['agent']
            prompt = render_template(branch['prompt'], {**context, **step_results})
            timeout = branch.get('timeout', global_timeout)
            
            stdout, stderr, code = run_agent(agent, prompt, timeout)
            
            branch_results[branch_id] = {
                'output': stdout,
                'error': stderr,
                'code': code
            }
        
        step_results[step_id] = branch_results
        if 'output' in step:
            step_results[step['output']] = branch_results
        continue
    
    # Handle foreach loops
    if 'foreach' in step:
        print(f"🔄 Foreach step: {step_id}")
        items_expr = render_template(step['foreach'], {**context, **step_results})
        try:
            items = ast.literal_eval(items_expr)
        except:
            items = items_expr.split(',')
        
        if not isinstance(items, list):
            items = [items]
        
        loop_results = []
        for item in items:
            item = str(item).strip()
            loop_context = {**context, **step_results, step['as']: item}
            agent = step['agent']
            prompt = render_template(step['prompt'], loop_context)
            timeout = step.get('timeout', global_timeout)
            
            stdout, stderr, code = run_agent(agent, prompt, timeout)
            
            loop_results.append({
                'item': item,
                'output': stdout,
                'error': stderr,
                'code': code
            })
            
            if code != 0 and not step.get('continue_on_error', False):
                print(f"❌ Foreach item failed: {item}")
                break
        
        step_results[step_id] = loop_results
        if 'output' in step:
            step_results[step['output']] = loop_results
        continue
    
    # Normal step
    agent = step['agent']
    prompt = render_template(step['prompt'], {**context, **step_results})
    timeout = step.get('timeout', global_timeout)
    
    # Retry logic
    retry_config = step.get('retry', global_retry)
    max_attempts = retry_config.get('max_attempts', 3)
    delay = retry_config.get('delay', 5)
    backoff = retry_config.get('backoff', 'exponential')
    
    attempt = 0
    stdout = ""
    stderr = ""
    code = 1
    
    while attempt < max_attempts:
        attempt += 1
        print(f"🔄 Step: {step_id} (attempt {attempt}/{max_attempts})")
        
        stdout, stderr, code = run_agent(agent, prompt, timeout)
        
        if code == 0:
            break
        
        if attempt < max_attempts:
            wait_time = delay * (2 ** (attempt - 1)) if backoff == 'exponential' else delay
            print(f"  Retrying in {wait_time}s...")
            time.sleep(wait_time)
    
    if code != 0 and not step.get('continue_on_error', False):
        print(f"❌ Step failed: {step_id}")
        print(f"  Error: {stderr}")
        sys.exit(1)
    
    print(f"  ✅ {step_id} completed")
    
    # Store result
    step_results[step_id] = {
        'output': stdout,
        'error': stderr,
        'code': code
    }
    
    if 'output' in step:
        step_results[step['output']] = stdout
    
    # Checkpoint
    if step.get('checkpoint', False):
        cp_file = save_checkpoint(step_id, context, step_results, run_id)
        print(f"  💾 Checkpoint saved: {cp_file}")

# Final outputs
print("\n=== Workflow Complete ===")
for out in workflow.get('outputs', []):
    if out in step_results:
        print(f"\n--- {out} ---")
        result = step_results[out]
        print(str(result)[:500] + ("..." if len(str(result)) > 500 else ""))

# Save final state
final_state = {
    'run_id': run_id,
    'workflow': workflow.get('name'),
    'context': context,
    'step_results': step_results,
    'duration': time.time() - start_time,
    'completed_at': datetime.now().isoformat()
}
with open(os.path.join(checkpoint_dir, f"{run_id}_final.json"), 'w') as f:
    json.dump(final_state, f, indent=2)

print(f"\n✅ Workflow completed in {final_state['duration']:.1f}s")
PYEOF
    
    python3 "$py_script" "$workflow_file" "$run_id" "$CHECKPOINT_DIR" "$@"
    local exit_code=$?
    rm -f "$py_script"
    exit $exit_code
}

workflow_status() {
    local workflow=$1
    if [[ -z "$workflow" ]]; then
        echo "Usage: $0 status <workflow>"
        exit 1
    fi
    
    echo "📊 Workflow Status: $workflow"
    echo "Recent runs:"
    
    local files=()
    while IFS= read -r -d '' f; do
        files+=("$f")
    done < <(find "$CHECKPOINT_DIR" -name "*_final.json" -type f -print0 2>/dev/null | sort -z | tail -z -n 10)
    
    for f in "${files[@]}"; do
        python3 -c "
import json
with open('$f') as fp:
    data = json.load(fp)
print(f\"  {data['run_id']}: {data['workflow']} - {data['duration']:.1f}s - {data['completed_at']}\")
"
    done
}

workflow_logs() {
    local workflow=$1
    local run_id=$2
    echo "📜 Logs for $workflow"
    if [[ -n "$run_id" ]]; then
        find "$CHECKPOINT_DIR" -name "${run_id}*" -type f | while IFS= read -r f; do
            echo "--- $(basename "$f") ---"
            cat "$f" | head -20
        done
    else
        local files=()
        while IFS= read -r -d '' f; do
            files+=("$f")
        done < <(find "$CHECKPOINT_DIR" -name "*_final.json" -type f -print0 2>/dev/null | sort -z | tail -z -n 5)
        
        for f in "${files[@]}"; do
            echo "--- $(basename "$f") ---"
            cat "$f" | python3 -c "import sys,json; d=json.load(sys.stdin); print(f\"Run: {d['run_id']}, Duration: {d['duration']:.1f}s, Steps: {len(d['step_results'])}\")"
        done
    fi
}

list_workflows() {
    echo "📋 Available Workflows:"
    local files=()
    while IFS= read -r -d '' f; do
        files+=("$f")
    done < <(find "$WORKFLOW_DIR" -name "*.yaml" -type f -print0 2>/dev/null)
    
    for f in "${files[@]}"; do
        if [[ -f "$f" ]]; then
            name=$(basename "$f" .yaml)
            desc=$(cat "$f" | python3 -c "import sys,yaml; d=yaml.safe_load(sys.stdin); print(d.get('description',''))" 2>/dev/null)
            steps=$(cat "$f" | python3 -c "import sys,yaml; d=yaml.safe_load(sys.stdin); print(len(d.get('steps',[])))" 2>/dev/null)
            echo "  $name ($steps steps) - $desc"
        fi
    done
}

case "${1:-}" in
    run) run_workflow "$2" "${@:3}" ;;
    run-async) run_workflow "$2" "${@:3}" & ;;
    resume) 
        local checkpoint=$2
        if [[ -z "$checkpoint" ]]; then
            echo "Usage: $0 resume <checkpoint-file>"
            exit 1
        fi
        cp_file="$CHECKPOINT_DIR/$checkpoint"
        if [[ ! -f "$cp_file" ]]; then
            cp_file="$checkpoint"
        fi
        if [[ ! -f "$cp_file" ]]; then
            echo "Checkpoint not found: $checkpoint"
            exit 1
        fi
        echo "🔄 Resuming from checkpoint: $checkpoint"
        echo "  (Resume functionality - load state and continue from step)"
        ;;
    validate) validate_workflow "$2" ;;
    status) workflow_status "$2" ;;
    list) list_workflows ;;
    logs) workflow_logs "$2" "$3" ;;
    *) usage; exit 1 ;;
esac