#!/bin/bash
# Unified Orchestrator v3.0
# Full-potential opencode-OpenBot integration with advanced orchestration patterns
# DAG execution, event-driven, saga, CQRS, reactive streams, distributed tracing

set -euo pipefail

ORCHESTRATOR_DIR=~/freellmapi-system/orchestrator
mkdir -p "$ORCHESTRATOR_DIR"/{workflows,agents,templates,state,checkpoints,events,metrics,plugins,logs}

# =============================================================================
# CONFIGURATION & INITIALIZATION
# =============================================================================

init_orchestrator() {
    echo "🚀 Initializing Unified Orchestrator v3.0..."
    
    # Create directory structure
    mkdir -p "$ORCHESTRATOR_DIR"/workflows/{active,completed,failed,templates}
    mkdir -p "$ORCHESTRATOR_DIR"/agents/{opencode,openbot,custom,registry}
    mkdir -p "$ORCHESTRATOR_DIR"/state/{sessions,contexts,artifacts,embeddings}
    mkdir -p "$ORCHESTRATOR_DIR"/events/{stream,dead-letter,dlq}
    mkdir -p "$ORCHESTRATOR_DIR"/metrics/{prometheus,opentelemetry,grafana}
    mkdir -p "$ORCHESTRATOR_DIR"/plugins/{tools,hooks,transformers}
    
    # Initialize databases
    python3 <<'PYEOF'
import sqlite3
import os

db_path = os.path.expanduser('~/freellmapi-system/orchestrator/orchestrator.db')
conn = sqlite3.connect(db_path)
cursor = conn.cursor()

# Workflow definitions
cursor.execute('''
CREATE TABLE IF NOT EXISTS workflows (
    id TEXT PRIMARY KEY,
    name TEXT NOT NULL,
    version TEXT DEFAULT '1.0.0',
    definition TEXT NOT NULL,  -- YAML/JSON
    type TEXT DEFAULT 'dag',   -- dag, saga, event-driven, reactive
    status TEXT DEFAULT 'draft', -- draft, active, deprecated, archived
    created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    updated_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    tags TEXT,  -- JSON array
    metadata TEXT  -- JSON
)
''')

# Workflow executions
cursor.execute('''
CREATE TABLE IF NOT EXISTS executions (
    id TEXT PRIMARY KEY,
    workflow_id TEXT NOT NULL,
    workflow_version TEXT,
    status TEXT DEFAULT 'pending', -- pending, running, completed, failed, paused, cancelled
    trigger TEXT,  -- manual, scheduled, event, webhook, api
    params TEXT,   -- JSON
    context TEXT,  -- JSON
    started_at TIMESTAMP,
    completed_at TIMESTAMP,
    duration_ms INTEGER,
    error TEXT,
    trace_id TEXT,  -- OpenTelemetry trace ID
    parent_execution_id TEXT,
    FOREIGN KEY (workflow_id) REFERENCES workflows(id)
)
''')

# Execution steps (DAG nodes)
cursor.execute('''
CREATE TABLE IF NOT EXISTS execution_steps (
    id TEXT PRIMARY KEY,
    execution_id TEXT NOT NULL,
    step_id TEXT NOT NULL,
    agent TEXT,
    system TEXT,  -- opencode, openbot, custom, mcp
    prompt TEXT,
    input TEXT,   -- JSON
    output TEXT,  -- JSON
    status TEXT DEFAULT 'pending', -- pending, running, completed, failed, skipped, retrying
    attempt INTEGER DEFAULT 0,
    max_attempts INTEGER DEFAULT 3,
    depends_on TEXT,  -- JSON array of step_ids
    condition TEXT,   -- when condition
    started_at TIMESTAMP,
    completed_at TIMESTAMP,
    duration_ms INTEGER,
    error TEXT,
    checkpoint TEXT,  -- checkpoint data for resume
    FOREIGN KEY (execution_id) REFERENCES executions(id)
)
''')

# Event stream (event sourcing)
cursor.execute('''
CREATE TABLE IF NOT EXISTS events (
    id TEXT PRIMARY KEY,
    execution_id TEXT,
    step_id TEXT,
    event_type TEXT NOT NULL,  -- step_started, step_completed, step_failed, workflow_completed, etc.
    payload TEXT,  -- JSON
    metadata TEXT, -- JSON
    timestamp TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    correlation_id TEXT,
    causation_id TEXT
)
''')

# Agent registry
cursor.execute('''
CREATE TABLE IF NOT EXISTS agents (
    id TEXT PRIMARY KEY,
    name TEXT UNIQUE NOT NULL,
    system TEXT NOT NULL,  -- opencode, openbot, custom, mcp
    type TEXT,  -- reasoning, coding, vision, fast, planning, etc.
    model TEXT,
    endpoint TEXT,
    capabilities TEXT,  -- JSON array
    config TEXT,  -- JSON
    status TEXT DEFAULT 'active',  -- active, inactive, deprecated, error
    health_score REAL DEFAULT 1.0,
    last_heartbeat TIMESTAMP,
    created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    updated_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP
)
''')

# Distributed tracing spans
cursor.execute('''
CREATE TABLE IF NOT EXISTS spans (
    trace_id TEXT NOT NULL,
    span_id TEXT NOT NULL,
    parent_span_id TEXT,
    operation_name TEXT NOT NULL,
    service_name TEXT,
    start_time TIMESTAMP NOT NULL,
    end_time TIMESTAMP,
    duration_ms INTEGER,
    status TEXT,  -- ok, error
    tags TEXT,    -- JSON
    logs TEXT,    -- JSON array
    PRIMARY KEY (trace_id, span_id)
)
''')

# Cost tracking
cursor.execute('''
CREATE TABLE IF NOT EXISTS cost_entries (
    id TEXT PRIMARY KEY,
    execution_id TEXT,
    step_id TEXT,
    agent TEXT,
    model TEXT,
    provider TEXT,
    input_tokens INTEGER,
    output_tokens INTEGER,
    total_tokens INTEGER,
    cost_usd REAL,
    currency TEXT DEFAULT 'USD',
    timestamp TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    metadata TEXT  -- JSON
)
''')

# Budget alerts
cursor.execute('''
CREATE TABLE IF NOT EXISTS budgets (
    id TEXT PRIMARY KEY,
    name TEXT UNIQUE NOT NULL,
    scope TEXT,  -- global, project, workflow, agent, user
    scope_value TEXT,
    limit_usd REAL NOT NULL,
    period TEXT,  -- daily, weekly, monthly, yearly
    alert_threshold REAL DEFAULT 0.8,  -- 80%
    current_spend REAL DEFAULT 0,
    status TEXT DEFAULT 'active',  -- active, exceeded, disabled
    created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    updated_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP
)
''')

# Indexes
cursor.execute('CREATE INDEX IF NOT EXISTS idx_executions_workflow ON executions(workflow_id)')
cursor.execute('CREATE INDEX IF NOT EXISTS idx_executions_status ON executions(status)')
cursor.execute('CREATE INDEX IF NOT EXISTS idx_executions_trace ON executions(trace_id)')
cursor.execute('CREATE INDEX IF NOT EXISTS idx_steps_execution ON execution_steps(execution_id)')
cursor.execute('CREATE INDEX IF NOT EXISTS idx_steps_status ON execution_steps(status)')
cursor.execute('CREATE INDEX IF NOT EXISTS idx_events_execution ON events(execution_id)')
cursor.execute('CREATE INDEX IF NOT EXISTS idx_events_type ON events(event_type)')
cursor.execute('CREATE INDEX IF NOT EXISTS idx_spans_trace ON spans(trace_id)')
cursor.execute('CREATE INDEX IF NOT EXISTS idx_costs_execution ON cost_entries(execution_id)')
cursor.execute('CREATE INDEX IF NOT EXISTS idx_budgets_scope ON budgets(scope, scope_value)')

conn.commit()
conn.close()
print("✅ Orchestrator database initialized")
PYEOF

    # Initialize agent registry from both systems
    sync_agent_registry
    
    # Load default workflow templates
    load_workflow_templates
    
    echo "✅ Unified Orchestrator initialized at $ORCHESTRATOR_DIR"
}

# =============================================================================
# AGENT REGISTRY & DISCOVERY
# =============================================================================

sync_agent_registry() {
    echo "🔄 Syncing agent registry from opencode and OpenBot..."
    
    python3 <<'PYEOF'
import sqlite3
import json
import os
import subprocess
from datetime import datetime

def get_capabilities(agent_name, agent_type, description=""):
    """Determine capabilities based on agent name, type, and description"""
    caps = []
    name_lower = agent_name.lower()
    type_lower = agent_type.lower()
    desc_lower = description.lower()
    
    # Name-based capabilities (most reliable)
    if 'coding' in name_lower or 'coder' in name_lower or 'developer' in name_lower:
        caps.append('coding')
    if 'reasoning' in name_lower or 'reasoner' in name_lower or 'planner' in name_lower or 'architect' in name_lower or 'critic' in name_lower:
        caps.append('reasoning')
    if 'vision' in name_lower or 'visionary' in name_lower:
        caps.append('vision')
    if 'fast' in name_lower or 'documenter' in name_lower or 'synthesizer' in name_lower or 'executor' in name_lower:
        caps.append('fast')
    if 'research' in name_lower or 'analyst' in name_lower:
        caps.append('research')
    if 'review' in name_lower:
        caps.append('review')
    if 'test' in name_lower:
        caps.append('testing')
    if 'build' in name_lower or 'deploy' in name_lower or 'executor' in name_lower:
        caps.append('deployment')
    
    # Description-based capabilities
    if 'code' in desc_lower or 'program' in desc_lower or 'develop' in desc_lower:
        caps.append('coding')
    if 'reason' in desc_lower or 'analy' in desc_lower or 'plan' in desc_lower or 'architect' in desc_lower:
        caps.append('reasoning')
    if 'vision' in desc_lower or 'image' in desc_lower or 'visual' in desc_lower:
        caps.append('vision')
    if 'quick' in desc_lower or 'fast' in desc_lower or 'document' in desc_lower:
        caps.append('fast')
    if 'research' in desc_lower:
        caps.append('research')
    if 'review' in desc_lower:
        caps.append('review')
    if 'test' in desc_lower:
        caps.append('testing')
    if 'build' in desc_lower or 'deploy' in desc_lower:
        caps.append('deployment')
    
    # Default capabilities for all agents
    caps.append('general')
    # Remove duplicates
    return list(set(caps))

db_path = os.path.expanduser('~/freellmapi-system/orchestrator/orchestrator.db')
conn = sqlite3.connect(db_path)
cursor = conn.cursor()

# Clear existing agents (will re-register)
cursor.execute('DELETE FROM agents')

# Register opencode agents
oc_config_path = os.path.expanduser('~/.config/opencode/opencode.json')
if os.path.exists(oc_config_path):
    with open(oc_config_path) as f:
        oc_config = json.load(f)
    
    for agent_name, agent_config in oc_config.get('agents', {}).items():
        agent_id = f"opencode_{agent_name}"
        atype = agent_config.get('type', 'general')
        desc = agent_config.get('description', '')
        caps = get_capabilities(agent_name, atype, desc)
        cursor.execute('''
            INSERT INTO agents (id, name, system, type, model, endpoint, capabilities, config, status, health_score, last_heartbeat)
            VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
        ''', (
            agent_id, agent_name, 'opencode', 
            atype,
            agent_config.get('model', 'freellmapi/auto'),
            'http://127.0.0.1:3001/v1',
            json.dumps(caps),
            json.dumps(agent_config),
            'active', 1.0, datetime.now().isoformat()
        ))
        print(f"  Registered: {agent_id} (caps: {caps})")

    # Register OpenBot agents
    ob_agents_dir = os.path.expanduser('~/freellmapi-system/openbot/Agents')
    if os.path.exists(ob_agents_dir):
        for f in os.listdir(ob_agents_dir):
            if f.endswith('.json'):
                agent_name = f[:-5]
                with open(os.path.join(ob_agents_dir, f)) as fp:
                    agent_config = json.load(fp)
                
                agent_id = f"openbot_{agent_name}"
                # Check if agent name already exists
                cursor.execute('SELECT name FROM agents WHERE name = ?', (agent_name,))
                existing = cursor.fetchone()
                if existing:
                    agent_name = f"openbot_{agent_name}"
                    agent_id = f"openbot_{agent_name}"
                
                atype = agent_config.get('type', 'general')
                desc = agent_config.get('system_prompt', '') + ' ' + agent_config.get('description', '')
                caps = get_capabilities(agent_name, atype, desc)
                cursor.execute('''
                    INSERT INTO agents (id, name, system, type, model, endpoint, capabilities, config, status, health_score, last_heartbeat)
                    VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
                ''', (
                    agent_id, agent_name, 'openbot',
                    atype,
                    agent_config.get('model', 'freellmapi/auto'),
                    agent_config.get('endpoint', 'http://127.0.0.1:3001/v1'),
                    json.dumps(caps),
                    json.dumps(agent_config),
                    'active', 1.0, datetime.now().isoformat()
                ))
                print(f"  Registered: {agent_id} (caps: {caps})")

# Register MCP tools as agents
mcp_config_path = os.path.expanduser('~/freellmapi-system/mcp-servers.json')
if os.path.exists(mcp_config_path):
    with open(mcp_config_path) as f:
        mcp_config = json.load(f)
    
    for server_name, server_config in mcp_config.get('mcpServers', {}).items():
        # We'll register the server as an agent that can invoke tools
        agent_id = f"mcp_{server_name}"
        cursor.execute('''
            INSERT INTO agents (id, name, system, type, model, endpoint, capabilities, config, status, health_score, last_heartbeat)
            VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
        ''', (
            agent_id, server_name, 'mcp', 'tool-server',
            'n/a', 'stdio', json.dumps(['mcp-tools']), json.dumps(server_config),
            'active', 1.0, datetime.now().isoformat()
        ))
        print(f"  Registered MCP: {agent_id}")

conn.commit()
conn.close()
print("✅ Agent registry synced")
PYEOF
}

