#!/usr/bin/env bash
# oc-ob-bridge-v2.sh - Enhanced Opencode-OpenBot Bridge v2
# Bidirectional agent invocation, unified workflow engine, real-time context sync,
# GraphQL API gateway, advanced orchestration patterns (map-reduce, pipeline, swarm),
# distributed tracing, unified CLI

set -euo pipefail

BRIDGE_DIR="${HOME}/.freellmapi/bridge-v2"
REDIS_HOST="${REDIS_HOST:-127.0.0.1}"
REDIS_PORT="${REDIS_PORT:-6379}"
GRAPHQL_PORT="${GRAPHQL_PORT:-4001}"
WS_PORT="${WS_PORT:-4002}"
WORKFLOW_DB="${BRIDGE_DIR}/workflows.db"
CONTEXT_DB="${BRIDGE_DIR}/context.db"
TRACE_DB="${BRIDGE_DIR}/traces.db"
AGENT_REGISTRY="${BRIDGE_DIR}/agents.json"
MESSAGE_BUS_STREAM="bridge:messages"
CONTEXT_STREAM="bridge:context"
TRACE_STREAM="bridge:traces"

mkdir -p "${BRIDGE_DIR}"

log() { echo "[$(date '+%H:%M:%S')] $*"; }
err() { echo "[$(date '+%H:%M:%S')] ERROR: $*" >&2; }

redis_cli() { redis-cli -h "${REDIS_HOST}" -p "${REDIS_PORT}" "$@"; }

init_databases() {
    sqlite3 "${WORKFLOW_DB}" <<'EOF'
CREATE TABLE IF NOT EXISTS workflows (
    id TEXT PRIMARY KEY,
    name TEXT NOT NULL,
    type TEXT NOT NULL,
    definition TEXT NOT NULL,
    status TEXT DEFAULT 'pending',
    created_at INTEGER DEFAULT (strftime('%s','now')),
    updated_at INTEGER DEFAULT (strftime('%s','now')),
    checkpoint TEXT,
    metadata TEXT
);
CREATE TABLE IF NOT EXISTS workflow_executions (
    id TEXT PRIMARY KEY,
    workflow_id TEXT NOT NULL,
    status TEXT DEFAULT 'running',
    input TEXT,
    output TEXT,
    started_at INTEGER DEFAULT (strftime('%s','now')),
    completed_at INTEGER,
    error TEXT,
    trace_id TEXT,
    FOREIGN KEY (workflow_id) REFERENCES workflows(id)
);
CREATE TABLE IF NOT EXISTS workflow_steps (
    id TEXT PRIMARY KEY,
    execution_id TEXT NOT NULL,
    step_name TEXT NOT NULL,
    agent_type TEXT NOT NULL,
    agent_id TEXT,
    input TEXT,
    output TEXT,
    status TEXT DEFAULT 'pending',
    started_at INTEGER,
    completed_at INTEGER,
    error TEXT,
    compensation TEXT,
    retry_count INTEGER DEFAULT 0,
    FOREIGN KEY (execution_id) REFERENCES workflow_executions(id)
);
CREATE TABLE IF NOT EXISTS saga_compensations (
    id TEXT PRIMARY KEY,
    execution_id TEXT NOT NULL,
    step_name TEXT NOT NULL,
    compensation_action TEXT NOT NULL,
    status TEXT DEFAULT 'pending',
    executed_at INTEGER,
    FOREIGN KEY (execution_id) REFERENCES workflow_executions(id)
);
CREATE INDEX IF NOT EXISTS idx_exec_workflow ON workflow_executions(workflow_id);
CREATE INDEX IF NOT EXISTS idx_step_exec ON workflow_steps(execution_id);
CREATE INDEX IF NOT EXISTS idx_saga_exec ON saga_compensations(execution_id);
EOF

    sqlite3 "${CONTEXT_DB}" <<'EOF'
CREATE TABLE IF NOT EXISTS contexts (
    id TEXT PRIMARY KEY,
    session_id TEXT NOT NULL,
    agent_id TEXT NOT NULL,
    agent_type TEXT NOT NULL,
    content TEXT NOT NULL,
    vector BLOB,
    version INTEGER DEFAULT 1,
    created_at INTEGER DEFAULT (strftime('%s','now')),
    updated_at INTEGER DEFAULT (strftime('%s','now')),
    crdt_state TEXT
);
CREATE TABLE IF NOT EXISTS context_links (
    id TEXT PRIMARY KEY,
    source_context_id TEXT NOT NULL,
    target_context_id TEXT NOT NULL,
    link_type TEXT NOT NULL,
    strength REAL DEFAULT 1.0,
    created_at INTEGER DEFAULT (strftime('%s','now')),
    FOREIGN KEY (source_context_id) REFERENCES contexts(id),
    FOREIGN KEY (target_context_id) REFERENCES contexts(id)
);
CREATE TABLE IF NOT EXISTS context_sync_log (
    id TEXT PRIMARY KEY,
    context_id TEXT NOT NULL,
    from_agent TEXT NOT NULL,
    to_agent TEXT NOT NULL,
    operation TEXT NOT NULL,
    timestamp INTEGER DEFAULT (strftime('%s','now')),
    success INTEGER DEFAULT 1,
    FOREIGN KEY (context_id) REFERENCES contexts(id)
);
CREATE INDEX IF NOT EXISTS idx_ctx_session ON contexts(session_id);
CREATE INDEX IF NOT EXISTS idx_ctx_agent ON contexts(agent_id);
CREATE INDEX IF NOT EXISTS idx_link_source ON context_links(source_context_id);
CREATE INDEX IF NOT EXISTS idx_link_target ON context_links(target_context_id);
EOF

    sqlite3 "${TRACE_DB}" <<'EOF'
CREATE TABLE IF NOT EXISTS traces (
    trace_id TEXT PRIMARY KEY,
    workflow_execution_id TEXT,
    root_span_id TEXT,
    started_at INTEGER DEFAULT (strftime('%s','now')),
    completed_at INTEGER,
    status TEXT DEFAULT 'active',
    metadata TEXT
);
CREATE TABLE IF NOT EXISTS spans (
    span_id TEXT PRIMARY KEY,
    trace_id TEXT NOT NULL,
    parent_span_id TEXT,
    operation_name TEXT NOT NULL,
    agent_type TEXT,
    agent_id TEXT,
    start_time INTEGER NOT NULL,
    end_time INTEGER,
    duration_ms INTEGER,
    status TEXT DEFAULT 'ok',
    tags TEXT,
    logs TEXT,
    FOREIGN KEY (trace_id) REFERENCES traces(trace_id)
);
CREATE TABLE IF NOT EXISTS span_links (
    span_id TEXT NOT NULL,
    linked_span_id TEXT NOT NULL,
    link_type TEXT DEFAULT 'follows',
    PRIMARY KEY (span_id, linked_span_id),
    FOREIGN KEY (span_id) REFERENCES spans(span_id),
    FOREIGN KEY (linked_span_id) REFERENCES spans(span_id)
);
CREATE INDEX IF NOT EXISTS idx_span_trace ON spans(trace_id);
CREATE INDEX IF NOT EXISTS idx_span_parent ON spans(parent_span_id);
EOF
}