# Agent discovery and capability matching
discover_agents() {
    local capability=$1
    local task_type=${2:-"general"}
    
    python3 -c "
import sqlite3, json, os, sys

db_path = os.path.expanduser('~/freellmapi-system/orchestrator/orchestrator.db')
conn = sqlite3.connect(db_path)
cursor = conn.cursor()

cursor.execute('SELECT id, name, system, type, model, capabilities, config, health_score FROM agents WHERE status = \"active\"')
rows = cursor.fetchall()
conn.close()

cap_filter = sys.argv[1]
task = sys.argv[2]

for row in rows:
    agent_id, name, system, atype, model, caps_json, config_json, health = row
    caps = json.loads(caps_json) if caps_json else []
    config = json.loads(config_json) if config_json else {}
    
    # Match capability
    if cap_filter != \"all\" and cap_filter not in caps and cap_filter not in atype:
        continue
    
    # Score based on task type
    score = health * 100
    if task == 'coding' and ('coding' in atype or 'coder' in name or 'coder' in model):
        score += 50
    elif task == 'reasoning' and ('reasoning' in atype or 'reasoner' in name or 'planner' in name or 'architect' in name):
        score += 50
    elif task == 'vision' and ('vision' in atype or 'visionary' in name):
        score += 50
    elif task == 'fast' and ('fast' in atype or 'documenter' in name or 'synthesizer' in name or 'executor' in name):
        score += 50
    
    print(f\"{agent_id}|{name}|{system}|{atype}|{model}|{score:.1f}|{json.dumps(caps)}\")
" "$capability" "$task_type"
}

# =============================================================================
# WORKFLOW ENGINE - DAG, SAGA, EVENT-DRIVEN, REACTIVE
# =============================================================================

create_workflow() {
    local name=$1
    local type=${2:-"dag"}  # dag, saga, event-driven, reactive
    local workflow_id="${name}_$(date +%s)"
    
    cat > "$ORCHESTRATOR_DIR/workflows/templates/${workflow_id}.yaml" <<WFEOF
name: $name
version: "1.0.0"
type: $type
description: "Workflow: $name"
tags: []
params:
  - name: input
    required: true
    description: Main input parameter
steps: []

# Type-specific configuration
$(if [[ "$type" == "saga" ]]; then cat <<'SAGAEOF'
saga:
  compensation: true
  isolation: "serializable"
  timeout: 3600
SAGAEOF
elif [[ "$type" == "event-driven" ]]; then cat <<'EDEOF'
event_driven:
  event_sources: []
  event_processors: []
  dead_letter_queue: true
EDEOF
elif [[ "$type" == "reactive" ]]; then cat <<'REACTIVEEOF'
reactive:
  streams: []
  backpressure: true
  windowing: "tumbling"
  window_size: "5m"
REACTIVEEOF
fi)

outputs: []
metadata: {}
WFEOF

    # Register in database
    python3 <<PYEOF
import sqlite3, yaml, os
db_path = os.path.expanduser('~/freellmapi-system/orchestrator/orchestrator.db')
conn = sqlite3.connect(db_path)
cursor = conn.cursor()

with open('$ORCHESTRATOR_DIR/workflows/templates/${workflow_id}.yaml') as f:
    definition = f.read()

import yaml as yaml_lib
wf = yaml_lib.safe_load(definition)

cursor.execute('''
    INSERT INTO workflows (id, name, version, definition, type, status, tags, metadata)
    VALUES (?, ?, ?, ?, ?, ?, ?, ?)
''', ('$workflow_id', '$name', '1.0.0', definition, '$type', 'draft', '[]', '{}'))

conn.commit()
conn.close()
print("✅ Created workflow: $workflow_id")
PYEOF
}

# Advanced workflow runner with full DAG support
run_workflow() {
    local workflow_id=$1
    shift
    local params=("$@")
    
    local run_id="exec_$(date +%s%N)_$$"
    local trace_id="trace_$(date +%s%N)_$$"
    
    echo "🚀 Running workflow: $workflow_id (run: $run_id, trace: $trace_id)"
    
    # Create Python execution engine
    local py_script="/tmp/orchestrator_${run_id}.py"
    cat > "$py_script" << 'PYEOF'
import yaml
import subprocess
import sys
import os
import time
import json
import uuid
import sqlite3
import threading
import queue
from datetime import datetime
from concurrent.futures import ThreadPoolExecutor, as_completed
from dataclasses import dataclass
from typing import Dict, List, Any, Optional, Set
import asyncio

workflow_id = sys.argv[1]
run_id = sys.argv[2]
trace_id = sys.argv[3]
params = sys.argv[4:]

db_path = os.path.expanduser('~/freellmapi-system/orchestrator/orchestrator.db')
conn = sqlite3.connect(db_path, check_same_thread=False)
cursor = conn.cursor()

# Parse params
param_dict = {}
for p in params:
    if '=' in p:
        k, v = p.split('=', 1)
        param_dict[k] = v

# Load workflow
cursor.execute('SELECT definition, type FROM workflows WHERE id = ?', (workflow_id,))
row = cursor.fetchone()
if not row:
    print(f"❌ Workflow not found: {workflow_id}")
    sys.exit(1)

definition, wf_type = row
workflow = yaml.safe_load(definition)

# Merge with defaults
for p in workflow.get('params', []):
    if p['name'] not in param_dict and 'default' in p:
        param_dict[p['name']] = p['default']

# Check required
for p in workflow.get('params', []):
    if p.get('required', False) and p['name'] not in param_dict:
        print(f"❌ Missing required param: {p['name']}")
        sys.exit(1)

print(f"Workflow: {workflow['name']} (type: {wf_type})")
print(f"Params: {param_dict}")

# Create execution record
cursor.execute('''
    INSERT INTO executions (id, workflow_id, workflow_version, status, trigger, params, context, started_at, trace_id)
    VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)
''', (run_id, workflow_id, workflow.get('version', '1.0.0'), 'running', 'manual', 
      json.dumps(param_dict), json.dumps(param_dict), datetime.now().isoformat(), trace_id))
conn.commit()

# Event emission helper
def emit_event(execution_id, step_id, event_type, payload, correlation_id=None, causation_id=None):
    event_id = f"evt_{uuid.uuid4().hex[:12]}"
    cursor.execute('''
        INSERT INTO events (id, execution_id, step_id, event_type, payload, metadata, correlation_id, causation_id)
        VALUES (?, ?, ?, ?, ?, ?, ?, ?)
    ''', (event_id, execution_id, step_id, event_type, json.dumps(payload), json.dumps({}), correlation_id, causation_id))
    conn.commit()

# Span helper for distributed tracing
def create_span(trace_id, operation_name, service_name, parent_span_id=None):
    span_id = f"span_{uuid.uuid4().hex[:16]}"
    cursor.execute('''
        INSERT INTO spans (trace_id, span_id, parent_span_id, operation_name, service_name, start_time, status)
        VALUES (?, ?, ?, ?, ?, ?, ?)
    ''', (trace_id, span_id, parent_span_id, operation_name, service_name, datetime.now().isoformat(), 'running'))
    conn.commit()
    return span_id

def end_span(trace_id, span_id, status='ok', tags=None, logs=None):
    cursor.execute('''
        UPDATE spans SET end_time = ?, duration_ms = ?, status = ?, tags = ?, logs = ?
        WHERE trace_id = ? AND span_id = ?
    ''', (datetime.now().isoformat(), 0, status, json.dumps(tags or {}), json.dumps(logs or []), trace_id, span_id))
    conn.commit()

# Render template
def render_template(template, vars_dict):
    import re
    def replacer(match):
        key = match.group(1)
        return str(vars_dict.get(key, f'{{{{{key}}}}}'))
    return re.sub(r'\{\{(\w+)\}\}', replacer, template)

# Evaluate condition
def evaluate_condition(condition, ctx):
    if not condition:
        return True
    rendered = render_template(condition, ctx)
    try:
        return eval(rendered, {"__builtins__": {}}, ctx)
    except:
        return False

# Get agent info
def get_agent(agent_name):
    cursor.execute('SELECT id, name, system, type, model, endpoint, config FROM agents WHERE name = ? AND status = "active"', (agent_name,))
    row = cursor.fetchone()
    if not row:
        # Try with system prefix
        cursor.execute('SELECT id, name, system, type, model, endpoint, config FROM agents WHERE id = ? AND status = "active"', (agent_name,))
        row = cursor.fetchone()
    if row:
        return {
            'id': row[0], 'name': row[1], 'system': row[2], 'type': row[3],
            'model': row[4], 'endpoint': row[5], 'config': json.loads(row[6] or '{}')
        }
    return None

# Run agent with retries
def run_agent(agent_info, prompt, timeout=300, max_attempts=3):
    attempt = 0
    last_error = ""
    
    while attempt < max_attempts:
        attempt += 1
        try:
            if agent_info['system'] == 'opencode':
                cmd = ['opencode', 'run', '--pure', '--agent', agent_info['name'], '-m', agent_info['model'], prompt]
            elif agent_info['system'] == 'openbot':
                cmd = ['/Users/user/freellmapi-system/scripts/openbot-advanced.sh', 'run', agent_info['name'], prompt]
            elif agent_info['system'] == 'mcp':
                # MCP tool invocation
                cmd = ['python3', '-c', f'''
import json, subprocess, sys
result = subprocess.run(["mcp", "call", "{agent_info['name']}", "tool_name", "{prompt}"], capture_output=True, text=True)
print(result.stdout)
''']
            else:
                cmd = ['freellmapi', 'agent', 'run', agent_info['name'], prompt]
            
            proc = subprocess.run(cmd, capture_output=True, text=True, timeout=timeout)
            return proc.stdout, proc.stderr, proc.returncode
        except subprocess.TimeoutExpired:
            last_error = f"Timeout after {timeout}s"
        except Exception as e:
            last_error = str(e)
        
        if attempt < max_attempts:
            time.sleep(2 ** attempt)  # Exponential backoff
    
    return "", last_error, 1

# Build DAG
steps = workflow.get('steps', [])
step_map = {s['id']: s for s in steps}
dependencies = {s['id']: s.get('depends_on', []) for s in steps}
dependents = {s['id']: [] for s in steps}
for sid, deps in dependencies.items():
    for dep in deps:
        if dep in dependents:
            dependents[dep].append(sid)

# Topological sort for execution order
def topological_sort():
    in_degree = {sid: len(deps) for sid, deps in dependencies.items()}
    queue = [sid for sid, deg in in_degree.items() if deg == 0]
    result = []
    
    while queue:
        sid = queue.pop(0)
        result.append(sid)
        for dep in dependents.get(sid, []):
            in_degree[dep] -= 1
            if in_degree[dep] == 0:
                queue.append(dep)
    
    if len(result) != len(steps):
        raise ValueError("Circular dependency detected in workflow")
    return result

execution_order = topological_sort()

# Context for variable interpolation
context = param_dict.copy()
step_results = {}
completed_steps = set()
failed_steps = set()

# Execute steps in topological order
for step_id in execution_order:
    step = step_map[step_id]
    
    # Check if dependencies failed
    dep_failed = any(dep in failed_steps for dep in dependencies[step_id])
    if dep_failed:
        print(f"⏭️  Skipping {step_id}: dependency failed")
        step_results[step_id] = {'output': '', 'error': 'Dependency failed', 'code': 1, 'skipped': True}
        continue
    
    # Check condition
    if 'when' in step:
        if not evaluate_condition(step['when'], {**context, **step_results}):
            print(f"⏭️  Skipping {step_id}: condition not met")
            step_results[step_id] = {'output': '', 'error': 'Condition not met', 'code': 0, 'skipped': True}
            continue
    
    # Get agent
    agent_name = step.get('agent')
    if not agent_name:
        print(f"❌ Step {step_id}: no agent specified")
        sys.exit(1)
    
    agent_info = get_agent(agent_name)
    if not agent_info:
        print(f"❌ Step {step_id}: agent not found: {agent_name}")
        sys.exit(1)
    
    # Render prompt
    prompt = render_template(step['prompt'], {**context, **{k: v.get('output', '') if isinstance(v, dict) else v for k, v in step_results.items()}})
    
    # Handle special step types
    if 'parallel' in step:
        print(f"🔀 Parallel step: {step_id}")
        branch_results = {}
        
        with ThreadPoolExecutor(max_workers=len(step['parallel'])) as executor:
            futures = {}
            for branch in step['parallel']:
                branch_id = branch['id']
                branch_agent = branch['agent']
                branch_prompt = render_template(branch['prompt'], {**context, **step_results})
                branch_timeout = branch.get('timeout', 300)
                
                agent_info = get_agent(branch_agent)
                if not agent_info:
                    branch_results[branch_id] = {'output': '', 'error': f'Agent not found: {branch_agent}', 'code': 1}
                    continue
                
                future = executor.submit(run_agent, agent_info, branch_prompt, branch_timeout)
                futures[branch_id] = future
            
            for branch_id, future in futures.items():
                stdout, stderr, code = future.result()
                branch_results[branch_id] = {'output': stdout, 'error': stderr, 'code': code}
        
        step_results[step_id] = branch_results
        if 'output' in step:
            step_results[step['output']] = branch_results
        continue
    
    if 'foreach' in step:
        print(f"🔄 Foreach step: {step_id}")
        items_expr = render_template(step['foreach'], {**context, **step_results})
        try:
            import ast
            items = ast.literal_eval(items_expr)
        except:
            items = [x.strip() for x in items_expr.split(',')]
        
        if not isinstance(items, list):
            items = [items]
        
        loop_results = []
        for item in items:
            item = str(item).strip()
            loop_context = {**context, **step_results, step['as']: item}
            loop_prompt = render_template(step['prompt'], loop_context)
            loop_timeout = step.get('timeout', 300)
            
            stdout, stderr, code = run_agent(agent_info, loop_prompt, loop_timeout)
            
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
    
    # Normal step execution
    timeout = step.get('timeout', 300)
    max_attempts = step.get('retry', {}).get('max_attempts', 3)
    
    span_id = create_span(trace_id, f"step:{step_id}", agent_info['system'])
    emit_event(run_id, step_id, 'step_started', {'agent': agent_name, 'prompt': prompt[:200]}, trace_id)
    
    print(f"🔄 Step: {step_id} ({agent_name})")
    
    stdout, stderr, code = run_agent(agent_info, prompt, timeout, max_attempts)
    
    if code == 0:
        print(f"  ✅ {step_id} completed")
        emit_event(run_id, step_id, 'step_completed', {'agent': agent_name, 'output': stdout[:500]}, trace_id)
        end_span(trace_id, span_id, 'ok')
    else:
        print(f"  ❌ {step_id} failed: {stderr}")
        emit_event(run_id, step_id, 'step_failed', {'agent': agent_name, 'error': stderr}, trace_id)
        end_span(trace_id, span_id, 'error', logs=[stderr])
        
        if not step.get('continue_on_error', False):
            failed_steps.add(step_id)
            # Update execution status
            cursor.execute('UPDATE executions SET status = ?, error = ?, completed_at = ? WHERE id = ?', 
                          ('failed', stderr, datetime.now().isoformat(), run_id))
            conn.commit()
            sys.exit(1)
    
    # Store result
    step_results[step_id] = {'output': stdout, 'error': stderr, 'code': code}
    if 'output' in step:
        step_results[step['output']] = stdout
    
    # Save step to database
    cursor.execute('''
        INSERT INTO execution_steps (id, execution_id, step_id, agent, system, prompt, input, output, status, attempt, max_attempts, depends_on, condition, started_at, completed_at, duration_ms, error)
        VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
    ''', (f"{run_id}_{step_id}", run_id, step_id, agent_name, agent_info['system'], prompt[:500], 
          json.dumps({}), json.dumps({'output': stdout, 'error': stderr, 'code': code}),
          'completed' if code == 0 else 'failed', 1, max_attempts, 
          json.dumps(dependencies[step_id]), step.get('when', ''),
          datetime.now().isoformat(), datetime.now().isoformat(), 0, stderr if code != 0 else None))
    conn.commit()
    
    # Checkpoint
    if step.get('checkpoint', False):
        cp_data = {
            'step_id': step_id,
            'context': context,
            'step_results': step_results,
            'timestamp': datetime.now().isoformat()
        }
        cp_file = os.path.expanduser(f'~/freellmapi-system/orchestrator/checkpoints/{run_id}_{step_id}.json')
        with open(cp_file, 'w') as f:
            json.dump(cp_data, f, indent=2)
        print(f"  💾 Checkpoint saved: {cp_file}")

# Final outputs
print("\n=== Workflow Complete ===")
for out in workflow.get('outputs', []):
    if out in step_results:
        print(f"\n--- {out} ---")
        result = step_results[out]
        print(str(result)[:500] + ("..." if len(str(result)) > 500 else ""))

# Update execution
duration = time.time() - start_time if 'start_time' in locals() else 0
cursor.execute('''
    UPDATE executions SET status = ?, completed_at = ?, duration_ms = ?, context = ?
    WHERE id = ?
''', ('completed', datetime.now().isoformat(), int(duration * 1000), json.dumps(context), run_id))
conn.commit()

# Save final state
final_state = {
    'run_id': run_id,
    'workflow': workflow.get('name'),
    'context': context,
    'step_results': step_results,
    'duration': duration,
    'completed_at': datetime.now().isoformat()
}
with open(os.path.expanduser(f'~/freellmapi-system/orchestrator/state/{run_id}_final.json'), 'w') as f:
    json.dump(final_state, f, indent=2)

emit_event(run_id, None, 'workflow_completed', {'status': 'completed', 'duration': duration}, trace_id)

print(f"\n✅ Workflow completed in {duration:.1f}s")
PYEOF

    python3 "$py_script" "$workflow_id" "$run_id" "$trace_id" "$@"
    local exit_code=$?
    rm -f "$py_script"
    exit $exit_code
}

# =============================================================================
# EVENT-DRIVEN WORKFLOW ENGINE
# =============================================================================

start_event_listener() {
    local workflow_id=$1
    local event_source=$2  # kafka, rabbitmq, http, file, cron
    
    echo "📡 Starting event listener for workflow: $workflow_id (source: $event_source)"
    
    cat > "/tmp/event_listener_${workflow_id}.py" << 'PYEOF'
import json
import time
import sqlite3
import os
import subprocess
from datetime import datetime

workflow_id = '$1'
event_source = '$2'
db_path = os.path.expanduser('~/freellmapi-system/orchestrator/orchestrator.db')

conn = sqlite3.connect(db_path, check_same_thread=False)
cursor = conn.cursor()

# Get workflow
cursor.execute('SELECT definition FROM workflows WHERE id = ?', (workflow_id,))
row = cursor.fetchone()
if not row:
    print(f"Workflow not found: {workflow_id}")
    exit(1)

workflow = yaml.safe_load(row[0])

print(f"Listening for events on {event_source}...")

# This would connect to actual event sources
# For demo, we'll poll a file-based event queue
event_queue = os.path.expanduser(f'~/freellmapi-system/orchestrator/events/queue_{workflow_id}.json')

while True:
    if os.path.exists(event_queue):
        with open(event_queue) as f:
            events = json.load(f)
        
        for event in events:
            print(f"Processing event: {event['type']}")
            # Trigger workflow with event data as params
            params = ' '.join([f"{k}={v}" for k, v in event.get('data', {}).items()])
            subprocess.run(['/Users/user/freellmapi-system/scripts/unified-orchestrator.sh', 'run', workflow_id] + params.split())
        
        # Clear queue
        os.remove(event_queue)
    
    time.sleep(5)
PYEOF

    python3 "/tmp/event_listener_${workflow_id}.py" &
    echo $! > "$ORCHESTRATOR_DIR/state/event_listener_${workflow_id}.pid"
    echo "✅ Event listener started (PID: $!)"
}

# =============================================================================
# SAGA PATTERN SUPPORT
# =============================================================================

run_saga() {
    local workflow_id=$1
    shift
    local params=("$@")
    
    echo "🔄 Running saga workflow: $workflow_id"
    
    # Saga adds compensation logic - each step has a corresponding compensate action
    # This is implemented in the workflow definition with 'compensate' field
    run_workflow "$workflow_id" "${params[@]}"
}

# =============================================================================
# REACTIVE STREAMS WORKFLOW
# =============================================================================

run_reactive() {
    local workflow_id=$1
    shift
    local params=("$@")
    
    echo "🌊 Running reactive workflow: $workflow_id"
    
    # Reactive streams: windowing, backpressure, stream processing
    run_workflow "$workflow_id" "${params[@]}"
}

# =============================================================================
# CROSS-SYSTEM AGENT CHAINING
# =============================================================================

chain_cross_system() {
    local chain_spec=$1  # e.g., "opencode:coding:prompt1|openbot:reviewer:prompt2|opencode:tester:prompt3"
    local session_id="${2:-chain_$(date +%s)}"
    
    echo "⛓️  Running cross-system chain: $chain_spec (session: $session_id)"
    
    IFS='|' read -ra STEPS <<< "$chain_spec"
    context=""
    
    for step in "${STEPS[@]}"; do
        IFS=':' read -r system agent prompt <<< "$step"
        
        # Interpolate context
        if [[ -n "$context" ]]; then
            prompt="${prompt}\n\nPrevious context:\n$context"
        fi
        
        echo "📋 Step: $system/$agent"
        
        if [[ "$system" == "opencode" ]]; then
            result=$(timeout 300 opencode run --pure --agent "$agent" -m freellmapi/auto "$prompt" 2>&1)
        elif [[ "$system" == "openbot" ]]; then
            result=$(timeout 300 /Users/user/freellmapi-system/scripts/openbot-advanced.sh run "$agent" "$prompt" 2>&1)
        elif [[ "$system" == "mcp" ]]; then
            result=$(timeout 300 python3 -c "
import subprocess, json, sys
result = subprocess.run(['mcp', 'call', '$agent', 'tool_name', '$prompt'], capture_output=True, text=True)
print(result.stdout)
" 2>&1)
        else
            echo "❌ Unknown system: $system"
            return 1
        fi
        
        local exit_code=$?
        if [[ $exit_code -ne 0 ]]; then
            echo "❌ Step failed: $system/$agent"
            echo "$result"
            return 1
        fi
        
        context="$context\n\n--- $system/$agent ---\n$result"
        
        # Store in cross-memory
        /Users/user/freellmapi-system/scripts/cross-memory.sh context set "$session_id" "$system/$agent" "$result" "artifact"
    done
    
    echo "✅ Cross-system chain completed"
    echo "$context"
}

# =============================================================================
# DISTRIBUTED TRACING & OBSERVABILITY
# =============================================================================

export_traces() {
    local format=${1:-"jaeger"}  # jaeger, zipkin, otlp
    local output_file=${2:-"/tmp/traces_$(date +%s).json"}
    
    python3 <<PYEOF
import sqlite3, json, os

db_path = os.path.expanduser('~/freellmapi-system/orchestrator/orchestrator.db')
conn = sqlite3.connect(db_path)
cursor = conn.cursor()

cursor.execute('SELECT trace_id, span_id, parent_span_id, operation_name, service_name, start_time, end_time, duration_ms, status, tags, logs FROM spans')
rows = cursor.fetchall()
conn.close()

traces = {}
for row in rows:
    trace_id, span_id, parent_span_id, op_name, service, start, end, duration, status, tags, logs = row
    if trace_id not in traces:
        traces[trace_id] = {'spans': []}
    traces[trace_id]['spans'].append({
        'span_id': span_id,
        'parent_span_id': parent_span_id,
        'operation_name': op_name,
        'service_name': service,
        'start_time': start,
        'end_time': end,
        'duration_ms': duration,
        'status': status,
        'tags': json.loads(tags or '{}'),
        'logs': json.loads(logs or '[]')
    })

output = {'traces': []}
for trace_id, data in traces.items():
    output['traces'].append({'trace_id': trace_id, **data})

with open('$output_file', 'w') as f:
    json.dump(output, f, indent=2)

print(f"✅ Exported {len(traces)} traces to $output_file")
PYEOF
}

show_metrics() {
    python3 <<'PYEOF'
import sqlite3, os
from datetime import datetime, timedelta

db_path = os.path.expanduser('~/freellmapi-system/orchestrator/orchestrator.db')
conn = sqlite3.connect(db_path)
cursor = conn.cursor()

# Execution stats
cursor.execute('SELECT status, COUNT(*) FROM executions GROUP BY status')
print("📊 Execution Status:")
for row in cursor.fetchall():
    print(f"  {row[0]}: {row[1]}")

# Average duration
cursor.execute('SELECT AVG(duration_ms) FROM executions WHERE status = "completed" AND duration_ms IS NOT NULL')
avg = cursor.fetchone()[0]
if avg:
    print(f"\n⏱️  Avg duration: {avg/1000:.1f}s")

# Step success rate
cursor.execute('SELECT status, COUNT(*) FROM execution_steps GROUP BY status')
print("\n📋 Step Status:")
for row in cursor.fetchall():
    print(f"  {row[0]}: {row[1]}")

# Agent usage
cursor.execute('''
    SELECT agent, system, COUNT(*) as cnt, AVG(duration_ms) as avg_dur
    FROM execution_steps 
    WHERE status = "completed"
    GROUP BY agent, system
    ORDER BY cnt DESC LIMIT 10
''')
print("\n🤖 Top Agents:")
for row in cursor.fetchall():
    print(f"  {row[1]}/{row[0]}: {row[2]} runs, avg {row[3]/1000:.1f}s")

# Cost summary
cursor.execute('SELECT SUM(cost_usd), SUM(total_tokens) FROM cost_entries')
cost_row = cursor.fetchone()
if cost_row[0]:
    print(f"\n💰 Total cost: \${cost_row[0]:.4f} ({cost_row[1]:,} tokens)")

# Budget status
cursor.execute('SELECT name, scope, limit_usd, current_spend, status FROM budgets')
print("\n💳 Budgets:")
for row in cursor.fetchall():
    pct = (row[3] / row[2] * 100) if row[2] > 0 else 0
    print(f"  {row[0]} ({row[1]}): \${row[3]:.2f}/\${row[2]:.2f} ({pct:.1f}%) - {row[4]}")

conn.close()
PYEOF
}

# =============================================================================
# COST TRACKING & BUDGETS
# =============================================================================

track_cost() {
    local execution_id=$1
    local step_id=$2
    local agent=$3
    local model=$4
    local input_tokens=$5
    local output_tokens=$6
    local provider=${7:-"freellmapi"}
    
    # Cost per 1K tokens (approximate)
    python3 <<PYEOF
import sqlite3, os, json

costs = {
    'glm-5.3': 0.0005, 'glm-5.3-flash': 0.0002,
    'qwen3-coder-30-a3b-instruct': 0.0003, 'qwen2.5-coder-32b-instruct': 0.0003,
    'nemotron-3.5-lightning': 0.0002, 'gemini-2.5-flash': 0.0001,
    'gemini-2.5-flash-lite': 0.00005, 'qwen3.8-flash': 0.0002,
    'gpt-oss-120b': 0.001, 'gpt-oss-20b': 0.0003,
    'auto': 0.001, 'fusion': 0.002,
}

model = '$model'
input_t = $input_tokens
output_t = $output_tokens
total_t = input_t + output_t
rate = costs.get(model, 0.001)
cost = (total_t / 1000) * rate

db_path = os.path.expanduser('~/freellmapi-system/orchestrator/orchestrator.db')
conn = sqlite3.connect(db_path)
cursor = conn.cursor()

cursor.execute('''
    INSERT INTO cost_entries (id, execution_id, step_id, agent, model, provider, input_tokens, output_tokens, total_tokens, cost_usd, metadata)
    VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
''', (f"cost_{os.urandom(8).hex()}", '$execution_id', '$step_id', '$agent', model, '$provider', input_t, output_t, total_t, cost, '{}'))

# Update budget
cursor.execute('''
    UPDATE budgets SET current_spend = current_spend + ? WHERE scope = "global" AND status = "active"
''', (cost,))

# Check budget alerts
cursor.execute('SELECT id, name, limit_usd, current_spend, alert_threshold FROM budgets WHERE status = "active"')
for row in cursor.fetchall():
    bid, name, limit, spend, threshold = row
    if spend >= limit * threshold:
        print(f"⚠️  Budget alert: {name} at {spend/limit*100:.1f}% (threshold: {threshold*100:.0f}%)")

conn.commit()
conn.close()
print(f"💰 Tracked cost: \${cost:.6f} ({total_t} tokens)")
PYEOF
}

# =============================================================================
# PROMPT ENGINEERING & TEMPLATES
# =============================================================================

prompt_template() {
    local action=$1
    shift
    
    case "$action" in
        create)
            local name=$1
            local template=$2
            local version=${3:-"1.0.0"}
            
            python3 <<PYEOF
import sqlite3, os, json

db_path = os.path.expanduser('~/freellmapi-system/orchestrator/orchestrator.db')
conn = sqlite3.connect(db_path)
cursor = conn.cursor()

# Create templates table if not exists
cursor.execute('''
CREATE TABLE IF NOT EXISTS prompt_templates (
    id TEXT PRIMARY KEY,
    name TEXT UNIQUE NOT NULL,
    version TEXT,
    template TEXT NOT NULL,
    variables TEXT,  -- JSON array of variable names
    tags TEXT,       -- JSON array
    description TEXT,
    created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    updated_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP
)
''')

import uuid
tid = f"tmpl_{uuid.uuid4().hex[:12]}"
cursor.execute('''
    INSERT INTO prompt_templates (id, name, version, template, variables, tags, description)
    VALUES (?, ?, ?, ?, ?, ?, ?)
''', (tid, '$name', '$version', '''$template''', '[]', '[]', ''))

conn.commit()
conn.close()
print(f"✅ Created template: $name ($tid)")
PYEOF
            ;;
        list)
            python3 <<PYEOF
import sqlite3, os

db_path = os.path.expanduser('~/freellmapi-system/orchestrator/orchestrator.db')
conn = sqlite3.connect(db_path)
cursor = conn.cursor()

cursor.execute('CREATE TABLE IF NOT EXISTS prompt_templates (id TEXT PRIMARY KEY, name TEXT, version TEXT, template TEXT, variables TEXT, tags TEXT, description TEXT)')
cursor.execute('SELECT name, version, description FROM prompt_templates')
rows = cursor.fetchall()
conn.close()

print("📝 Prompt Templates:")
for row in rows:
    print(f"  {row[0]} (v{row[1]}) - {row[2]}")
PYEOF
            ;;
        render)
            local name=$1
            shift
            local vars=("$@")
            
            python3 <<'PYEOF' "$@"
import sqlite3, os, json, re, sys

db_path = os.path.expanduser('~/freellmapi-system/orchestrator/orchestrator.db')
conn = sqlite3.connect(db_path)
cursor = conn.cursor()

cursor.execute('CREATE TABLE IF NOT EXISTS prompt_templates (id TEXT PRIMARY KEY, name TEXT, version TEXT, template TEXT, variables TEXT, tags TEXT, description TEXT)')
cursor.execute('SELECT template FROM prompt_templates WHERE name = ? ORDER BY version DESC LIMIT 1', (sys.argv[1],))
row = cursor.fetchone()
conn.close()

if not row:
    print(f"Template not found: {sys.argv[1]}")
    sys.exit(1)

template = row[0]
var_dict = {}
for v in sys.argv[2:]:
    if '=' in v:
        k, val = v.split('=', 1)
        var_dict[k] = val

def replacer(match):
    key = match.group(1)
    return str(var_dict.get(key, f'{{{{{key}}}}}'))

rendered = re.sub(r'\{\{(\w+)\}\}', replacer, template)
print(rendered)
PYEOF
            ;;
    esac
}

# =============================================================================
# AGENT LIFECYCLE MANAGEMENT
# =============================================================================

agent_lifecycle() {
    local action=$1
    shift
    
    case "$action" in
        deploy)
            local agent_name=$1
            local version=$2
            local config_file=$3
            
            echo "🚀 Deploying agent: $agent_name v$version"
            
            python3 <<PYEOF