init_agent_registry() {
    if [[ ! -f "${AGENT_REGISTRY}" ]]; then
        cat > "${AGENT_REGISTRY}" <<'EOF'
{
  "agents": [
    {"id": "build", "type": "opencode", "model": "freellmapi/auto", "capabilities": ["coding", "development", "parrot_ssh"], "status": "active"},
    {"id": "fast", "type": "opencode", "model": "freellmapi/auto", "capabilities": ["quick_tasks", "simple_queries"], "status": "active"},
    {"id": "reasoning", "type": "opencode", "model": "freellmapi/auto", "capabilities": ["reasoning", "analysis", "planning"], "status": "active"},
    {"id": "coding", "type": "opencode", "model": "freellmapi/auto", "capabilities": ["coding", "debugging", "refactoring"], "status": "active"},
    {"id": "vision", "type": "opencode", "model": "freellmapi/auto", "capabilities": ["vision", "image_analysis"], "status": "active"},
    {"id": "openbot-researcher", "type": "openbot", "model": "default", "capabilities": ["research", "web_search", "deep_analysis"], "status": "active"},
    {"id": "openbot-analyst", "type": "openbot", "model": "default", "capabilities": ["analysis", "data_processing"], "status": "active"},
    {"id": "openbot-architect", "type": "openbot", "model": "default", "capabilities": ["architecture", "system_design"], "status": "active"},
    {"id": "openbot-reviewer", "type": "openbot", "model": "default", "capabilities": ["code_review", "quality_assurance"], "status": "active"},
    {"id": "openbot-documenter", "type": "openbot", "model": "default", "capabilities": ["documentation", "technical_writing"], "status": "active"}
  ]
}
EOF
    fi
}

check_redis() {
    if ! redis_cli ping >/dev/null 2>&1; then
        err "Redis not available at ${REDIS_HOST}:${REDIS_PORT}. Starting embedded Redis..."
        if command -v redis-server >/dev/null; then
            redis-server --daemonize yes --port "${REDIS_PORT}" --bind "${REDIS_HOST}" --save "" --appendonly no
            sleep 1
        else
            err "redis-server not found. Install with: brew install redis"
            return 1
        fi
    fi
    redis_cli XGROUP CREATE "${MESSAGE_BUS_STREAM}" bridge-group 0 MKSTREAM 2>/dev/null || true
    redis_cli XGROUP CREATE "${CONTEXT_STREAM}" bridge-group 0 MKSTREAM 2>/dev/null || true
    redis_cli XGROUP CREATE "${TRACE_STREAM}" bridge-group 0 MKSTREAM 2>/dev/null || true
}

publish_message() {
    local stream="$1"
    local type="$2"
    local payload="$3"
    local correlation_id="${4:-$(uuidgen)}"
    redis_cli XADD "${stream}" "*" \
        type "${type}" \
        payload "${payload}" \
        correlation_id "${correlation_id}" \
        timestamp "$(date +%s000)" \
        source "$(hostname)-$$"
}

subscribe_messages() {
    local stream="$1"
    local consumer="$2"
    local handler="$3"
    redis_cli XREADGROUP GROUP bridge-group "${consumer}" COUNT 10 BLOCK 5000 STREAMS "${stream}" ">" | while IFS= read -r line; do
        if [[ -n "${line}" ]]; then
            local msg_id=$(echo "${line}" | awk '{print $1}')
            local fields=$(echo "${line}" | cut -d' ' -f2-)
            ${handler} "${msg_id}" "${fields}"
            redis_cli XACK "${stream}" bridge-group "${msg_id}"
        fi
    done
}

invoke_opencode_agent() {
    local agent_id="$1"
    local prompt="$2"
    local session_id="${3:-$(uuidgen)}"
    local trace_id="${4:-$(uuidgen)}"
    local span_id="$(uuidgen)"
    
    log "Invoking opencode agent: ${agent_id}"
    
    sqlite3 "${TRACE_DB}" "INSERT INTO traces (trace_id, root_span_id) VALUES ('${trace_id}', '${span_id}');"
    sqlite3 "${TRACE_DB}" "INSERT INTO spans (span_id, trace_id, operation_name, agent_type, agent_id, start_time, tags) VALUES ('${span_id}', '${trace_id}', 'opencode_invoke', 'opencode', '${agent_id}', $(date +%s000), '{\"session_id\":\"${session_id}\"}');"
    
    local script="/tmp/oc_${agent_id}_${session_id}.sh"
    cat > "${script}" <<SCRIPT
#!/usr/bin/env bash
cd /Users/user/freellmapi-system
/Users/user/.local/bin/opencode run --archived --format json --agent "${agent_id}" <<'PROMPT'
${prompt}
PROMPT
SCRIPT
    chmod +x "${script}"
    
    local start_time=$(date +%s000)
    local output=$("${script}" 2>&1)
    local end_time=$(date +%s000)
    local duration=$((end_time - start_time))
    local status="ok"
    [[ $? -ne 0 ]] && status="error"
    
    sqlite3 "${TRACE_DB}" "UPDATE spans SET end_time=${end_time}, duration_ms=${duration}, status='${status}', logs='${output//\'/''}' WHERE span_id='${span_id}';"
    
    rm -f "${script}"
    echo "${output}"
}

invoke_openbot_agent() {
    local agent_id="$1"
    local prompt="$2"
    local session_id="${3:-$(uuidgen)}"
    local trace_id="${4:-$(uuidgen)}"
    local span_id="$(uuidgen)"
    
    log "Invoking openbot agent: ${agent_id}"
    
    sqlite3 "${TRACE_DB}" "INSERT INTO traces (trace_id, root_span_id) VALUES ('${trace_id}', '${span_id}');"
    sqlite3 "${TRACE_DB}" "INSERT INTO spans (span_id, trace_id, operation_name, agent_type, agent_id, start_time, tags) VALUES ('${span_id}', '${trace_id}', 'openbot_invoke', 'openbot', '${agent_id}', $(date +%s000), '{\"session_id\":\"${session_id}\"}');"
    
    local start_time=$(date +%s000)
    local output=$(cd ~/freellmapi-system && ./scripts/openbot-advanced.sh agent run "${agent_id}" --prompt "${prompt}" 2>&1)
    local end_time=$(date +%s000)
    local duration=$((end_time - start_time))
    local status="ok"
    [[ $? -ne 0 ]] && status="error"
    
    sqlite3 "${TRACE_DB}" "UPDATE spans SET end_time=${end_time}, duration_ms=${duration}, status='${status}', logs='${output//\'/''}' WHERE span_id='${span_id}';"
    
    echo "${output}"
}