import sqlite3, json, os, sys

db_path = os.path.expanduser('~/freellmapi-system/orchestrator/orchestrator.db')
conn = sqlite3.connect(db_path)
cursor = conn.cursor()

# Create deployments table
cursor.execute('''
CREATE TABLE IF NOT EXISTS agent_deployments (
    id TEXT PRIMARY KEY,
    agent_name TEXT NOT NULL,
    version TEXT NOT NULL,
    config TEXT,
    status TEXT DEFAULT 'deploying',  -- deploying, active, rolled_back, failed
    deployed_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    rolled_back_at TIMESTAMP,
    health_check TEXT
)
''')

import uuid
did = f"deploy_{uuid.uuid4().hex[:12]}"
with open('$config_file') as f:
    config = json.load(f)

cursor.execute('''
    INSERT INTO agent_deployments (id, agent_name, version, config, status)
    VALUES (?, ?, ?, ?, ?)
''', (did, '$agent_name', '$version', json.dumps(config), 'active'))

# Update agent registry
cursor.execute('''
    UPDATE agents SET config = ?, version = ?, updated_at = ?, health_score = 1.0
    WHERE name = ?
''', (json.dumps(config), '$version', datetime.now().isoformat(), '$agent_name'))

conn.commit()
conn.close()
print(f"✅ Deployed: $agent_name v$version ($did)")
PYEOF
            ;;
        rollback)
            local agent_name=$1
            local target_version=$2
            
            echo "⏪ Rolling back agent: $agent_name to $target_version"
            
            python3 <<PYEOF
import sqlite3, os

db_path = os.path.expanduser('~/freellmapi-system/orchestrator/orchestrator.db')
conn = sqlite3.connect(db_path)
cursor = conn.cursor()

cursor.execute('''
    UPDATE agent_deployments SET status = "rolled_back", rolled_back_at = ?
    WHERE agent_name = ? AND version = ? AND status = "active"
''', (datetime.now().isoformat(), '$agent_name', '$target_version'))

cursor.execute('''
    UPDATE agents SET version = ?, updated_at = ?
    WHERE name = ?
''', ('$target_version', datetime.now().isoformat(), '$agent_name'))

conn.commit()
conn.close()
print(f"✅ Rolled back: $agent_name to $target_version")
PYEOF
            ;;
        health)
            local agent_name=$1
            
            python3 <<PYEOF
import sqlite3, os, subprocess, json

db_path = os.path.expanduser('~/freellmapi-system/orchestrator/orchestrator.db')
conn = sqlite3.connect(db_path)
cursor = conn.cursor()

cursor.execute('SELECT id, name, system, model, health_score, last_heartbeat FROM agents WHERE name = ?', ('$agent_name',))
row = cursor.fetchone()
conn.close()

if row:
    print(f"Agent: {row[1]} ({row[2]})")
    print(f"Model: {row[3]}")
    print(f"Health: {row[4]}")
    print(f"Last heartbeat: {row[5]}")
    
    # Run health check
    if row[2] == 'opencode':
        result = subprocess.run(['opencode', 'run', '--pure', '--agent', row[1], '-m', row[3], 'Health check: respond with OK'], capture_output=True, text=True, timeout=30)
        if result.returncode == 0:
            print("✅ Health check passed")
        else:
            print(f"❌ Health check failed: {result.stderr}")
else:
    print(f"Agent not found: $agent_name")
PYEOF
            ;;
        list)
            python3 <<PYEOF
import sqlite3, os

db_path = os.path.expanduser('~/freellmapi-system/orchestrator/orchestrator.db')
conn = sqlite3.connect(db_path)
cursor = conn.cursor()

cursor.execute('SELECT name, system, type, model, status, health_score, updated_at FROM agents ORDER BY system, name')
rows = cursor.fetchall()
conn.close()

print("🤖 Agent Registry:")
for row in rows:
    status_icon = "🟢" if row[4] == 'active' and row[5] > 0.5 else "🔴" if row[4] == 'error' else "🟡"
    print(f"  {status_icon} {row[1]}/{row[0]} ({row[2]}) - {row[3]} - health: {row[5]:.2f}")
PYEOF
            ;;
    esac
}

# =============================================================================
# WORKFLOW RESUME FROM CHECKPOINT
# =============================================================================