bidirectional_invoke() {
    local source_type="$1"
    local source_agent="$2"
    local target_type="$3"
    local target_agent="$4"
    local prompt="$5"
    local session_id="${6:-$(uuidgen)}"
    local trace_id="${7:-$(uuidgen)}"
    
    local correlation_id=$(uuidgen)
    
    publish_message "${MESSAGE_BUS_STREAM}" "agent_invocation" "$(jq -n \
        --arg source_type "${source_type}" \
        --arg source_agent "${source_agent}" \
        --arg target_type "${target_type}" \
        --arg target_agent "${target_agent}" \
        --arg prompt "${prompt}" \
        --arg session_id "${session_id}" \
        --arg trace_id "${trace_id}" \
        --arg correlation_id "${correlation_id}" \
        '{source_type: $source_type, source_agent: $source_agent, target_type: $target_type, target_agent: $target_agent, prompt: $prompt, session_id: $session_id, trace_id: $trace_id, correlation_id: $correlation_id}')" "${correlation_id}"
    
    local result
    if [[ "${target_type}" == "opencode" ]]; then
        result=$(invoke_opencode_agent "${target_agent}" "${prompt}" "${session_id}" "${trace_id}")
    else
        result=$(invoke_openbot_agent "${target_agent}" "${prompt}" "${session_id}" "${trace_id}")
    fi
    
    publish_message "${MESSAGE_BUS_STREAM}" "agent_result" "$(jq -n \
        --arg correlation_id "${correlation_id}" \
        --arg result "${result}" \
        --arg status "completed" \
        '{correlation_id: $correlation_id, result: $result, status: $status}')" "${correlation_id}"
    
    echo "${result}"
}

sync_context() {
    local context_id="$1"
    local from_agent="$2"
    local to_agent="$3"
    local operation="$4"
    
    local content=$(sqlite3 "${CONTEXT_DB}" "SELECT content FROM contexts WHERE id='${context_id}';")
    local vector=$(sqlite3 "${CONTEXT_DB}" "SELECT vector FROM contexts WHERE id='${context_id}';")
    local version=$(sqlite3 "${CONTEXT_DB}" "SELECT version FROM contexts WHERE id='${context_id}';")
    local crdt_state=$(sqlite3 "${CONTEXT_DB}" "SELECT crdt_state FROM contexts WHERE id='${context_id}';")
    
    publish_message "${CONTEXT_STREAM}" "context_sync" "$(jq -n \
        --arg context_id "${context_id}" \
        --arg from_agent "${from_agent}" \
        --arg to_agent "${to_agent}" \
        --arg operation "${operation}" \
        --arg content "${content}" \
        --arg vector "${vector}" \
        --argjson version "${version}" \
        --arg crdt_state "${crdt_state}" \
        '{context_id: $context_id, from_agent: $from_agent, to_agent: $to_agent, operation: $operation, content: $content, vector: $vector, version: $version, crdt_state: $crdt_state}')"
    
    sqlite3 "${CONTEXT_DB}" "INSERT INTO context_sync_log (id, context_id, from_agent, to_agent, operation) VALUES ('$(uuidgen)', '${context_id}', '${from_agent}', '${to_agent}', '${operation}');"
    sqlite3 "${CONTEXT_DB}" "UPDATE contexts SET version=version+1, updated_at=$(date +%s) WHERE id='${context_id}';"
}

create_context() {
    local session_id="$1"
    local agent_id="$2"
    local agent_type="$3"
    local content="$4"
    local context_id=$(uuidgen)
    
    sqlite3 "${CONTEXT_DB}" "INSERT INTO contexts (id, session_id, agent_id, agent_type, content, version, crdt_state) VALUES ('${context_id}', '${session_id}', '${agent_id}', '${agent_type}', '${content}', 1, '{}');"
    
    echo "${context_id}"
}

link_contexts() {
    local source_id="$1"
    local target_id="$2"
    local link_type="$3"
    local strength="${4:-1.0}"
    
    sqlite3 "${CONTEXT_DB}" "INSERT INTO context_links (id, source_context_id, target_context_id, link_type, strength) VALUES ('$(uuidgen)', '${source_id}', '${target_id}', '${link_type}', ${strength});"
}

map_reduce_workflow() {
    local workflow_id="$1"
    local mapper_agent="$2"
    local reducer_agent="$3"
    local items_json="$4"
    local session_id="${5:-$(uuidgen)}"
    local trace_id=$(uuidgen)
    
    log "Starting map-reduce workflow: ${workflow_id}"
    
    sqlite3 "${WORKFLOW_DB}" "INSERT INTO workflows (id, name, type, definition, status) VALUES ('${workflow_id}', 'map_reduce', 'map_reduce', '${items_json}', 'running');"
    local execution_id=$(uuidgen)
    sqlite3 "${WORKFLOW_DB}" "INSERT INTO workflow_executions (id, workflow_id, input, trace_id) VALUES ('${execution_id}', '${workflow_id}', '${items_json}', '${trace_id}');"
    
    local items=$(echo "${items_json}" | jq -c '.[]')
    local map_results=()
    
    while IFS= read -r item; do
        [[ -z "${item}" ]] && continue
        local step_id=$(uuidgen)
        sqlite3 "${WORKFLOW_DB}" "INSERT INTO workflow_steps (id, execution_id, step_name, agent_type, agent_id, input, status) VALUES ('${step_id}', '${execution_id}', 'map_${item}', 'opencode', '${mapper_agent}', '${item}', 'running');"
        
        local result=$(invoke_opencode_agent "${mapper_agent}" "Process this item: ${item}" "${session_id}" "${trace_id}")
        
        sqlite3 "${WORKFLOW_DB}" "UPDATE workflow_steps SET output='${result//\'/''}', status='completed', completed_at=$(date +%s) WHERE id='${step_id}';"
        map_results+=("${result}")
    done <<< "${items}"
    
    local combined=$(printf '%s\n' "${map_results[@]}" | jq -R . | jq -s .)
    local reduce_prompt="Combine these results: ${combined}"
    
    local step_id=$(uuidgen)
    sqlite3 "${WORKFLOW_DB}" "INSERT INTO workflow_steps (id, execution_id, step_name, agent_type, agent_id, input, status) VALUES ('${step_id}', '${execution_id}', 'reduce', 'opencode', '${reducer_agent}', '${reduce_prompt}', 'running');"
    
    local final_result=$(invoke_opencode_agent "${reducer_agent}" "${reduce_prompt}" "${session_id}" "${trace_id}")
    
    sqlite3 "${WORKFLOW_DB}" "UPDATE workflow_steps SET output='${final_result//\'/''}', status='completed', completed_at=$(date +%s) WHERE id='${step_id}';"
    sqlite3 "${WORKFLOW_DB}" "UPDATE workflow_executions SET output='${final_result//\'/''}', status='completed', completed_at=$(date +%s) WHERE id='${execution_id}';"
    sqlite3 "${WORKFLOW_DB}" "UPDATE workflows SET status='completed', updated_at=$(date +%s) WHERE id='${workflow_id}';"
    
    echo "${final_result}"
}