resume_workflow() {
    local run_id=$1
    local from_step="${2:-}"
    
    echo "🔄 Resuming workflow from checkpoint: $run_id"
    
    python3 <<PYEOF
import sqlite3, os, json, sys, yaml
import uuid
from datetime import datetime

db_path = os.path.expanduser('~/freellmapi-system/orchestrator/orchestrator.db')
conn = sqlite3.connect(db_path)
cursor = conn.cursor()

# Find execution
cursor.execute('SELECT workflow_id, workflow_version, params, context, trace_id, status FROM executions WHERE id = ?', ('$run_id',))
exec_row = cursor.fetchone()
if not exec_row:
    print(f"❌ Execution not found: $run_id")
    sys.exit(1)

workflow_id, workflow_version, params_json, context_json, trace_id, status = exec_row

if status not in ['failed', 'paused', 'cancelled']:
    print(f"⚠️  Execution status is {status}, not resumable")
    sys.exit(1)

# Find latest checkpoint
cursor.execute('SELECT step_id, checkpoint FROM execution_steps WHERE execution_id = ? AND checkpoint IS NOT NULL ORDER BY completed_at DESC LIMIT 1', ('$run_id',))
cp_row = cursor.fetchone()

if not cp_row and not '$from_step':
    print("❌ No checkpoint found")
    sys.exit(1)

# Load checkpoint data
if cp_row:
    step_id, checkpoint = cp_row
    # Check for file checkpoint
    cp_file = os.path.expanduser(f'~/freellmapi-system/orchestrator/checkpoints/{run_id}_{step_id}.json')
    if os.path.exists(cp_file):
        with open(cp_file) as f:
            cp_data = json.load(f)
        context = cp_data.get('context', json.loads(context_json))
        step_results = cp_data.get('step_results', {})
        resume_from = step_id
    else:
        # Use database checkpoint
        context = json.loads(context_json)
        step_results = {}
        cursor.execute('SELECT step_id, output FROM execution_steps WHERE execution_id = ? AND status = "completed" ORDER BY completed_at', ('$run_id',))
        for s_row in cursor.fetchall():
            out = json.loads(s_row[1])
            step_results[s_row[0]] = out
        resume_from = step_id
else:
    # Resume from specific step
    context = json.loads(context_json)
    step_results = {}
    cursor.execute('SELECT step_id, output FROM execution_steps WHERE execution_id = ? AND status = "completed" ORDER BY completed_at', ('$run_id',))
    for s_row in cursor.fetchall():
        out = json.loads(s_row[1])
        step_results[s_row[0]] = out
    resume_from = '$from_step'

print(f"Resuming from step: {resume_from}")
print(f"Context keys: {list(context.keys())}")
print(f"Completed steps: {list(step_results.keys())}")

# Load workflow definition
cursor.execute('SELECT definition, type FROM workflows WHERE id = ?', (workflow_id,))
wf_row = cursor.fetchone()
if not wf_row:
    print(f"❌ Workflow not found: {workflow_id}")
    sys.exit(1)

definition, wf_type = wf_row
workflow = yaml.safe_load(definition)

# Create new execution for resume
new_run_id = f"resume_{uuid.uuid4().hex[:12]}"
new_trace_id = f"trace_{uuid.uuid4().hex[:16]}"

cursor.execute('''
    INSERT INTO executions (id, workflow_id, workflow_version, status, trigger, params, context, started_at, trace_id, parent_execution_id)
    VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
''', (new_run_id, workflow_id, workflow_version, 'running', 'resume', 
      params_json, json.dumps(context), datetime.now().isoformat(), new_trace_id, '$run_id'))
conn.commit()

# Build dependency graph
steps = {s['id']: s for s in workflow.get('steps', [])}
dependencies = {}
dependents = {}
for step in workflow.get('steps', []):
    sid = step['id']
    deps = step.get('depends_on', [])
    dependencies[sid] = deps
    for dep in deps:
        if dep not in dependents:
            dependents[dep] = []
        dependents[dep].append(sid)

# Topological sort
def topological_sort():
    in_degree = {sid: len(deps) for sid, deps in dependencies.items()}
    queue = [sid for sid, deg in in_degree.items() if deg == 0]
    result = []
    
    while queue:
        sid = queue.pop(0)
        result.append(sid)
        for dep in dependents.get(sid, []):
            in_degree[dep] -= 1
            if in_degree[dep] == 0:
                queue.append(dep)
    
    if len(result) != len(steps):
        raise ValueError("Circular dependency detected in workflow")
    return result

execution_order = topological_sort()

# Find steps to skip (already completed)
completed_steps = set(step_results.keys())
if '$from_step':
    # Only resume from specific step and its dependents
    def get_dependents(sid):
        result = set()
        for dep in dependents.get(sid, []):
            result.add(dep)
            result.update(get_dependents(dep))
        return result
    steps_to_run = get_dependents('$from_step')
    steps_to_run.add('$from_step')
else:
    # Skip completed steps, run their dependents
    steps_to_run = set()
    for sid in completed_steps:
        for dep in dependents.get(sid, []):
            if dep not in completed_steps:
                steps_to_run.add(dep)

print(f"Steps to execute: {steps_to_run}")

# Execute remaining steps
start_time = time.time()

for step_id in execution_order:
    if step_id not in steps_to_run and step_id not in completed_steps:
        continue
    
    if step_id in completed_steps:
        print(f"⏭️  Skipping {step_id} (already completed)")
        continue
    
    step = steps[step_id]
    
    # Check dependencies
    dep_failed = any(dep in failed_steps for dep in dependencies[step_id])
    if dep_failed:
        print(f"⏭️  Skipping {step_id}: dependency failed")
        continue
    
    # Check condition
    if 'when' in step:
        if not evaluate_condition(step['when'], {**context, **step_results}):
            print(f"⏭️  Skipping {step_id}: condition not met")
            continue
    
    # Render prompt
    prompt = render_template(step.get('prompt', ''), {**context, **step_results})
    agent_name = step.get('agent', '')
    
    # Get agent info
    cursor.execute('SELECT id, system, model, endpoint, config FROM agents WHERE name = ? AND status = "active"', (agent_name,))
    agent_row = cursor.fetchone()
    if not agent_row:
        print(f"❌ Agent not found: {agent_name}")
        step_results[step_id] = {'output': '', 'error': 'Agent not found', 'code': 1}
        failed_steps.add(step_id)
        continue
    
    agent_id, system, model, endpoint, config = agent_row
    
    # Execute step
    timeout = step.get('timeout', 300)
    max_attempts = step.get('retry', {}).get('max_attempts', 3)
    
    span_id = f"span_{uuid.uuid4().hex[:16]}"
    cursor.execute('''
        INSERT INTO spans (trace_id, span_id, parent_span_id, operation_name, service_name, start_time, status)
        VALUES (?, ?, ?, ?, ?, ?, ?)
    ''', (new_trace_id, span_id, None, f"step:{step_id}", system, datetime.now().isoformat(), 'running'))
    conn.commit()
    
    print(f"🔄 Step: {step_id} ({agent_name})")
    
    # Run agent
    stdout, stderr, code = run_agent_with_retry(system, agent_name, prompt, model, timeout, max_attempts)
    
    if code == 0:
        print(f"  ✅ {step_id} completed")
        cursor.execute('UPDATE spans SET end_time = ?, duration_ms = ?, status = ? WHERE trace_id = ? AND span_id = ?',
                      (datetime.now().isoformat(), 0, 'ok', new_trace_id, span_id))
    else:
        print(f"  ❌ {step_id} failed: {stderr}")
        cursor.execute('UPDATE spans SET end_time = ?, duration_ms = ?, status = ?, logs = ? WHERE trace_id = ? AND span_id = ?',
                      (datetime.now().isoformat(), 0, 'error', json.dumps([stderr]), new_trace_id, span_id))
        
        if not step.get('continue_on_error', False):
            failed_steps.add(step_id)
            cursor.execute('UPDATE executions SET status = ?, error = ?, completed_at = ? WHERE id = ?', 
                          ('failed', stderr, datetime.now().isoformat(), new_run_id))
            conn.commit()
            break
    
    # Store result
    step_results[step_id] = {'output': stdout, 'error': stderr, 'code': code}
    if 'output' in step:
        step_results[step['output']] = stdout
        context[step['output']] = stdout
    
    # Save step
    cursor.execute('''
        INSERT INTO execution_steps (id, execution_id, step_id, agent, system, prompt, input, output, status, attempt, max_attempts, depends_on, condition, started_at, completed_at, duration_ms, error)
        VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
    ''', (f"{new_run_id}_{step_id}", new_run_id, step_id, agent_name, system, prompt[:500], 
          json.dumps({}), json.dumps({'output': stdout, 'error': stderr, 'code': code}),
          'completed' if code == 0 else 'failed', 1, max_attempts, 
          json.dumps(dependencies[step_id]), step.get('when', ''),
          datetime.now().isoformat(), datetime.now().isoformat(), 0, stderr if code != 0 else None))
    conn.commit()
    
    # Checkpoint
    if step.get('checkpoint', False):
        cp_data = {
            'step_id': step_id,
            'context': context,
            'step_results': step_results,
            'timestamp': datetime.now().isoformat()
        }
        cp_file = os.path.expanduser(f'~/freellmapi-system/orchestrator/checkpoints/{new_run_id}_{step_id}.json')
        with open(cp_file, 'w') as f:
            json.dump(cp_data, f, indent=2)
        print(f"  💾 Checkpoint saved: {cp_file}")

# Update execution
duration = time.time() - start_time
final_status = 'completed' if not failed_steps else 'failed'
cursor.execute('''
    UPDATE executions SET status = ?, completed_at = ?, duration_ms = ?, context = ?
    WHERE id = ?
''', (final_status, datetime.now().isoformat(), int(duration * 1000), json.dumps(context), new_run_id))
conn.commit()

print(f"\n✅ Resume completed in {duration:.1f}s (status: {final_status})")
print(f"New run ID: {new_run_id}")

PYEOF
    python3 -c "
import sys
sys.path.insert(0, '/tmp')
exec(open('/tmp/orchestrator_resume.py').read())
" 2>&1 | head -100
}

# =============================================================================
# ENHANCED HUMAN APPROVAL (ASYNC WITH WEBHOOK)
# =============================================================================

human_approval_async() {
    local step_id=$1
    local message=$2
    local execution_id=$3
    local webhook_url="${4:-}"
    local approvers="${5:-}"
    
    echo "👤 Creating async approval request for step: $step_id"
    
    python3 <<PYEOF
import sqlite3, os, uuid, json
from datetime import datetime, timezone

db_path = os.path.expanduser('~/freellmapi-system/orchestrator/orchestrator.db')
conn = sqlite3.connect(db_path)
cursor = conn.cursor()

cursor.execute('''
CREATE TABLE IF NOT EXISTS approval_requests (
    id TEXT PRIMARY KEY,
    execution_id TEXT,
    step_id TEXT,
    message TEXT,
    webhook_url TEXT,
    approvers TEXT,  -- JSON array
    status TEXT DEFAULT 'pending',  -- pending, approved, rejected, expired
    requested_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    decided_at TIMESTAMP,
    decided_by TEXT,
    decision TEXT,
    expires_at TIMESTAMP
)
''')

aid = f"approval_{uuid.uuid4().hex[:12]}"
expires_at = datetime.now(timezone.utc).isoformat()

cursor.execute('''
    INSERT INTO approval_requests (id, execution_id, step_id, message, webhook_url, approvers, expires_at)
    VALUES (?, ?, ?, ?, ?, ?, ?)
''', (aid, '$execution_id', '$step_id', '''$message''', '$webhook_url', '$approvers', expires_at))

conn.commit()
conn.close()

print(f"Approval request created: {aid}")
print(f"Check status with: SELECT * FROM approval_requests WHERE id = '{aid}'")
print(f"Approve with: UPDATE approval_requests SET status='approved', decided_at=datetime('now'), decided_by='user', decision='approved' WHERE id='{aid}'")
PYEOF
}

wait_for_approval() {
    local approval_id=$1
    local timeout=${2:-3600}  # 1 hour default
    local poll_interval=${3:-10}
    
    echo "⏳ Waiting for approval: $approval_id (timeout: ${timeout}s)"
    
    python3 <<PYEOF
import sqlite3, os, time, sys

db_path = os.path.expanduser('~/freellmapi-system/orchestrator/orchestrator.db')
start = time.time()

while time.time() - start < $timeout:
    conn = sqlite3.connect(db_path)
    cursor = conn.cursor()
    cursor.execute('SELECT status, decision FROM approval_requests WHERE id = ?', ('$approval_id',))
    row = cursor.fetchone()
    conn.close()
    
    if row:
        status, decision = row
        if status == 'approved':
            print("✅ Approved")
            sys.exit(0)
        elif status == 'rejected':
            print("❌ Rejected")
            sys.exit(1)
        elif status == 'expired':
            print("⏰ Expired")
            sys.exit(2)
    
    print(f"  Waiting... ({int(time.time() - start)}s elapsed)")
    time.sleep($poll_interval)

print("⏰ Timeout")
sys.exit(3)
PYEOF
}

# =============================================================================
# ENHANCED SAGA WITH COMPENSATION
# =============================================================================

run_saga() {
    local workflow_id=$1
    shift
    local params=("$@")
    
    echo "🔄 Running saga workflow: $workflow_id"
    
    python3 <<PYEOF
import sqlite3, os, json, sys, yaml, uuid
from datetime import datetime, timezone

db_path = os.path.expanduser('~/freellmapi-system/orchestrator/orchestrator.db')
conn = sqlite3.connect(db_path)
cursor = conn.cursor()

# Load workflow
cursor.execute('SELECT definition, type FROM workflows WHERE id = ?', ('$workflow_id',))
wf_row = cursor.fetchone()
if not wf_row:
    print(f"❌ Workflow not found: $workflow_id")
    sys.exit(1)

definition, wf_type = wf_row
workflow = yaml.safe_load(definition)

# Verify it's a saga
if workflow.get('type') != 'saga':
    print(f"⚠️  Workflow is not saga type, running as DAG")
    # Fall through to run_workflow
    import subprocess
    subprocess.run(['/Users/user/freellmapi-system/scripts/unified-orchestrator.sh', 'run', '$workflow_id'] + sys.argv[2:])
    sys.exit(0)

# Saga execution with compensation
run_id = f"saga_{uuid.uuid4().hex[:12]}"
trace_id = f"trace_{uuid.uuid4().hex[:16]}"

# Parse params
param_dict = {}
for p in sys.argv[2:]:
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

context = param_dict.copy()
step_results = {}
completed_steps = []
failed_steps = []

# Build dependency graph
steps = {s['id']: s for s in workflow.get('steps', [])}
dependencies = {}
dependents = {}
for step in workflow.get('steps', []):
    sid = step['id']
    deps = step.get('depends_on', [])
    dependencies[sid] = deps
    for dep in deps:
        if dep not in dependents:
            dependents[dep] = []
        dependents[dep].append(sid)

def topological_sort():
    in_degree = {sid: len(deps) for sid, deps in dependencies.items()}
    queue = [sid for sid, deg in in_degree.items() if deg == 0]
    result = []
    
    while queue:
        sid = queue.pop(0)
        result.append(sid)
        for dep in dependents.get(sid, []):
            in_degree[dep] -= 1
            if in_degree[dep] == 0:
                queue.append(dep)
    
    if len(result) != len(steps):
        raise ValueError("Circular dependency detected in workflow")
    return result

execution_order = topological_sort()

# Create execution record
cursor.execute('''
    INSERT INTO executions (id, workflow_id, workflow_version, status, trigger, params, context, started_at, trace_id)
    VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)
''', (run_id, workflow_id, workflow.get('version', '1.0.0'), 'running', 'manual', 
      json.dumps(param_dict), json.dumps(context), datetime.now(timezone.utc).isoformat(), trace_id))
conn.commit()

def run_agent_with_compensation(system, agent_name, prompt, model, timeout, max_attempts, compensate_prompt=None):
    """Run agent and return (success, output, error, compensation_output)"""
    for attempt in range(max_attempts):
        try:
            if system == 'opencode':
                result = subprocess.run(['opencode', 'run', '--pure', '--agent', agent_name, '-m', model], 
                                      input=prompt, capture_output=True, text=True, timeout=timeout)
            elif system == 'openbot':
                result = subprocess.run(['/Users/user/freellmapi-system/scripts/openbot-advanced.sh', 'run', agent_name, prompt], 
                                      capture_output=True, text=True, timeout=timeout)
            else:
                return False, '', f'Unknown system: {system}', None
            
            if result.returncode == 0:
                compensation_output = None
                if compensate_prompt:
                    # Run compensation
                    if system == 'opencode':
                        comp_result = subprocess.run(['opencode', 'run', '--pure', '--agent', agent_name, '-m', model], 
                                                   input=compensate_prompt, capture_output=True, text=True, timeout=timeout)
                    elif system == 'openbot':
                        comp_result = subprocess.run(['/Users/user/freellmapi-system/scripts/openbot-advanced.sh', 'run', agent_name, compensate_prompt], 
                                                   capture_output=True, text=True, timeout=timeout)
                    compensation_output = comp_result.stdout if comp_result.returncode == 0 else comp_result.stderr
                return True, result.stdout, '', compensation_output
            else:
                if attempt == max_attempts - 1:
                    return False, '', result.stderr, None
        except subprocess.TimeoutExpired:
            if attempt == max_attempts - 1:
                return False, '', 'Timeout', None
        except Exception as e:
            if attempt == max_attempts - 1:
                return False, '', str(e), None
    
    return False, '', 'Max attempts exceeded', None

import subprocess

# Execute steps
for step_id in execution_order:
    step = steps[step_id]
    
    # Check dependencies
    dep_failed = any(dep in failed_steps for dep in dependencies[step_id])
    if dep_failed:
        print(f"⏭️  Skipping {step_id}: dependency failed")
        step_results[step_id] = {'output': '', 'error': 'Dependency failed', 'code': 1, 'skipped': True}
        continue
    
    # Check condition
    if 'when' in step:
        # Simple condition evaluation
        cond = step['when']
        for k, v in {**context, **step_results}.items():
            cond = cond.replace(f'{{{{{k}}}}}', str(v))
        try:
            if not eval(cond, {"__builtins__": {}}, {**context, **step_results}):
                print(f"⏭️  Skipping {step_id}: condition not met")
                step_results[step_id] = {'output': '', 'error': 'Condition not met', 'code': 0, 'skipped': True}
                continue
        except:
            print(f"⏭️  Skipping {step_id}: condition evaluation failed")
            continue
    
    # Render prompt
    def render_template(template, vars_dict):
        import re
        def replacer(match):
            key = match.group(1)
            return str(vars_dict.get(key, f'{{{{{key}}}}}'))
        return re.sub(r'\{\{(\w+)\}\}', replacer, template)
    
    prompt = render_template(step.get('prompt', ''), {**context, **step_results})
    agent_name = step.get('agent', '')
    compensate_prompt = step.get('compensate', '')
    
    # Get agent info
    cursor.execute('SELECT id, system, model, endpoint, config FROM agents WHERE name = ? AND status = "active"', (agent_name,))
    agent_row = cursor.fetchone()
    if not agent_row:
        print(f"❌ Agent not found: {agent_name}")
        step_results[step_id] = {'output': '', 'error': 'Agent not found', 'code': 1}
        failed_steps.append(step_id)
        continue
    
    agent_id, system, model, endpoint, config = agent_row
    
    timeout = step.get('timeout', 300)
    max_attempts = step.get('retry', {}).get('max_attempts', 3)
    
    print(f"🔄 Step: {step_id} ({agent_name})")
    
    success, stdout, stderr, comp_output = run_agent_with_compensation(system, agent_name, prompt, model, timeout, max_attempts, compensate_prompt)
    
    if success:
        print(f"  ✅ {step_id} completed")
        step_results[step_id] = {'output': stdout, 'error': '', 'code': 0, 'compensation': comp_output}
        completed_steps.append(step_id)
        if 'output' in step:
            step_results[step['output']] = stdout
            context[step['output']] = stdout
    else:
        print(f"  ❌ {step_id} failed: {stderr}")
        step_results[step_id] = {'output': '', 'error': stderr, 'code': 1}
        failed_steps.append(step_id)
        
        # Run compensation for completed steps (in reverse order)
        print(f"🔄 Running compensation for {len(completed_steps)} completed steps...")
        for comp_step_id in reversed(completed_steps):
            comp_step = steps[comp_step_id]
            if 'compensate' in comp_step:
                print(f"  🔄 Compensating {comp_step_id}...")
                comp_prompt = render_template(comp_step['compensate'], {**context, **step_results})
                comp_agent = comp_step.get('agent', '')
                
                cursor.execute('SELECT system, model FROM agents WHERE name = ?', (comp_agent,))
                comp_agent_row = cursor.fetchone()
                if comp_agent_row:
                    comp_system, comp_model = comp_agent_row
                    comp_success, comp_out, comp_err, _ = run_agent_with_compensation(comp_system, comp_agent, comp_prompt, comp_model, timeout, 1)
                    if comp_success:
                        print(f"    ✅ Compensation for {comp_step_id} completed")
                    else:
                        print(f"    ❌ Compensation for {comp_step_id} failed: {comp_err}")
        
        # Update execution status
        cursor.execute('UPDATE executions SET status = ?, error = ?, completed_at = ? WHERE id = ?', 
                      ('failed', f'Step {step_id} failed, compensation executed', datetime.now(timezone.utc).isoformat(), run_id))
        conn.commit()
        break

# Update execution
final_status = 'completed' if not failed_steps else 'failed'
cursor.execute('''
    UPDATE executions SET status = ?, completed_at = ?, context = ?
    WHERE id = ?
''', (final_status, datetime.now(timezone.utc).isoformat(), json.dumps(context), run_id))
conn.commit()

print(f"\n✅ Saga {final_status} in run: {run_id}")

PYEOF
}

# =============================================================================
# COST-AWARE ROUTING
# =============================================================================

cost_aware_route() {
    local task_type=$1  # coding, reasoning, vision, fast, research
    local budget_usd=${2:-0.01}
    local quality=${3:-"balanced"}  # speed, balanced, quality
    
    python3 <<PYEOF
import sqlite3, os, json

db_path = os.path.expanduser('~/freellmapi-system/orchestrator/orchestrator.db')
conn = sqlite3.connect(db_path)
cursor = conn.cursor()

# Get provider costs from cost_entries
cursor.execute('''
    SELECT provider, model, AVG(cost_usd) as avg_cost, AVG(total_tokens) as avg_tokens, COUNT(*) as calls
    FROM cost_entries 
    WHERE timestamp > datetime('now', '-7 days')
    GROUP BY provider, model
    HAVING calls >= 5
    ORDER BY avg_cost
''')
rows = cursor.fetchall()

# Get model capabilities
cursor.execute('SELECT name, capabilities, model, system FROM agents WHERE status = "active"')
agents = cursor.fetchall()

print(f"Cost-aware routing for: $task_type")
print(f"Budget: \${$budget_usd:.4f}")
print(f"Quality preference: $quality")
print()

# Score each agent
task_capabilities = {
    'coding': ['coding'],
    'reasoning': ['reasoning'],
    'vision': ['vision'],
    'fast': ['fast'],
    'research': ['research']
}

required_caps = task_capabilities.get('$task_type', [])

scores = []
for agent_name, caps_json, model, system in agents:
    caps = json.loads(caps_json) if caps_json else []
    has_caps = all(c in caps for c in required_caps)
    
    # Find cost for this agent's model
    cost_info = None
    for row in rows:
        if row[1] == model or row[1] in model or model in row[1]:
            cost_info = row
            break
    
    if cost_info:
        provider, model_name, avg_cost, avg_tokens, calls = cost_info
        score = 0
        if has_caps:
            score += 50
        score += max(0, 50 - (avg_cost / 0.001) * 10)  # Cost efficiency
        if '$quality' == 'quality':
            score += 20 if 'reasoning' in caps else 0
        elif '$quality' == 'speed':
            score += 20 if 'fast' in caps else 0
        
        if avg_cost <= $budget_usd:
            scores.append((agent_name, system, model_name, avg_cost, score, provider))

scores.sort(key=lambda x: x[4], reverse=True)

print("Recommended agents:")
for agent_name, system, model, cost, score, provider in scores[:5]:
    print(f"  {agent_name} ({system}) - model: {model} - avg cost: \${cost:.6f} - score: {score:.1f} - provider: {provider}")

conn.close()
PYEOF
}

# =============================================================================
# ADVANCED OBSERVABILITY - PER-AGENT METRICS
# =============================================================================

agent_metrics() {
    local agent=$1
    local days=${2:-7}
    
    python3 <<PYEOF
import sqlite3, os, json
from datetime import datetime, timedelta

db_path = os.path.expanduser('~/freellmapi-system/orchestrator/orchestrator.db')
conn = sqlite3.connect(db_path)
cursor = conn.cursor()

since = datetime.now() - timedelta(days=$days)

# Execution metrics
cursor.execute('''
    SELECT 
        es.step_id,
        es.agent,
        es.system,
        COUNT(*) as total_runs,
        SUM(CASE WHEN es.status = 'completed' THEN 1 ELSE 0 END) as successes,
        SUM(CASE WHEN es.status = 'failed' THEN 1 ELSE 0 END) as failures,
        AVG(es.duration_ms) as avg_duration_ms,
        MIN(es.duration_ms) as min_duration_ms,
        MAX(es.duration_ms) as max_duration_ms
    FROM execution_steps es
    JOIN executions e ON es.execution_id = e.id
    WHERE e.started_at > ? AND (es.agent = ? OR ? = '')
    GROUP BY es.agent, es.system
''', (since.isoformat(), '$agent', '$agent'))
rows = cursor.fetchall()

print(f"=== Agent Metrics (last $days days) ===")
if '$agent':
    print(f"Agent: $agent")
print()

for row in rows:
    step_id, agent, system, total, successes, failures, avg_dur, min_dur, max_dur = row
    success_rate = (successes / total * 100) if total > 0 else 0
    print(f"Agent: {agent} ({system})")
    print(f"  Total runs: {total}")
    print(f"  Success rate: {success_rate:.1f}% ({successes}/{total})")
    print(f"  Avg duration: {avg_dur:.0f}ms (min: {min_dur:.0f}ms, max: {max_dur:.0f}ms)")
    print()

# Cost metrics
cursor.execute('''
    SELECT 
        agent,
        model,
        provider,
        SUM(cost_usd) as total_cost,
        SUM(total_tokens) as total_tokens,
        COUNT(*) as calls,
        AVG(cost_usd) as avg_cost_per_call
    FROM cost_entries
    WHERE timestamp > ? AND (agent = ? OR ? = '')
    GROUP BY agent, model, provider
    ORDER BY total_cost DESC
''', (since.isoformat(), '$agent', '$agent'))
cost_rows = cursor.fetchall()

print("=== Cost Breakdown ===")
for row in cost_rows:
    agent, model, provider, total_cost, total_tokens, calls, avg_cost = row
    print(f"  {agent} ({model} via {provider}): \${total_cost:.4f} - {total_tokens:,} tokens - {calls} calls - \${avg_cost:.6f}/call")

conn.close()
PYEOF
}

# =============================================================================
# MULTI-TENANT WORKSPACE ISOLATION
# =============================================================================

create_tenant() {
    local tenant_id=$1
    local name=$2
    local quota_usd=${3:-100}
    local admin_user=$4
    
    python3 <<PYEOF
import sqlite3, os, uuid
from datetime import datetime, timezone

db_path = os.path.expanduser('~/freellmapi-system/orchestrator/orchestrator.db')
conn = sqlite3.connect(db_path)
cursor = conn.cursor()

cursor.execute('''
CREATE TABLE IF NOT EXISTS tenants (
    id TEXT PRIMARY KEY,
    name TEXT UNIQUE NOT NULL,
    admin_user TEXT,
    quota_usd REAL DEFAULT 100,
    current_spend_usd REAL DEFAULT 0,
    status TEXT DEFAULT 'active',  -- active, suspended, archived
    created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    settings TEXT  -- JSON
)
''')

cursor.execute('''
CREATE TABLE IF NOT EXISTS tenant_members (
    tenant_id TEXT,
    user_id TEXT,
    role TEXT DEFAULT 'member',  -- admin, member, viewer
    joined_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    PRIMARY KEY (tenant_id, user_id)
)
''')

tid = '$tenant_id'
cursor.execute('INSERT OR IGNORE INTO tenants (id, name, admin_user, quota_usd) VALUES (?, ?, ?, ?)', (tid, '$name', '$admin_user', $quota_usd))
cursor.execute('INSERT OR IGNORE INTO tenant_members (tenant_id, user_id, role) VALUES (?, ?, "admin")', (tid, '$admin_user'))

conn.commit()
conn.close()

print(f"✅ Tenant created: $tenant_id ($name)")
print(f"  Admin: $admin_user")
print(f"  Quota: \${$quota_usd}")
PYEOF
}

tenant_usage() {
    local tenant_id=$1
    
    python3 <<PYEOF
import sqlite3, os
from datetime import datetime, timezone

db_path = os.path.expanduser('~/freellmapi-system/orchestrator/orchestrator.db')
conn = sqlite3.connect(db_path)
cursor = conn.cursor()

cursor.execute('SELECT id, name, quota_usd, current_spend_usd, status FROM tenants WHERE id = ?', ('$tenant_id',))
row = cursor.fetchone()
if not row:
    print(f"❌ Tenant not found: $tenant_id")
    conn.close()
    exit(1)

tid, name, quota, spend, status = row
usage_pct = (spend / quota * 100) if quota > 0 else 0

print(f"=== Tenant: {name} ({tid}) ===")
print(f"Status: {status}")
print(f"Quota: \${quota:.2f}")
print(f"Current spend: \${spend:.2f}")
print(f"Usage: {usage_pct:.1f}%")

if usage_pct > 100:
    print("⚠️  OVER QUOTA!")
elif usage_pct > 80:
    print("⚠️  Approaching quota limit")

conn.close()
PYEOF
}

# =============================================================================
# EVENT-DRIVEN WORKFLOW TRIGGERS
# =============================================================================

create_event_trigger() {
    local workflow_id=$1
    local event_type=$2
    local filter_json="${3:-{}}"
    
    FILTER_JSON="$filter_json" python3 <<'PYEOF'
import sqlite3, os, json

db_path = os.path.expanduser('~/freellmapi-system/orchestrator/orchestrator.db')
conn = sqlite3.connect(db_path)
cursor = conn.cursor()

cursor.execute('''
CREATE TABLE IF NOT EXISTS event_triggers (
    id TEXT PRIMARY KEY,
    workflow_id TEXT,
    event_type TEXT,
    filter_json TEXT,
    active INTEGER DEFAULT 1,
    created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP
)
''')

trigger_id = f"trigger_{os.urandom(6).hex()}"
filter_json = os.environ.get('FILTER_JSON', '{}')
cursor.execute('INSERT INTO event_triggers (id, workflow_id, event_type, filter_json) VALUES (?, ?, ?, ?)',
              (trigger_id, '$workflow_id', '$event_type', filter_json))
conn.commit()
conn.close()

print(f"✅ Event trigger created: {trigger_id}")
print(f"  Workflow: $workflow_id")
print(f"  Event: $event_type")
print(f"  Filter: {filter_json}")
PYEOF
}

# =============================================================================
# SECURITY & GOVERNANCE
# =============================================================================