pipeline_workflow() {
    local workflow_id="$1"
    shift
    local stages=("$@")
    local session_id="${2:-$(uuidgen)}"
    local trace_id=$(uuidgen)
    local input="${3:-{}}"
    
    log "Starting pipeline workflow: ${workflow_id}"
    
    sqlite3 "${WORKFLOW_DB}" "INSERT INTO workflows (id, name, type, definition, status) VALUES ('${workflow_id}', 'pipeline', 'pipeline', '$(jq -n --argjson stages "$(printf '%s\n' "${stages[@]}" | jq -R . | jq -s .)" '{stages: $stages}')', 'running');"
    local execution_id=$(uuidgen)
    sqlite3 "${WORKFLOW_DB}" "INSERT INTO workflow_executions (id, workflow_id, input, trace_id) VALUES ('${execution_id}', '${workflow_id}', '${input}', '${trace_id}');"
    
    local current_input="${input}"
    local step_index=0
    
    for stage in "${stages[@]}"; do
        local agent_type=$(echo "${stage}" | jq -r '.agent_type')
        local agent_id=$(echo "${stage}" | jq -r '.agent_id')
        local prompt_template=$(echo "${stage}" | jq -r '.prompt_template')
        
        local step_id=$(uuidgen)
        sqlite3 "${WORKFLOW_DB}" "INSERT INTO workflow_steps (id, execution_id, step_name, agent_type, agent_id, input, status) VALUES ('${step_id}', '${execution_id}', 'stage_${step_index}', '${agent_type}', '${agent_id}', '${current_input}', 'running');"
        
        local prompt=$(echo "${prompt_template}" | sed "s/{{input}}/${current_input//\//\\/}/g")
        
        local result
        if [[ "${agent_type}" == "opencode" ]]; then
            result=$(invoke_opencode_agent "${agent_id}" "${prompt}" "${session_id}" "${trace_id}")
        else
            result=$(invoke_openbot_agent "${agent_id}" "${prompt}" "${session_id}" "${trace_id}")
        fi
        
        sqlite3 "${WORKFLOW_DB}" "UPDATE workflow_steps SET output='${result//\'/''}', status='completed', completed_at=$(date +%s) WHERE id='${step_id}';"
        current_input="${result}"
        ((step_index++))
    done
    
    sqlite3 "${WORKFLOW_DB}" "UPDATE workflow_executions SET output='${current_input//\'/''}', status='completed', completed_at=$(date +%s) WHERE id='${execution_id}';"
    sqlite3 "${WORKFLOW_DB}" "UPDATE workflows SET status='completed', updated_at=$(date +%s) WHERE id='${workflow_id}';"
    
    echo "${current_input}"
}

swarm_workflow() {
    local workflow_id="$1"
    local agents_json="$2"
    local prompt="$3"
    local session_id="${4:-$(uuidgen)}"
    local trace_id=$(uuidgen)
    local strategy="${5:-consensus}"
    
    log "Starting swarm workflow: ${workflow_id} with strategy: ${strategy}"
    
    sqlite3 "${WORKFLOW_DB}" "INSERT INTO workflows (id, name, type, definition, status) VALUES ('${workflow_id}', 'swarm', 'swarm', '${agents_json}', 'running');"
    local execution_id=$(uuidgen)
    sqlite3 "${WORKFLOW_DB}" "INSERT INTO workflow_executions (id, workflow_id, input, trace_id) VALUES ('${execution_id}', '${workflow_id}', '${prompt}', '${trace_id}');"
    
    local agents=$(echo "${agents_json}" | jq -c '.[]')
    local results=()
    
    while IFS= read -r agent; do
        [[ -z "${agent}" ]] && continue
        local agent_type=$(echo "${agent}" | jq -r '.type')
        local agent_id=$(echo "${agent}" | jq -r '.id')
        local step_id=$(uuidgen)
        
        sqlite3 "${WORKFLOW_DB}" "INSERT INTO workflow_steps (id, execution_id, step_name, agent_type, agent_id, input, status) VALUES ('${step_id}', '${execution_id}', 'swarm_${agent_id}', '${agent_type}', '${agent_id}', '${prompt}', 'running');"
        
        local result
        if [[ "${agent_type}" == "opencode" ]]; then
            result=$(invoke_opencode_agent "${agent_id}" "${prompt}" "${session_id}" "${trace_id}")
        else
            result=$(invoke_openbot_agent "${agent_id}" "${prompt}" "${session_id}" "${trace_id}")
        fi
        
        sqlite3 "${WORKFLOW_DB}" "UPDATE workflow_steps SET output='${result//\'/''}', status='completed', completed_at=$(date +%s) WHERE id='${step_id}';"
        results+=("${result}")
    done <<< "${agents}"
    
    local final_result
    case "${strategy}" in
        consensus)
            final_result=$(invoke_opencode_agent "opencode-reasoning" "Synthesize these opinions into a consensus: $(printf '%s\n' "${results[@]}" | jq -R . | jq -s .)" "${session_id}" "${trace_id}")
            ;;
        majority)
            final_result=$(invoke_opencode_agent "opencode-reasoning" "Determine majority view from: $(printf '%s\n' "${results[@]}" | jq -R . | jq -s .)" "${session_id}" "${trace_id}")
            ;;
        best)
            final_result=$(invoke_opencode_agent "opencode-reasoning" "Select the best answer from: $(printf '%s\n' "${results[@]}" | jq -R . | jq -s .)" "${session_id}" "${trace_id}")
            ;;
        *)
            final_result="${results[0]}"
            ;;
    esac
    
    sqlite3 "${WORKFLOW_DB}" "UPDATE workflow_executions SET output='${final_result//\'/''}', status='completed', completed_at=$(date +%s) WHERE id='${execution_id}';"
    sqlite3 "${WORKFLOW_DB}" "UPDATE workflows SET status='completed', updated_at=$(date +%s) WHERE id='${workflow_id}';"
    
    echo "${final_result}"
}

saga_workflow() {
    local workflow_id="$1"
    local steps_json="$2"
    local session_id="${3:-$(uuidgen)}"
    local trace_id=$(uuidgen)
    
    log "Starting saga workflow: ${workflow_id}"
    
    sqlite3 "${WORKFLOW_DB}" "INSERT INTO workflows (id, name, type, definition, status) VALUES ('${workflow_id}', 'saga', 'saga', '${steps_json}', 'running');"
    local execution_id=$(uuidgen)
    sqlite3 "${WORKFLOW_DB}" "INSERT INTO workflow_executions (id, workflow_id, input, trace_id) VALUES ('${execution_id}', '${workflow_id}', '${steps_json}', '${trace_id}');"
    
    local steps=$(echo "${steps_json}" | jq -c '.[]')
    local completed_steps=()
    local failed=false
    local failure_step=""
    local failure_error=""
    
    while IFS= read -r step; do
        [[ -z "${step}" ]] && continue
        local step_name=$(echo "${step}" | jq -r '.name')
        local agent_type=$(echo "${step}" | jq -r '.agent_type')
        local agent_id=$(echo "${step}" | jq -r '.agent_id')
        local prompt=$(echo "${step}" | jq -r '.prompt')
        local compensation=$(echo "${step}" | jq -r '.compensation // ""')
        
        local step_id=$(uuidgen)
        sqlite3 "${WORKFLOW_DB}" "INSERT INTO workflow_steps (id, execution_id, step_name, agent_type, agent_id, input, status, compensation) VALUES ('${step_id}', '${execution_id}', '${step_name}', '${agent_type}', '${agent_id}', '${prompt}', 'running', '${compensation}');"
        
        local result
        if [[ "${agent_type}" == "opencode" ]]; then
            result=$(invoke_opencode_agent "${agent_id}" "${prompt}" "${session_id}" "${trace_id}")
        else
            result=$(invoke_openbot_agent "${agent_id}" "${prompt}" "${session_id}" "${trace_id}")
        fi
        
        local step_status="completed"
        if [[ $? -ne 0 ]]; then
            step_status="failed"
            failed=true
            failure_step="${step_name}"
            failure_error="${result}"
        fi
        
        sqlite3 "${WORKFLOW_DB}" "UPDATE workflow_steps SET output='${result//\'/''}', status='${step_status}', completed_at=$(date +%s) WHERE id='${step_id}';"
        
        if [[ "${failed}" == "true" ]]; then
            break
        fi
        
        completed_steps+=("${step_name}")
    done <<< "${steps}"
    
    if [[ "${failed}" == "true" ]]; then
        log "Saga failed at step: ${failure_step}, executing compensations..."
        
        for ((i=${#completed_steps[@]}-1; i>=0; i--)); do
            local comp_step="${completed_steps[i]}"
            local comp_action=$(sqlite3 "${WORKFLOW_DB}" "SELECT compensation FROM workflow_steps WHERE execution_id='${execution_id}' AND step_name='${comp_step}';")
            
            if [[ -n "${comp_action}" && "${comp_action}" != "" ]]; then
                local comp_id=$(uuidgen)
                sqlite3 "${WORKFLOW_DB}" "INSERT INTO saga_compensations (id, execution_id, step_name, compensation_action, status) VALUES ('${comp_id}', '${execution_id}', '${comp_step}', '${comp_action}', 'running');"
                
                invoke_opencode_agent "opencode-coding" "Execute compensation: ${comp_action}" "${session_id}" "${trace_id}"
                
                sqlite3 "${WORKFLOW_DB}" "UPDATE saga_compensations SET status='completed', executed_at=$(date +%s) WHERE id='${comp_id}';"
            fi
        done
        
        sqlite3 "${WORKFLOW_DB}" "UPDATE workflow_executions SET status='failed', error='${failure_error//\'/''}', completed_at=$(date +%s) WHERE id='${execution_id}';"
        sqlite3 "${WORKFLOW_DB}" "UPDATE workflows SET status='failed', updated_at=$(date +%s) WHERE id='${workflow_id}';"
        return 1
    fi
    
    sqlite3 "${WORKFLOW_DB}" "UPDATE workflow_executions SET status='completed', completed_at=$(date +%s) WHERE id='${execution_id}';"
    sqlite3 "${WORKFLOW_DB}" "UPDATE workflows SET status='completed', updated_at=$(date +%s) WHERE id='${workflow_id}';"
    
    return 0
}

reactive_streams_workflow() {
    local workflow_id="$1"
    local source_stream="$2"
    local processor_agent="$3"
    local processor_type="$4"
    local window_size="${5:-10}"
    local session_id="${6:-$(uuidgen)}"
    local trace_id=$(uuidgen)
    
    log "Starting reactive streams workflow: ${workflow_id}"
    
    sqlite3 "${WORKFLOW_DB}" "INSERT INTO workflows (id, name, type, definition, status) VALUES ('${workflow_id}', 'reactive_streams', 'reactive_streams', '$(jq -n --arg source "${source_stream}" --arg processor "${processor_agent}" --arg type "${processor_type}" --argjson window "${window_size}" '{source: $source, processor: $processor, type: $type, window: $window}')', 'running');"
    local execution_id=$(uuidgen)
    sqlite3 "${WORKFLOW_DB}" "INSERT INTO workflow_executions (id, workflow_id, trace_id) VALUES ('${execution_id}', '${workflow_id}', '${trace_id}');"
    
    local handler_script="/tmp/reactive_handler_${workflow_id}.sh"
    cat > "${handler_script}" <<HANDLER
#!/usr/bin/env bash
handle_message() {
    local msg_id="\$1"
    local fields="\$2"
    # Note: buffer and processed are not shared across invocations in this simple version
    # For production, use Redis lists for buffer
    echo "Received message: \${fields}"
}
export -f handle_message
HANDLER
    chmod +x "${handler_script}"
    
    subscribe_messages "${source_stream}" "reactive-${workflow_id}" "source ${handler_script} && handle_message"
    rm -f "${handler_script}"
}

start_graphql_gateway() {
    log "Starting GraphQL federation gateway on port ${GRAPHQL_PORT}..."
    
    cat > "${BRIDGE_DIR}/graphql_server.py" <<'PYEOF'
import asyncio
import json
import sqlite3
import uuid
from datetime import datetime
from typing import Dict, List, Optional, Any
from ariadne import QueryType, MutationType, make_executable_schema, graphql_sync
from ariadne.asgi import GraphQL
from fastapi import FastAPI, WebSocket, WebSocketDisconnect
from fastapi.middleware.cors import CORSMiddleware
import uvicorn

WORKFLOW_DB = "/Users/user/.freellmapi/bridge-v2/workflows.db"
CONTEXT_DB = "/Users/user/.freellmapi/bridge-v2/context.db"
TRACE_DB = "/Users/user/.freellmapi/bridge-v2/traces.db"
AGENT_REGISTRY = "/Users/user/.freellmapi/bridge-v2/agents.json"

type_defs = """
type Agent {
    id: ID!
    type: String!
    model: String!
    capabilities: [String!]!
    status: String!
}

type Workflow {
    id: ID!
    name: String!
    type: String!
    definition: String!
    status: String!
    createdAt: String!
    updatedAt: String!
    checkpoint: String
    metadata: String
}

type WorkflowExecution {
    id: ID!
    workflowId: ID!
    status: String!
    input: String
    output: String
    startedAt: String!
    completedAt: String
    error: String
    traceId: String
}

type WorkflowStep {
    id: ID!
    executionId: ID!
    stepName: String!
    agentType: String!
    agentId: String
    input: String
    output: String
    status: String!
    startedAt: String
    completedAt: String
    error: String
    compensation: String
    retryCount: Int!
}

type Context {
    id: ID!
    sessionId: String!
    agentId: String!
    agentType: String!
    content: String!
    version: Int!
    createdAt: String!
    updatedAt: String!
    crdtState: String
}

type Trace {
    traceId: ID!
    workflowExecutionId: String
    rootSpanId: String!
    startedAt: String!
    completedAt: String
    status: String!
    metadata: String
}

type Span {
    spanId: ID!
    traceId: ID!
    parentSpanId: String
    operationName: String!
    agentType: String
    agentId: String
    startTime: Int!
    endTime: Int
    durationMs: Int
    status: String!
    tags: String
    logs: String
}

type Query {
    agents: [Agent!]!
    agent(id: ID!): Agent
    workflows: [Workflow!]!
    workflow(id: ID!): Workflow
    workflowExecutions(workflowId: ID!): [WorkflowExecution!]!
    workflowExecution(id: ID!): WorkflowExecution
    workflowSteps(executionId: ID!): [WorkflowStep!]!
    contexts(sessionId: String!): [Context!]!
    context(id: ID!): Context
    traces: [Trace!]!
    trace(traceId: ID!): Trace
    spans(traceId: ID!): [Span!]!
}

type Mutation {
    createWorkflow(name: String!, type: String!, definition: String!): Workflow!
    executeWorkflow(workflowId: ID!, input: String): WorkflowExecution!
    invokeAgent(agentId: ID!, prompt: String!, sessionId: String, traceId: String): String!
    createContext(sessionId: String!, agentId: String!, agentType: String!, content: String!): Context!
    syncContext(contextId: ID!, fromAgent: String!, toAgent: String!, operation: String!): Boolean!
    linkContexts(sourceId: ID!, targetId: ID!, linkType: String!, strength: Float): Boolean!
    startSaga(workflowId: ID!, steps: String!): WorkflowExecution!
    startMapReduce(workflowId: ID!, mapperAgent: String!, reducerAgent: String!, items: String!): WorkflowExecution!
    startPipeline(workflowId: ID!, stages: String!): WorkflowExecution!
    startSwarm(workflowId: ID!, agents: String!, prompt: String!, strategy: String): WorkflowExecution!
}

type Subscription {
    workflowStatusChanged(workflowId: ID!): WorkflowExecution!
    agentInvoked: String!
    contextSynced: String!
}
"""

query = QueryType()
mutation = MutationType()

def get_db(db_path):
    conn = sqlite3.connect(db_path)
    conn.row_factory = sqlite3.Row
    return conn

@query.field("agents")
def resolve_agents(_, info):
    with open(AGENT_REGISTRY) as f:
        data = json.load(f)
    return data["agents"]

@query.field("agent")
def resolve_agent(_, info, id):
    with open(AGENT_REGISTRY) as f:
        data = json.load(f)
    for agent in data["agents"]:
        if agent["id"] == id:
            return agent
    return None

@query.field("workflows")
def resolve_workflows(_, info):
    conn = get_db(WORKFLOW_DB)
    rows = conn.execute("SELECT * FROM workflows ORDER BY created_at DESC").fetchall()
    conn.close()
    return [dict(row) for row in rows]

@query.field("workflow")
def resolve_workflow(_, info, id):
    conn = get_db(WORKFLOW_DB)
    row = conn.execute("SELECT * FROM workflows WHERE id=?", (id,)).fetchone()
    conn.close()
    return dict(row) if row else None

@query.field("workflowExecutions")
def resolve_workflow_executions(_, info, workflowId):
    conn = get_db(WORKFLOW_DB)
    rows = conn.execute("SELECT * FROM workflow_executions WHERE workflow_id=? ORDER BY started_at DESC", (workflowId,)).fetchall()
    conn.close()
    return [dict(row) for row in rows]

@query.field("workflowExecution")
def resolve_workflow_execution(_, info, id):
    conn = get_db(WORKFLOW_DB)
    row = conn.execute("SELECT * FROM workflow_executions WHERE id=?", (id,)).fetchone()
    conn.close()
    return dict(row) if row else None

@query.field("workflowSteps")
def resolve_workflow_steps(_, info, executionId):
    conn = get_db(WORKFLOW_DB)
    rows = conn.execute("SELECT * FROM workflow_steps WHERE execution_id=? ORDER BY started_at", (executionId,)).fetchall()
    conn.close()
    return [dict(row) for row in rows]

@query.field("contexts")
def resolve_contexts(_, info, sessionId):
    conn = get_db(CONTEXT_DB)
    rows = conn.execute("SELECT * FROM contexts WHERE session_id=? ORDER BY created_at DESC", (sessionId,)).fetchall()
    conn.close()
    return [dict(row) for row in rows]

@query.field("context")
def resolve_context(_, info, id):
    conn = get_db(CONTEXT_DB)
    row = conn.execute("SELECT * FROM contexts WHERE id=?", (id,)).fetchone()
    conn.close()
    return dict(row) if row else None

@query.field("traces")
def resolve_traces(_, info):
    conn = get_db(TRACE_DB)
    rows = conn.execute("SELECT * FROM traces ORDER BY started_at DESC LIMIT 100").fetchall()
    conn.close()
    return [dict(row) for row in rows]

@query.field("trace")
def resolve_trace(_, info, traceId):
    conn = get_db(TRACE_DB)
    row = conn.execute("SELECT * FROM traces WHERE trace_id=?", (traceId,)).fetchone()
    conn.close()
    return dict(row) if row else None

@query.field("spans")
def resolve_spans(_, info, traceId):
    conn = get_db(TRACE_DB)
    rows = conn.execute("SELECT * FROM spans WHERE trace_id=? ORDER BY start_time", (traceId,)).fetchall()
    conn.close()
    return [dict(row) for row in rows]

@mutation.field("createWorkflow")
def resolve_create_workflow(_, info, name, type, definition):
    workflow_id = str(uuid.uuid4())
    conn = get_db(WORKFLOW_DB)
    conn.execute("INSERT INTO workflows (id, name, type, definition) VALUES (?, ?, ?, ?)",
                 (workflow_id, name, type, definition))
    conn.commit()
    conn.close()
    return {"id": workflow_id, "name": name, "type": type, "definition": definition, "status": "pending", "createdAt": datetime.now().isoformat(), "updatedAt": datetime.now().isoformat()}

@mutation.field("executeWorkflow")
def resolve_execute_workflow(_, info, workflowId, input):
    execution_id = str(uuid.uuid4())
    trace_id = str(uuid.uuid4())
    conn = get_db(WORKFLOW_DB)
    conn.execute("INSERT INTO workflow_executions (id, workflow_id, input, trace_id) VALUES (?, ?, ?, ?)",
                 (execution_id, workflowId, input, trace_id))
    conn.commit()
    conn.close()
    return {"id": execution_id, "workflowId": workflowId, "status": "running", "input": input, "startedAt": datetime.now().isoformat(), "traceId": trace_id}

@mutation.field("invokeAgent")
def resolve_invoke_agent(_, info, agentId, prompt, sessionId=None, traceId=None):
    import subprocess
    result = subprocess.run(
        ["/Users/user/freellmapi-system/scripts/oc-ob-bridge-v2.sh", "invoke", agentId, prompt, sessionId or str(uuid.uuid4()), traceId or str(uuid.uuid4())],
        capture_output=True, text=True, timeout=300
    )
    return result.stdout

@mutation.field("createContext")
def resolve_create_context(_, info, sessionId, agentId, agentType, content):
    context_id = str(uuid.uuid4())
    conn = get_db(CONTEXT_DB)
    conn.execute("INSERT INTO contexts (id, session_id, agent_id, agent_type, content) VALUES (?, ?, ?, ?, ?)",
                 (context_id, sessionId, agentId, agentType, content))
    conn.commit()
    conn.close()
    return {"id": context_id, "sessionId": sessionId, "agentId": agentId, "agentType": agentType, "content": content, "version": 1, "createdAt": datetime.now().isoformat(), "updatedAt": datetime.now().isoformat()}

@mutation.field("syncContext")
def resolve_sync_context(_, info, contextId, fromAgent, toAgent, operation):
    import subprocess
    subprocess.run(["/Users/user/freellmapi-system/scripts/oc-ob-bridge-v2.sh", "sync-context", contextId, fromAgent, toAgent, operation])
    return True

@mutation.field("linkContexts")
def resolve_link_contexts(_, info, sourceId, targetId, linkType, strength=1.0):
    import subprocess
    subprocess.run(["/Users/user/freellmapi-system/scripts/oc-ob-bridge-v2.sh", "link-contexts", sourceId, targetId, linkType, str(strength)])
    return True

app = FastAPI()
app.add_middleware(CORSMiddleware, allow_origins=["*"], allow_methods=["*"], allow_headers=["*"])

schema = make_executable_schema(type_defs, query, mutation)
graphql_app = GraphQL(schema, debug=True)
app.mount("/graphql", graphql_app)

@app.websocket("/ws")
async def websocket_endpoint(websocket: WebSocket):
    await websocket.accept()
    try:
        while True:
            data = await websocket.receive_text()
            await websocket.send_text(f"Echo: {data}")
    except WebSocketDisconnect:
        pass

if __name__ == "__main__":
    uvicorn.run(app, host="0.0.0.0", port=4001)
PYEOF

    cd "${BRIDGE_DIR}" && python3 graphql_server.py &
    echo $! > "${BRIDGE_DIR}/graphql.pid"
    log "GraphQL gateway started on http://localhost:${GRAPHQL_PORT}/graphql"
}

start_message_bus_consumer() {
    log "Starting message bus consumer..."
    
    cat > "${BRIDGE_DIR}/consumer.py" <<'PYEOF'
import redis
import json
import sqlite3
import subprocess
import os

r = redis.Redis(host="127.0.0.1", port=6379, decode_responses=True)
WORKFLOW_DB = "/Users/user/.freellmapi/bridge-v2/workflows.db"
CONTEXT_DB = "/Users/user/.freellmapi/bridge-v2/context.db"

def handle_invocation(msg_id, data):
    payload = json.loads(data.get("payload", "{}"))
    correlation_id = data.get("correlation_id")
    
    source_type = payload.get("source_type")
    source_agent = payload.get("source_agent")
    target_type = payload.get("target_type")
    target_agent = payload.get("target_agent")
    prompt = payload.get("prompt")
    session_id = payload.get("session_id")
    trace_id = payload.get("trace_id")
    
    script = "/Users/user/freellmapi-system/scripts/oc-ob-bridge-v2.sh"
    if target_type == "opencode":
        result = subprocess.run([script, "invoke-opencode", target_agent, prompt, session_id, trace_id], capture_output=True, text=True, timeout=300)
    else:
        result = subprocess.run([script, "invoke-openbot", target_agent, prompt, session_id, trace_id], capture_output=True, text=True, timeout=300)
    
    r.xadd("bridge:messages", {
        "type": "agent_result",
        "payload": json.dumps({"correlation_id": correlation_id, "result": result.stdout, "status": "completed" if result.returncode == 0 else "error"}),
        "correlation_id": correlation_id
    })

def handle_context_sync(msg_id, data):
    payload = json.loads(data.get("payload", "{}"))
    context_id = payload.get("context_id")
    from_agent = payload.get("from_agent")
    to_agent = payload.get("to_agent")
    operation = payload.get("operation")
    content = payload.get("content")
    version = payload.get("version", 1)
    crdt_state = payload.get("crdt_state", "{}")
    
    conn = sqlite3.connect(CONTEXT_DB)
    conn.execute("INSERT OR REPLACE INTO contexts (id, content, version, crdt_state, updated_at) VALUES (?, ?, ?, ?, ?)",
                 (context_id, content, version, crdt_state, int(__import__("time").time())))
    conn.execute("INSERT INTO context_sync_log (id, context_id, from_agent, to_agent, operation) VALUES (?, ?, ?, ?, ?)",
                 (str(__import__("uuid").uuid4()), context_id, from_agent, to_agent, operation))
    conn.commit()
    conn.close()

streams = {"bridge:messages": "0", "bridge:context": "0"}
while True:
    try:
        messages = r.xreadgroup("bridge-group", "consumer-1", streams, count=10, block=5000)
        for stream, msgs in messages:
            for msg_id, msg_data in msgs:
                msg_type = msg_data.get("type")
                if msg_type == "agent_invocation":
                    handle_invocation(msg_id, msg_data)
                elif msg_type == "context_sync":
                    handle_context_sync(msg_id, msg_data)
                r.xack(stream, "bridge-group", msg_id)
                streams[stream] = msg_id
    except Exception as e:
        print(f"Error: {e}")
PYEOF

    cd "${BRIDGE_DIR}" && python3 consumer.py &
    echo $! > "${BRIDGE_DIR}/consumer.pid"
    log "Message bus consumer started"
}

start_websocket_server() {
    log "Starting WebSocket server on port ${WS_PORT}..."
    
    cat > "${BRIDGE_DIR}/ws_server.py" <<'PYEOF'
import asyncio
import json
import websockets
import redis

r = redis.Redis(host="127.0.0.1", port=6379, decode_responses=True)
connected = set()

async def broadcast(message):
    if connected:
        await asyncio.gather(*[ws.send(json.dumps(message)) for ws in connected])

async def handler(websocket):
    connected.add(websocket)
    try:
        async for message in websocket:
            data = json.loads(message)
            if data.get("type") == "subscribe":
                pass
    finally:
        connected.remove(websocket)

async def redis_listener():
    pubsub = r.pubsub()
    pubsub.subscribe("bridge:events")
    for message in pubsub.listen():
        if message["type"] == "message":
            await broadcast(json.loads(message["data"]))

async def main():
    asyncio.create_task(redis_listener())
    async with websockets.serve(handler, "0.0.0.0", 4002):
        await asyncio.Future()

if __name__ == "__main__":
    asyncio.run(main())
PYEOF

    cd "${BRIDGE_DIR}" && python3 ws_server.py &
    echo $! > "${BRIDGE_DIR}/ws.pid"
    log "WebSocket server started on ws://localhost:${WS_PORT}"
}

start_all() {
    log "Starting bridge v2 services..."
    init_databases
    init_agent_registry
    check_redis
    start_message_bus_consumer
    start_graphql_gateway
    start_websocket_server
    log "All bridge v2 services started"
}

stop_all() {
    log "Stopping bridge v2 services..."
    for pid_file in "${BRIDGE_DIR}"/*.pid; do
        [[ -f "${pid_file}" ]] && kill $(cat "${pid_file}") 2>/dev/null || true
        rm -f "${pid_file}"
    done
    log "All bridge v2 services stopped"
}

status() {
    echo "=== Bridge v2 Status ==="
    echo "Databases:"
    [[ -f "${WORKFLOW_DB}" ]] && echo "  Workflows: $(sqlite3 ${WORKFLOW_DB} 'SELECT COUNT(*) FROM workflows;') workflows"
    [[ -f "${CONTEXT_DB}" ]] && echo "  Contexts: $(sqlite3 ${CONTEXT_DB} 'SELECT COUNT(*) FROM contexts;') contexts"
    [[ -f "${TRACE_DB}" ]] && echo "  Traces: $(sqlite3 ${TRACE_DB} 'SELECT COUNT(*) FROM traces;') traces"
    echo "Services:"
    for pid_file in "${BRIDGE_DIR}"/*.pid; do
        [[ -f "${pid_file}" ]] && echo "  $(basename ${pid_file} .pid): running (PID: $(cat ${pid_file}))" || echo "  $(basename ${pid_file} .pid): stopped"
    done
    echo "Redis: $(redis_cli ping 2>/dev/null || echo 'disconnected')"
    echo "Agent Registry: $(jq '.agents | length' ${AGENT_REGISTRY} 2>/dev/null || echo '0') agents"
}

usage() {
    cat <<EOF
Usage: $0 <command> [args...]

Commands:
  start                    Start all bridge v2 services
  stop                     Stop all bridge v2 services
  restart                  Restart all bridge v2 services
  status                   Show bridge v2 status
  
  # Agent Invocation
  invoke <agent_id> <prompt> [session_id] [trace_id]
                          Bidirectional agent invocation
  invoke-opencode <agent_id> <prompt> [session_id] [trace_id]
                          Direct opencode agent invocation
  invoke-openbot <agent_id> <prompt> [session_id] [trace_id]
                          Direct openbot agent invocation
  
  # Context Management
  create-context <session_id> <agent_id> <agent_type> <content>
                          Create shared context
  sync-context <context_id> <from_agent> <to_agent> <operation>
                          Sync context between agents
  link-contexts <source_id> <target_id> <link_type> [strength]
                          Link contexts with CRDT
  
  # Workflow Patterns
  map-reduce <workflow_id> <mapper_agent> <reducer_agent> <items_json> [session_id]
                          Map-reduce workflow
  pipeline <workflow_id> <stages_json> [input_json] [session_id]
                          Pipeline workflow
  swarm <workflow_id> <agents_json> <prompt> [session_id] [strategy]
                          Swarm workflow (consensus|majority|best)
  saga <workflow_id> <steps_json> [session_id]
                          Saga workflow with compensation
  reactive <workflow_id> <source_stream> <processor_agent> <processor_type> [window_size] [session_id]
                          Reactive streams workflow
  
  # GraphQL & WebSocket
  graphql                  Start GraphQL gateway only
  websocket                Start WebSocket server only
  
  # Utilities
  list-agents              List registered agents
  list-workflows           List workflows
  get-trace <trace_id>     Get trace details
  get-context <context_id> Get context details
EOF
}

case "${1:-}" in
    start) start_all ;;
    stop) stop_all ;;
    restart) stop_all; sleep 1; start_all ;;
    status) status ;;
    
    invoke)
        bidirectional_invoke "cli" "user" "${2%%:*}" "${2#*:}" "${3}" "${4:-$(uuidgen)}" "${5:-$(uuidgen)}"
        ;;
    invoke-opencode)
        invoke_opencode_agent "${2}" "${3}" "${4:-$(uuidgen)}" "${5:-$(uuidgen)}"
        ;;
    invoke-openbot)
        invoke_openbot_agent "${2}" "${3}" "${4:-$(uuidgen)}" "${5:-$(uuidgen)}"
        ;;
    
    create-context)
        create_context "${2}" "${3}" "${4}" "${5}"
        ;;
    sync-context)
        sync_context "${2}" "${3}" "${4}" "${5}"
        ;;
    link-contexts)
        link_contexts "${2}" "${3}" "${4}" "${5:-1.0}"
        ;;
    
    map-reduce)
        map_reduce_workflow "${2}" "${3}" "${4}" "${5}" "${6:-$(uuidgen)}"
        ;;
    pipeline)
        pipeline_workflow "${2}" "${3}" "${4:-{}}" "${5:-$(uuidgen)}"
        ;;
    swarm)
        swarm_workflow "${2}" "${3}" "${4}" "${5:-$(uuidgen)}" "${6:-consensus}"
        ;;
    saga)
        saga_workflow "${2}" "${3}" "${4:-$(uuidgen)}"
        ;;
    reactive)
        reactive_streams_workflow "${2}" "${3}" "${4}" "${5}" "${6:-10}" "${7:-$(uuidgen)}"
        ;;
    
    graphql)
        init_databases
        init_agent_registry
        start_graphql_gateway
        wait
        ;;
    websocket)
        start_websocket_server
        wait
        ;;
    
    list-agents)
        jq '.agents[] | "\(.id) (\(.type)): \(.capabilities | join(", "))"' "${AGENT_REGISTRY}"
        ;;
    list-workflows)
        sqlite3 "${WORKFLOW_DB}" "SELECT id, name, type, status FROM workflows ORDER BY created_at DESC;"
        ;;
    get-trace)
        sqlite3 "${TRACE_DB}" "SELECT * FROM traces WHERE trace_id='${2}';"
        sqlite3 "${TRACE_DB}" "SELECT * FROM spans WHERE trace_id='${2}' ORDER BY start_time;"
        ;;
    get-context)
        sqlite3 "${CONTEXT_DB}" "SELECT * FROM contexts WHERE id='${2}';"
        sqlite3 "${CONTEXT_DB}" "SELECT * FROM context_links WHERE source_context_id='${2}' OR target_context_id='${2}';"
        ;;
    
    *) usage; exit 1 ;;
esac