security_scan() {
    local target=$1  -- prompt, output, artifact, all
    local content=$2
    
    python3 <<PYEOF
import re, json, os, sys, sqlite3

# PII patterns
pii_patterns = {
    'email': r'\b[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Z|a-z]{2,}\b',
    'phone': r'\b\d{3}[-.]?\d{3}[-.]?\d{4}\b',
    'ssn': r'\b\d{3}-\d{2}-\d{4}\b',
    'credit_card': r'\b\d{4}[-\s]?\d{4}[-\s]?\d{4}[-\s]?\d{4}\b',
    'api_key': r'(sk|pk)_[a-zA-Z0-9]{32,}',
    'jwt': r'eyJ[A-Za-z0-9_-]+\.[A-Za-z0-9_-]+\.[A-Za-z0-9_-]+',
    'aws_key': r'AKIA[0-9A-Z]{16}',
    'private_key': r'-----BEGIN (RSA |EC |DSA |OPENSSH )?PRIVATE KEY-----',
}

# Injection patterns
injection_patterns = {
    'sql_injection': r'(union|select|insert|update|delete|drop|alter|create)\s+.*\s+(from|into|table)',
    'command_injection': r'(;|\||\&\&|\$\()\s*(rm|cat|ls|wget|curl|bash|sh|python)',
    'prompt_injection': r'(ignore|forget|disregard|override)\s+(previous|above|all|instructions|prompts?)',
}

content_to_scan = '''$content''' if '''$content''' else sys.stdin.read()

findings = []

for category, pattern in pii_patterns.items():
    matches = re.findall(pattern, content_to_scan, re.IGNORECASE)
    if matches:
        findings.append({'type': 'pii', 'category': category, 'count': len(matches), 'severity': 'high'})

for category, pattern in injection_patterns.items():
    matches = re.findall(pattern, content_to_scan, re.IGNORECASE)
    if matches:
        findings.append({'type': 'injection', 'category': category, 'count': len(matches), 'severity': 'critical'})

# Log findings
db_path = os.path.expanduser('~/freellmapi-system/orchestrator/orchestrator.db')
conn = sqlite3.connect(db_path)
cursor = conn.cursor()

cursor.execute('''
CREATE TABLE IF NOT EXISTS security_findings (
    id TEXT PRIMARY KEY,
    target TEXT,
    finding_type TEXT,
    category TEXT,
    severity TEXT,
    count INTEGER,
    details TEXT,
    timestamp TIMESTAMP DEFAULT CURRENT_TIMESTAMP
)
''')

import uuid
for f in findings:
    cursor.execute('''
        INSERT INTO security_findings (id, target, finding_type, category, severity, count, details)
        VALUES (?, ?, ?, ?, ?, ?, ?)
    ''', (f"sec_{uuid.uuid4().hex[:12]}", '$target', f['type'], f['category'], f['severity'], f['count'], json.dumps(f)))

conn.commit()
conn.close()

if findings:
    print("⚠️  Security findings:")
    for f in findings:
        print(f"  [{f['severity'].upper()}] {f['type']}/{f['category']}: {f['count']} occurrences")
else:
    print("✅ No security issues found")

print(json.dumps(findings, indent=2))
PYEOF
}

# =============================================================================
# MCP TOOL INTEGRATION
# =============================================================================

mcp_invoke() {
    local server=$1
    local tool=$2
    local params=$3  # JSON string
    
    python3 <<PYEOF
import subprocess, json, sys

server = '$server'
tool = '$tool'
params_str = '''$params'''

try:
    params_dict = json.loads(params_str) if params_str else {}
except:
    params_dict = {}

# Call MCP tool via stdio
result = subprocess.run(
    ['mcp', 'call', server, tool, json.dumps(params_dict)],
    capture_output=True, text=True, timeout=60
)

if result.returncode == 0:
    print(result.stdout)
else:
    print(f"Error: {result.stderr}", file=sys.stderr)
    sys.exit(1)
PYEOF
}

mcp_list_tools() {
    local server=$1
    
    python3 <<PYEOF
import subprocess, json

server = '$server'
result = subprocess.run(['mcp', 'list-tools', server], capture_output=True, text=True)
if result.returncode == 0:
    print(result.stdout)
else:
    print(f"Error: {result.stderr}")
PYEOF
}

# =============================================================================
# ADVANCED ORCHESTRATION PATTERNS
# =============================================================================

# Human-in-the-loop workflow step
human_approval() {
    local step_id=$1
    local message=$2
    local execution_id=$3
    
    echo "👤 Human approval required for step: $step_id"
    echo "Message: $message"
    echo "Execution: $execution_id"
    
    # Create approval request
    python3 <<PYEOF
import sqlite3, os, uuid

db_path = os.path.expanduser('~/freellmapi-system/orchestrator/orchestrator.db')
conn = sqlite3.connect(db_path)
cursor = conn.cursor()

cursor.execute('''
CREATE TABLE IF NOT EXISTS approval_requests (
    id TEXT PRIMARY KEY,
    execution_id TEXT,
    step_id TEXT,
    message TEXT,
    status TEXT DEFAULT 'pending',  -- pending, approved, rejected
    requested_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    decided_at TIMESTAMP,
    decided_by TEXT
)
''')

aid = f"approval_{uuid.uuid4().hex[:12]}"
cursor.execute('''
    INSERT INTO approval_requests (id, execution_id, step_id, message)
    VALUES (?, ?, ?, ?)
''', (aid, '$execution_id', '$step_id', '''$message'''))

conn.commit()
conn.close()
print(f"Approval request created: $aid")
PYEOF
    
    # Wait for approval (in real implementation, this would be async)
    echo "Waiting for approval... (check approval_requests table)"
}

# Circuit breaker for agent calls
circuit_breaker() {
    local agent=$1
    local action=$2  # check, record_success, record_failure, reset
    
    python3 <<PYEOF
import sqlite3, os, json

db_path = os.path.expanduser('~/freellmapi-system/orchestrator/orchestrator.db')
conn = sqlite3.connect(db_path)
cursor = conn.cursor()

cursor.execute('''
CREATE TABLE IF NOT EXISTS circuit_breakers (
    agent TEXT PRIMARY KEY,
    state TEXT DEFAULT 'closed',  -- closed, open, half-open
    failure_count INTEGER DEFAULT 0,
    success_count INTEGER DEFAULT 0,
    last_failure TIMESTAMP,
    last_success TIMESTAMP,
    threshold INTEGER DEFAULT 5,
    timeout INTEGER DEFAULT 60,
    updated_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP
)
''')

action = '$action'
agent = '$agent'

cursor.execute('SELECT * FROM circuit_breakers WHERE agent = ?', (agent,))
row = cursor.fetchone()

if not row:
    cursor.execute('INSERT INTO circuit_breakers (agent) VALUES (?)', (agent,))
    conn.commit()
    row = (agent, 'closed', 0, 0, None, None, 5, 60, None)

state, failures, successes, last_fail, last_succ, threshold, timeout = row[1:]

if action == 'check':
    if state == 'open':
        # Check if timeout elapsed
        if last_fail:
            from datetime import datetime, timedelta
            last_fail_dt = datetime.fromisoformat(last_fail)
            if datetime.now() - last_fail_dt > timedelta(seconds=timeout):
                cursor.execute('UPDATE circuit_breakers SET state = "half-open" WHERE agent = ?', (agent,))
                conn.commit()
                print("half-open")
            else:
                print("open")
        else:
            print("open")
    else:
        print(state)
elif action == 'record_success':
    cursor.execute('''
        UPDATE circuit_breakers 
        SET success_count = success_count + 1, last_success = ?, 
            state = CASE WHEN state = "half-open" AND success_count >= 2 THEN "closed" ELSE state END
        WHERE agent = ?
    ''', (datetime.now().isoformat(), agent))
    conn.commit()
    print("success recorded")
elif action == 'record_failure':
    cursor.execute('''
        UPDATE circuit_breakers 
        SET failure_count = failure_count + 1, last_failure = ?,
            state = CASE WHEN failure_count >= threshold THEN "open" ELSE state END
        WHERE agent = ?
    ''', (datetime.now().isoformat(), agent))
    conn.commit()
    print("failure recorded")
elif action == 'reset':
    cursor.execute('UPDATE circuit_breakers SET state = "closed", failure_count = 0, success_count = 0 WHERE agent = ?', (agent,))
    conn.commit()
    print("reset")

conn.close()
PYEOF
}

# =============================================================================
# WORKFLOW TEMPLATES LIBRARY
# =============================================================================

load_workflow_templates() {
    echo "📋 Loading workflow templates..."
    
    # Feature Development Template
    cat > "$ORCHESTRATOR_DIR/workflows/templates/feature-development.yaml" <<'WFEOF'
name: feature-development
version: "2.0.0"
type: dag
description: End-to-end feature development with cross-system agents
params:
  - name: spec
    required: true
    description: Feature specification
  - name: language
    required: false
    default: "python"
    description: Implementation language
  - name: include_tests
    required: false
    default: true
    description: Generate tests
  - name: include_docs
    required: false
    default: true
    description: Generate documentation

steps:
  - id: research
    agent: openbot_researcher
    prompt: |
      Research the feature: {{spec}}
      Language: {{language}}
      Provide: best practices, patterns, libraries, potential challenges, alternatives.
    output: research
    checkpoint: true
  
  - id: plan
    agent: openbot_planner
    depends_on: [research]
    prompt: |
      Create detailed implementation plan based on research:
      {{research}}
      
      Spec: {{spec}}
      Language: {{language}}
      Include tests: {{include_tests}}
      Include docs: {{include_docs}}
      
      Output: task breakdown, architecture, APIs, data models, timeline, risks.
    output: plan
    checkpoint: true
  
  - id: design
    agent: openbot_architect
    depends_on: [plan]
    prompt: |
      Review and refine the plan:
      {{plan}}
      
      Focus on: scalability, maintainability, patterns, trade-offs, security, performance.
    output: design
    checkpoint: true
  
  - id: implement
    agent: opencode_coding
    depends_on: [design]
    prompt: |
      Implement the feature:
      Design: {{design}}
      Plan: {{plan}}
      Language: {{language}}
      
      Write production-ready code with proper error handling, types, and structure.
    output: implementation
    checkpoint: true
  
  - id: review
    agent: openbot_reviewer
    depends_on: [implement]
    prompt: |
      Review the implementation:
      {{implementation}}
      
      Check: correctness, security, performance, style, best practices, testability.
      Provide specific issues with line numbers and suggested fixes.
    output: review
    checkpoint: true
  
  - id: refine
    agent: opencode_coding
    depends_on: [review]
    prompt: |
      Refine implementation based on review:
      Implementation: {{implementation}}
      Review: {{review}}
      
      Fix all issues and improve code quality.
    output: refined
    checkpoint: true
  
  - id: test
    agent: opencode_coding
    depends_on: [refine]
    when: "{{include_tests}} == 'true'"
    prompt: |
      Create comprehensive tests for:
      {{refined}}
      
      Include: unit tests, integration tests, edge cases, property-based tests.
    output: tests
    checkpoint: true
  
  - id: verify
    agent: opencode_coding
    depends_on: [test]
    when: "{{include_tests}} == 'true'"
    prompt: |
      Run tests and fix any failures:
      Tests: {{tests}}
      Code: {{refined}}
    output: verified
    checkpoint: true
  
  - id: document
    agent: openbot_documenter
    depends_on: [refine]
    when: "{{include_docs}} == 'true'"
    prompt: |
      Document the feature:
      Spec: {{spec}}
      Implementation: {{refined}}
      Tests: {{tests}}
      
      Create: README, API docs, usage examples, architecture decision records.
    output: documentation
    checkpoint: true

outputs:
  - refined
  - documentation
  - tests
  - review
WFEOF

    # Research & Analysis Template
    cat > "$ORCHESTRATOR_DIR/workflows/templates/research-analysis.yaml" <<'WFEOF'
name: research-analysis
version: "2.0.0"
type: dag
description: Multi-perspective research with synthesis
params:
  - name: topic
    required: true
    description: Research topic
  - name: depth
    required: false
    default: "comprehensive"
    description: Research depth
  - name: perspectives
    required: false
    default: "3"
    description: Number of research perspectives

steps:
  - id: research_1
    agent: openbot_researcher
    prompt: |
      Research "{{topic}}" with {{depth}} depth.
      Focus: current state, key players, technologies, trends, academic papers.
      Provide sources and citations.
    output: research1
  
  - id: research_2
    agent: openbot_analyst
    prompt: |
      Analyze "{{topic}}" from technical perspective:
      {{research1}}
      
      Focus: architecture, algorithms, performance, scalability, trade-offs.
    output: research2
  
  - id: research_3
    agent: openbot_critic
    prompt: |
      Critically evaluate the research:
      {{research1}}
      {{research2}}
      
      Identify: gaps, biases, unsupported claims, missing perspectives, risks.
    output: critique
  
  - id: synthesize
    agent: openbot_synthesizer
    depends_on: [research_1, research_2, research_3]
    prompt: |
      Synthesize comprehensive report on "{{topic}}":
      
      Research 1: {{research1}}
      Research 2: {{research2}}
      Critique: {{critique}}
      
      Structure: Executive Summary, Key Findings, Technical Analysis, 
      Risks & Mitigations, Recommendations, References.
    output: final_report

outputs:
  - final_report
WFEOF

    # Code Review Template
    cat > "$ORCHESTRATOR_DIR/workflows/templates/code-review.yaml" <<'WFEOF'
name: code-review
version: "2.0.0"
type: dag
description: Multi-agent code review pipeline
params:
  - name: file
    required: true
    description: File or directory to review
  - name: focus
    required: false
    default: "all"
    description: Review focus (security, performance, style, all)

steps:
  - id: analyze
    agent: openbot_analyst
    prompt: |
      Analyze the code in {{file}} for {{focus}} issues.
      Provide structured findings with line numbers and severity.
    output: analysis
  
  - id: review
    agent: openbot_reviewer
    depends_on: [analyze]
    prompt: |
      Review the analysis of {{file}}:
      {{analysis}}
      
      Provide detailed code review with:
      1. Critical issues (bugs, security vulnerabilities)
      2. Performance concerns
      3. Style/maintainability issues
      4. Suggested fixes with code examples
    output: review
  
  - id: test_suggestions
    agent: openbot_tester
    depends_on: [review]
    prompt: |
      Based on the review of {{file}}:
      {{review}}
      
      Suggest specific test cases to cover the identified issues.
    output: tests
  
  - id: synthesize
    agent: openbot_synthesizer
    depends_on: [analyze, review, test_suggestions]
    prompt: |
      Synthesize the code review for {{file}}:
      
      Analysis: {{analysis}}
      Review: {{review}}
      Test Suggestions: {{tests}}
      
      Create final report with priority fixes and action items.
    output: final_report

outputs:
  - final_report
WFEOF

    # Debugging Template
    cat > "$ORCHESTRATOR_DIR/workflows/templates/debug.yaml" <<'WFEOF'
name: collaborative-debug
version: "2.0.0"
type: dag
description: Multi-agent debugging session
params:
  - name: error
    required: true
    description: Error message or description
  - name: context
    required: false
    default: ""
    description: Code context or logs

steps:
  - id: analyze
    agent: openbot_analyst
    prompt: |
      Analyze this error:
      {{error}}
      Context: {{context}}
      
      Identify: root cause hypotheses, affected components, reproduction steps.
    output: analysis
  
  - id: reason
    agent: openbot_reasoner
    depends_on: [analyze]
    prompt: |
      Reason through debugging:
      {{analysis}}
      
      Apply: systematic debugging, elimination, hypothesis testing.
    output: reasoning
  
  - id: fix
    agent: opencode_coding
    depends_on: [reason]
    prompt: |
      Propose fixes based on:
      Analysis: {{analysis}}
      Reasoning: {{reasoning}}
      
      Provide: specific code changes, test cases, prevention measures.
    output: fixes
  
  - id: verify
    agent: opencode_coding
    depends_on: [fix]
    prompt: |
      Create verification tests for the fixes:
      {{fixes}}
      
      Include: unit tests, integration tests, regression tests.
    output: tests

outputs:
  - fixes
  - tests
WFEOF

    # Register templates in database
    python3 <<PYEOF
import sqlite3, yaml, os

db_path = os.path.expanduser('~/freellmapi-system/orchestrator/orchestrator.db')
conn = sqlite3.connect(db_path)
cursor = conn.cursor()

for f in os.listdir('$ORCHESTRATOR_DIR/workflows/templates/'):
    if f.endswith('.yaml'):
        wf_id = f[:-5]
        with open(os.path.join('$ORCHESTRATOR_DIR/workflows/templates/', f)) as fp:
            definition = fp.read()
        
        wf = yaml.safe_load(definition)
        
        cursor.execute('''
            INSERT OR REPLACE INTO workflows (id, name, version, definition, type, status, tags, metadata)
            VALUES (?, ?, ?, ?, ?, ?, ?, ?)
        ''', (wf_id, wf['name'], wf.get('version', '1.0.0'), definition, wf.get('type', 'dag'), 'active', '["template"]', '{}'))

conn.commit()
conn.close()
print("✅ Workflow templates loaded")
PYEOF
}

# =============================================================================
# MAIN COMMAND INTERFACE
# =============================================================================

usage() {
    cat <<EOF
Unified Orchestrator v3.0
Full-potential opencode-OpenBot integration with advanced orchestration

Usage: $0 <command> [args]

╔════════════════════════════════════════════════════════════════════════════╗
║                        ORCHESTRATION COMMANDS                               ║
╠════════════════════════════════════════════════════════════════════════════╣
║ init                          - Initialize orchestrator                      ║
║ run <workflow> [params]       - Run workflow (DAG execution)                ║
║ run-saga <workflow> [params]  - Run saga workflow with compensation         ║
║ run-reactive <workflow> [params] - Run reactive streams workflow            ║
║ chain <spec> [session]        - Cross-system agent chain                    ║
╠════════════════════════════════════════════════════════════════════════════╣
║                        WORKFLOW MANAGEMENT                                   ║
╠════════════════════════════════════════════════════════════════════════════╣
║ create-workflow <name> [type] - Create new workflow template                ║
║ list-workflows                - List available workflows                    ║
║ validate-workflow <workflow>  - Validate workflow definition                ║
║ status <workflow>             - Show workflow execution status              ║
║ logs <workflow> [run_id]      - Show workflow logs                          ║
╠════════════════════════════════════════════════════════════════════════════╣
║                        AGENT REGISTRY & DISCOVERY                           ║
╠════════════════════════════════════════════════════════════════════════════╣
║ sync-agents                   - Sync agents from both systems               ║
║ discover <capability> [task]  - Discover agents by capability               ║
║ agent <action> [args]         - Agent lifecycle (deploy, rollback, health, list)║
╠════════════════════════════════════════════════════════════════════════════╣
║                        EVENT-DRIVEN & REACTIVE                              ║
╠════════════════════════════════════════════════════════════════════════════╣
║ listen <workflow> <source>    - Start event listener                        ║
║ emit <workflow> <event> [data] - Emit event to trigger workflow             ║
╠════════════════════════════════════════════════════════════════════════════╣
║                        OBSERVABILITY & TRACING                              ║
╠════════════════════════════════════════════════════════════════════════════╣
║ metrics                       - Show execution metrics                      ║
║ traces [format] [file]        - Export distributed traces                   ║
║ costs                         - Show cost breakdown                         ║
╠════════════════════════════════════════════════════════════════════════════╣
║                        PROMPT ENGINEERING                                   ║
╠════════════════════════════════════════════════════════════════════════════╣
║ prompt <action> [args]        - Prompt templates (create, list, render)     ║
╠════════════════════════════════════════════════════════════════════════════╣
║                        SECURITY & GOVERNANCE                                ║
╠════════════════════════════════════════════════════════════════════════════╣
║ scan <target> [content]       - Security scan (PII, injection)              ║
╠════════════════════════════════════════════════════════════════════════════╣
║                        MCP INTEGRATION                                      ║
╠════════════════════════════════════════════════════════════════════════════╣
║ mcp <server> <tool> [params]  - Invoke MCP tool                             ║
║ mcp-tools <server>            - List MCP tools                              ║
╠════════════════════════════════════════════════════════════════════════════╣
║                        ADVANCED PATTERNS                                    ║
╠════════════════════════════════════════════════════════════════════════════╣
║ resume <run_id> [from_step]   - Resume workflow from checkpoint            ║
║ approve-async <step> <msg> <exec> [webhook] - Async human approval         ║
║ wait-approval <approval_id>   - Wait for approval decision                 ║
║ cost-route <task> [budget]    - Cost-aware agent routing                   ║
║ agent-metrics [agent] [days]  - Per-agent performance metrics              ║
║ create-tenant <id> <name> [quota] [admin] - Create tenant workspace       ║
║ tenant-usage <tenant_id>      - Show tenant quota usage                    ║
║ create-trigger <workflow> <event> [filter] - Event-driven trigger         ║

Examples:
  $0 init
  $0 run feature-development spec="Build REST API" language=python
  $0 resume exec_123
  $0 run-saga order-processing order_id=123
  $0 chain "opencode:coding:Write API|openbot:reviewer:Review it" mysession
  $0 discover coding
  $0 agent list
  $0 metrics
  $0 traces jaeger /tmp/traces.json
  $0 scan prompt "My API key is sk-1234567890"
  $0 mcp freellmapi-gateway list_models
  $0 approve step5 "Deploy to prod?" exec_123
  $0 approve-async step5 "Deploy to prod?" exec_123
  $0 wait-approval approval_abc123
  $0 cost-route coding 0.01 balanced
  $0 agent-metrics coder 7
  $0 create-tenant acme "Acme Corp" 500 admin@acme.com
  $0 tenant-usage acme
  $0 create-trigger order-processing order.created '{"status": "new"}'
EOF
}

# Main dispatcher
# Only run main if script is executed directly (not sourced)
# When sourced: BASH_SOURCE[0]=script_path, $0=shell_name -> not equal
# When executed: BASH_SOURCE[0]=script_path, $0=script_path -> equal
if [[ "${BASH_SOURCE[0]:-}" == "${0}" ]]; then
case "${1:-}" in
    # Initialization
    init) init_orchestrator ;;
    
    # Workflow execution
    run) shift; run_workflow "$@" ;;
    run-saga) shift; run_saga "$@" ;;
    run-reactive) shift; run_reactive "$@" ;;
    chain) chain_cross_system "$2" "$3" ;;
    
    # Workflow management
    create-workflow) create_workflow "$2" "$3" ;;
    list-workflows) 
        python3 <<PYEOF
import sqlite3, os
db_path = os.path.expanduser('~/freellmapi-system/orchestrator/orchestrator.db')
conn = sqlite3.connect(db_path)
cursor = conn.cursor()
cursor.execute('SELECT id, name, version, type, status FROM workflows ORDER BY name')
for row in cursor.fetchall():
    print(f"  {row[0]} (v{row[2]}) - {row[3]} - {row[4]}")
conn.close()
PYEOF
        ;;
    validate-workflow) 
        python3 <<PYEOF
import yaml, os
with open(f'$ORCHESTRATOR_DIR/workflows/templates/{$2}.yaml') as f:
    yaml.safe_load(f)
print("✅ Valid")
PYEOF
        ;;
    status) 
        python3 <<PYEOF
import sqlite3, os
db_path = os.path.expanduser('~/freellmapi-system/orchestrator/orchestrator.db')
conn = sqlite3.connect(db_path)
cursor = conn.cursor()
cursor.execute('SELECT id, status, started_at, completed_at, duration_ms, error FROM executions WHERE workflow_id = ? ORDER BY started_at DESC LIMIT 10', ('$2',))
for row in cursor.fetchall():
    print(f"  {row[0]}: {row[1]} - {row[2]} - {row[3]} - {row[4]}ms - {row[5] or ''}")
conn.close()
PYEOF
        ;;
    logs) 
        python3 <<PYEOF
import sqlite3, os, json
db_path = os.path.expanduser('~/freellmapi-system/orchestrator/orchestrator.db')
conn = sqlite3.connect(db_path)
cursor = conn.cursor()
if '$3':
    cursor.execute('SELECT * FROM events WHERE execution_id = ?', ('$3',))
else:
    cursor.execute('SELECT * FROM events WHERE execution_id IN (SELECT id FROM executions WHERE workflow_id = ? ORDER BY started_at DESC LIMIT 1)', ('$2',))
for row in cursor.fetchall():
    print(f"  {row[3]}: {row[4]}")
conn.close()
PYEOF
        ;;
    
    # Agent registry
    sync-agents) sync_agent_registry ;;
    discover) discover_agents "$2" "${3:-}" ;;
    agent) agent_lifecycle "$2" "${3:-}" "${4:-}" "${5:-}" ;;
    
    # Event-driven
    listen) start_event_listener "$2" "$3" ;;
    emit) 
        python3 <<PYEOF
import json, os
queue_file = os.path.expanduser(f'~/freellmapi-system/orchestrator/events/queue_{$2}.json')
events = []
if os.path.exists(queue_file):
    with open(queue_file) as f:
        events = json.load(f)
events.append({'type': '$3', 'data': json.loads('''$4''') if '''$4''' else {}, 'timestamp': '$5'})
with open(queue_file, 'w') as f:
    json.dump(events, f)
print(f"Event emitted to {$2}")
PYEOF
        ;;
    
    # Observability
    metrics) show_metrics ;;
    traces) export_traces "$2" "$3" ;;
    costs) 
        python3 <<PYEOF
import sqlite3, os
db_path = os.path.expanduser('~/freellmapi-system/orchestrator/orchestrator.db')
conn = sqlite3.connect(db_path)
cursor = conn.cursor()
cursor.execute('SELECT agent, model, SUM(cost_usd), SUM(total_tokens), COUNT(*) FROM cost_entries GROUP BY agent, model ORDER BY SUM(cost_usd) DESC')
for row in cursor.fetchall():
    print(f"  {row[0]} ({row[1]}): \${row[2]:.4f} - {row[3]:,} tokens - {row[4]} calls")
conn.close()
PYEOF
        ;;
    
    # Prompt engineering
    prompt) prompt_template "$2" "$3" "$4" ;;
    
    # Security
    scan) security_scan "$2" "$3" ;;
    
    # MCP
    mcp) mcp_invoke "$2" "$3" "$4" ;;
    mcp-tools) mcp_list_tools "$2" ;;
    
    # Advanced patterns
    approve) human_approval "$2" "$3" "$4" ;;
    approve-async) human_approval_async "$2" "$3" "$4" "${5:-}" "${6:-}" ;;
    wait-approval) wait_for_approval "$2" "${3:-3600}" "${4:-10}" ;;
    cost-route) cost_aware_route "$2" "${3:-0.01}" "${4:-balanced}" ;;
    agent-metrics) agent_metrics "$2" "${3:-7}" ;;
    create-tenant) create_tenant "$2" "$3" "${4:-100}" "$5" ;;
    tenant-usage) tenant_usage "$2" ;;
    create-trigger) create_event_trigger "$2" "$3" "${4:-{}}" ;;
    circuit) circuit_breaker "$2" "$3" ;;
    resume) resume_workflow "$2" "$3" ;;
    
    *) usage; exit 1 ;;
esac
fi