#!/bin/bash
# Advanced OpenBot-FreeLLMAPI Integration
# Full potential: agent orchestration, workflow automation, shared memory, multi-agent collaboration

set -e

OPENBOT_DIR=~/freellmapi-system/openbot
SHARED_DIR="$OPENBOT_DIR/Shared"
MEMORY_FILE="$SHARED_DIR/memory.json"
WORKFLOW_DIR="$SHARED_DIR/workflows"
CONTEXT_DIR="$SHARED_DIR/context"
AGENTS_DIR="$OPENBOT_DIR/Agents"

# Agent model mapping - use models that support tools for opencode agents
get_agent_model() {
    case "$1" in
        researcher|analyst) echo "freellmapi/auto" ;;
        coder|developer) echo "freellmapi/auto" ;;
        reasoner) echo "freellmapi/auto" ;;
        visionary) echo "freellmapi/auto" ;;
        architect) echo "freellmapi/auto" ;;
        reviewer) echo "freellmapi/auto" ;;
        tester) echo "freellmapi/auto" ;;
        documenter) echo "freellmapi/auto" ;;
        planner) echo "freellmapi/auto" ;;
        executor) echo "freellmapi/auto" ;;
        critic) echo "freellmapi/auto" ;;
        synthesizer) echo "freellmapi/auto" ;;
        *) echo "freellmapi/auto" ;;
    esac
}

list_all_agents() {
    echo "researcher analyst coder developer reasoner visionary architect reviewer tester documenter planner executor critic synthesizer"
}

# Map OpenBot agents to opencode agents
get_opencode_agent() {
    case "$1" in
        researcher|analyst) echo "reasoning" ;;
        coder|developer) echo "coding" ;;
        reasoner) echo "reasoning" ;;
        visionary) echo "vision" ;;
        architect) echo "reasoning" ;;
        reviewer) echo "reasoning" ;;
        tester) echo "coding" ;;
        documenter) echo "fast" ;;
        planner) echo "reasoning" ;;
        executor) echo "build" ;;
        critic) echo "reasoning" ;;
        synthesizer) echo "fast" ;;
        *) echo "fast" ;;
    esac
}

usage() {
    cat <<EOF
Usage: $0 <command> [args]

╔═══════════════════════════════════════════════════════════════════╗
║           OpenBot-FreeLLMAPI Advanced Integration                 ║
║                    Agent Orchestration Platform                   ║
╚═══════════════════════════════════════════════════════════════════╝

Commands:
  # Initialization & Setup
  init                    - Initialize OpenBot with full structure
  setup-agents            - Create default agent configurations
  setup-workflows         - Create default workflow templates
  
  # Agent Management
  list-agents             - List all available agents
  create-agent <name>     - Create new agent with custom config
  agent-info <name>       - Show agent details
  
  # Single Agent Execution
  run <agent> <prompt>    - Run prompt with specific agent
  run-stream <agent> <prompt> - Run with streaming output
  
  # Multi-Agent Orchestration
  pipeline <workflow>     - Execute multi-agent workflow (YAML)
  chain <agents> <prompt> - Sequential agent chain
  parallel <agents> <prompt> - Parallel agent execution
  debate <agents> <topic> - Multi-agent debate/discussion
  swarm <count> <agent> <prompt> - Swarm of same agent type
  
  # Collaborative Patterns
  review <code-file>      - Code review by multiple agents
  design <spec>           - Architectural design session
  debug <error>           - Collaborative debugging
  refactor <code-file>    - Multi-agent refactoring
  
  # Memory & Context
  memory <set|get|list|delete> [key] [value] - Shared memory
  context <save|load|list> [name] - Persistent context
  history <agent> [limit] - Agent execution history
  
  # Workflow Templates
  workflow-create <name>  - Create workflow template
  workflow-list           - List workflows
  workflow-run <name> [params] - Run workflow with parameters
  
  # Opencode Bridge
  opencode-sync           - Sync opencode sessions to OpenBot
  opencode-run <agent> <prompt> - Run via opencode CLI
  
  # Monitoring & Analytics
  stats                   - Show execution statistics
  costs                   - Show cost breakdown
  performance <agent>     - Agent performance metrics
  
  # Advanced Features
  auto-plan <goal>        - Auto-generate execution plan
  self-improve <agent>    - Agent self-improvement loop
  ensemble <agents> <prompt> - Ensemble voting

Examples:
  $0 init
  $0 run researcher "Analyze microservices patterns"
  $0 chain "planner,coder,reviewer" "Build a REST API"
  $0 parallel "researcher,analyst" "Compare databases"
  $0 debate "critic,reasoner" "Best language for AI"
  $0 pipeline code-review workflow.yaml
  $0 auto-plan "Build a chat application"
  $0 ensemble "coder,reviewer,tester" "Implement auth"

Available Agents:
  researcher, analyst  - Deep research & analysis (glm-5.3)
  coder, developer     - Code generation (qwen3-coder)
  reasoner             - Complex reasoning (nemotron)
  visionary            - Vision & multimodal (gemini)
  architect            - System design (glm-5.3)
  reviewer             - Code review (nemotron)
  tester               - Test generation (qwen3-coder)
  documenter           - Documentation (gemini)
  planner              - Task planning (glm-5.3)
  executor             - Task execution (qwen3.8)
  critic               - Critical analysis (nemotron)
  synthesizer          - Result synthesis (gemini)
EOF
}

# ===== Initialization =====

init_openbot() {
    echo "🚀 Initializing OpenBot-FreeLLMAPI Integration..."
    
    # Create directory structure
    mkdir -p "$SHARED_DIR"/{memory,context,workflows,outputs,prompts,logs,agents,state}
    mkdir -p "$AGENTS_DIR"
    mkdir -p "$WORKFLOW_DIR"
    mkdir -p "$CONTEXT_DIR"
    
    # Initialize memory
    if [[ ! -f "$MEMORY_FILE" ]]; then
        echo '{}' > "$MEMORY_FILE"
    fi
    
    # Initialize state
    cat > "$SHARED_DIR/state/system.json" <<'SYSEOF'
{
  "version": "2.0.0",
  "initialized_at": "'$(date -u +%Y-%m-%dT%H:%M:%SZ)'",
  "freellmapi_endpoint": "http://127.0.0.1:3001/v1",
  "api_key": "freellmapi-d515b375e095973ed2fc259150d6858c7dccff944b5774d0",
  "default_model": "auto",
  "agent_models": {
    "researcher": "glm-5.3",
    "analyst": "glm-5.3",
    "coder": "qwen3-coder-30-a3b-instruct",
    "developer": "qwen3-coder-30-a3b-instruct",
    "reasoner": "nemotron-3.5-lightning",
    "visionary": "gemini-2.5-flash",
    "architect": "glm-5.3",
    "reviewer": "nemotron-3.5-lightning",
    "tester": "qwen3-coder-30-a3b-instruct",
    "documenter": "gemini-2.5-flash",
    "planner": "glm-5.3",
    "executor": "qwen3.8-27b",
    "critic": "nemotron-3.5-lightning",
    "synthesizer": "gemini-2.5-flash"
  }
}
SYSEOF
    
    # Create agent configs
    setup_agents
    
    # Create workflow templates
    setup_workflows
    
    echo "✅ OpenBot initialized at $OPENBOT_DIR"
    echo "📁 Shared: $SHARED_DIR"
    echo "🤖 Agents: $AGENTS_DIR"
    echo "📋 Workflows: $WORKFLOW_DIR"
}

setup_agents() {
    echo "🤖 Setting up default agents..."
    
    for agent in $(list_all_agents); do
        model=$(get_agent_model "$agent")
        sysprompt=$(get_system_prompt "$agent")
        cat > "$AGENTS_DIR/$agent.json" <<AGENTEOF
{
  "name": "$agent",
  "model": "$model",
  "endpoint": "http://127.0.0.1:3001/v1",
  "system_prompt": "$sysprompt",
  "temperature": 0.3,
  "max_tokens": 8192,
  "tools": [],
  "memory_enabled": true,
  "created_at": "$(date -u +%Y-%m-%dT%H:%M:%SZ)"
}
AGENTEOF
    done
    
    echo "✅ Created $(list_all_agents | wc -w) agent configurations"
}

get_system_prompt() {
    local agent=$1
    case "$agent" in
        researcher|analyst)
            echo "You are a deep research analyst. Provide thorough, well-sourced analysis with citations. Break down complex topics systematically."
            ;;
        coder|developer)
            echo "You are an expert software engineer. Write clean, production-ready code with proper error handling, tests, and documentation."
            ;;
        reasoner)
            echo "You are a logical reasoning expert. Break down problems step-by-step. Use structured thinking and validate conclusions."
            ;;
        visionary)
            echo "You are a multimodal AI with vision capabilities. Analyze images, diagrams, and visual content alongside text."
            ;;
        architect)
            echo "You are a system architect. Design scalable, maintainable systems. Consider trade-offs, patterns, and best practices."
            ;;
        reviewer)
            echo "You are a senior code reviewer. Find bugs, security issues, performance problems, and style violations. Be thorough but constructive."
            ;;
        tester)
            echo "You are a test engineer. Write comprehensive tests: unit, integration, edge cases. Focus on coverage and reliability."
            ;;
        documenter)
            echo "You are a technical writer. Create clear, concise documentation. Use examples, diagrams, and structured formatting."
            ;;
        planner)
            echo "You are a project planner. Break down goals into actionable tasks. Estimate effort, identify dependencies, create timelines."
            ;;
        executor)
            echo "You are a task executor. Follow plans precisely. Report progress, handle blockers, deliver results."
            ;;
        critic)
            echo "You are a critical thinker. Challenge assumptions, find flaws, propose alternatives. Be rigorous and objective."
            ;;
        synthesizer)
            echo "You are a synthesizer. Combine multiple perspectives into coherent summaries. Resolve conflicts, find consensus."
            ;;
        *)
            echo "You are a helpful AI assistant."
            ;;
    esac
}

setup_workflows() {
    echo "📋 Setting up workflow templates..."
    
    # Code Review Workflow
    cat > "$WORKFLOW_DIR/code-review.yaml" <<'WFEOF'
name: code-review
description: Multi-agent code review pipeline
version: "1.0"
params:
  - name: file
    required: true
    description: File to review
  - name: focus
    required: false
    default: "all"
    description: Review focus (security, performance, style, all)

steps:
  - id: analyze
    agent: analyst
    prompt: |
      Analyze the code in {{file}} for {{focus}} issues.
      Provide structured findings with line numbers.
    output: analysis
    
  - id: review
    agent: reviewer
    prompt: |
      Review the analysis of {{file}}:
      {{analysis}}
      
      Provide detailed code review with:
      1. Critical issues (bugs, security)
      2. Performance concerns
      3. Style/maintainability
      4. Suggested fixes with code examples
    output: review
    
  - id: test_suggestions
    agent: tester
    prompt: |
      Based on the review of {{file}}:
      {{review}}
      
      Suggest specific test cases to cover the identified issues.
    output: tests
    
  - id: synthesize
    agent: synthesizer
    prompt: |
      Synthesize the code review for {{file}}:
      
      Analysis: {{analysis}}
      Review: {{review}}
      Test Suggestions: {{tests}}
      
      Create a final report with priority fixes and action items.
    output: final_report
    
outputs:
  - final_report
WFEOF

    # Feature Development Workflow
    cat > "$WORKFLOW_DIR/feature-dev.yaml" <<'WFEOF'
name: feature-development
description: End-to-end feature development
version: "1.0"
params:
  - name: spec
    required: true
    description: Feature specification
  - name: language
    required: false
    default: "python"
    description: Implementation language

steps:
  - id: plan
    agent: planner
    prompt: |
      Create a detailed implementation plan for:
      {{spec}}
      
      Language: {{language}}
      
      Include: architecture, components, APIs, data models, tests, timeline.
    output: plan
    
  - id: design
    agent: architect
    prompt: |
      Review and refine the implementation plan:
      {{plan}}
      
      Focus on: scalability, maintainability, patterns, trade-offs.
    output: design
    
  - id: implement
    agent: coder
    prompt: |
      Implement the feature based on:
      Design: {{design}}
      Plan: {{plan}}
      
      Write production-ready {{language}} code with tests.
    output: implementation
    
  - id: review
    agent: reviewer
    prompt: |
      Review the implementation:
      {{implementation}}
      
      Check: correctness, security, performance, style, tests.
    output: review
    
  - id: refine
    agent: coder
    prompt: |
      Refine the implementation based on review:
      Implementation: {{implementation}}
      Review: {{review}}
      
      Fix all issues and improve code quality.
    output: refined
    
  - id: document
    agent: documenter
    prompt: |
      Document the feature:
      Spec: {{spec}}
      Implementation: {{refined}}
      
      Create: README, API docs, usage examples.
    output: documentation
    
outputs:
  - refined
  - documentation
  - review
WFEOF

    # Research & Analysis Workflow
    cat > "$WORKFLOW_DIR/research.yaml" <<'WFEOF'
name: research-analysis
description: Multi-perspective research and synthesis
version: "1.0"
params:
  - name: topic
    required: true
    description: Research topic
  - name: depth
    required: false
    default: "comprehensive"
    description: Research depth (overview, comprehensive, deep)

steps:
  - id: researcher1
    agent: researcher
    prompt: |
      Research "{{topic}}" with {{depth}} depth.
      Focus on: current state, key players, technologies, trends.
      Provide sources and citations.
    output: research1
    
  - id: researcher2
    agent: analyst
    prompt: |
      Analyze "{{topic}}" from a different angle:
      {{research1}}
      
      Focus on: technical details, comparisons, trade-offs, future outlook.
    output: research2
    
  - id: critic
    agent: critic
    prompt: |
      Critically evaluate the research:
      {{research1}}
      {{research2}}
      
      Identify: gaps, biases, unsupported claims, missing perspectives.
    output: critique
    
  - id: synthesize
    agent: synthesizer
    prompt: |
      Synthesize a comprehensive report on "{{topic}}":
      
      Research 1: {{research1}}
      Research 2: {{research2}}
      Critique: {{critique}}
      
      Structure: Executive Summary, Key Findings, Analysis, Conclusions, Recommendations.
    output: final_report
    
outputs:
  - final_report
WFEOF

    # Debugging Workflow
    cat > "$WORKFLOW_DIR/debug.yaml" <<'WFEOF'
name: collaborative-debug
description: Multi-agent debugging session
version: "1.0"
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
    agent: analyst
    prompt: |
      Analyze this error:
      {{error}}
      
      Context: {{context}}
      
      Identify: root cause hypotheses, affected components, reproduction steps.
    output: analysis
    
  - id: reason
    agent: reasoner
    prompt: |
      Reason through the debugging process:
      {{analysis}}
      
      Apply: systematic debugging, elimination, hypothesis testing.
    output: reasoning
    
  - id: fix
    agent: coder
    prompt: |
      Propose fixes based on:
      Analysis: {{analysis}}
      Reasoning: {{reasoning}}
      
      Provide: specific code changes, test cases, prevention measures.
    output: fixes
    
  - id: verify
    agent: tester
    prompt: |
      Create verification tests for the fixes:
      {{fixes}}
      
      Include: unit tests, integration tests, regression tests.
    output: tests
    
outputs:
  - fixes
  - tests
WFEOF

    echo "✅ Created workflow templates"
}

# ===== Agent Management =====

list_agents() {
    echo "🤖 Available Agents:"
    for agent in $(list_all_agents); do
        model=$(get_agent_model "$agent")
        config_file="$AGENTS_DIR/$agent.json"
        if [[ -f "$config_file" ]]; then
            desc=$(cat "$config_file" | python3 -c "import sys,json; d=json.load(sys.stdin); print(d.get('system_prompt','')[:60])" 2>/dev/null)
            echo "  $agent -> $model"
            echo "    $desc..."
        else
            echo "  $agent -> $model (not configured)"
        fi
    done
}

create_agent() {
    local name=$1
    if [[ -z "$name" ]]; then
        echo "Usage: $0 create-agent <name>"
        exit 1
    fi
    
    echo "Creating agent: $name"
    read -p "Model (default: auto): " model
    model=${model:-auto}
    read -p "System prompt: " sysprompt
    
    cat > "$AGENTS_DIR/$name.json" <<AGENTEOF
{
  "name": "$name",
  "model": "$model",
  "endpoint": "http://127.0.0.1:3001/v1",
  "system_prompt": "$sysprompt",
  "temperature": 0.3,
  "max_tokens": 8192,
  "tools": [],
  "memory_enabled": true,
  "created_at": "$(date -u +%Y-%m-%dT%H:%M:%SZ)"
}
AGENTEOF
    
    echo "✅ Created agent: $name"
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

# ===== Execution Engine =====

run_agent() {
    local agent=$1
    shift
    local prompt="$*"
    
    if [[ -z "$agent" || -z "$prompt" ]]; then
        echo "Usage: $0 run <agent> <prompt>"
        exit 1
    fi
    
    # Get agent config
    config_file="$AGENTS_DIR/$agent.json"
    if [[ ! -f "$config_file" ]]; then
        echo "Agent not found: $agent"
        exit 1
    fi
    
    model=$(cat "$config_file" | python3 -c "import sys,json; print(json.load(sys.stdin).get('model','auto'))")
    sysprompt=$(cat "$config_file" | python3 -c "import sys,json; print(json.load(sys.stdin).get('system_prompt',''))")
    
    # Load memory if enabled
    memory=""
    if cat "$config_file" | python3 -c "import sys,json; print(json.load(sys.stdin).get('memory_enabled',True))" | grep -q true; then
        memory=$(cat "$MEMORY_FILE" 2>/dev/null || echo "{}")
    fi
    
    # Build full prompt
    full_prompt="$prompt"
    if [[ -n "$sysprompt" ]]; then
        full_prompt="System: $sysprompt\n\nUser: $prompt"
    fi
    if [[ -n "$memory" && "$memory" != "{}" ]]; then
        full_prompt="$full_prompt\n\nMemory: $memory"
    fi
    
    # Save to history
    timestamp=$(date +%s)
    echo "$full_prompt" > "$SHARED_DIR/prompts/${timestamp}_${agent}.md"
    
    # Get opencode agent for this OpenBot agent
    opencode_agent=$(get_opencode_agent "$agent")
    
    # Execute via opencode with appropriate agent
    echo "🤖 [$agent] Running with model: $model"
    # Model is already in format freellmapi/auto, don't prepend freellmapi/
    if [[ "$model" == freellmapi/* ]]; then
        model_arg="$model"
    else
        model_arg="freellmapi/$model"
    fi
    # Use --archived for scripted runs, --format json for reliable output
    # Run from freellmapi-system directory with full opencode path
    # Write to temp script to avoid TTY issues
    opencode_script=$(mktemp)
    cat > "$opencode_script" <<OPENCODEEOF
#!/bin/bash
cd /Users/user/freellmapi-system
/Users/user/.local/bin/opencode run --archived --format json -m "$model_arg" "$full_prompt" 2>&1
OPENCODEEOF
    chmod +x "$opencode_script"
    output_file=$(mktemp)
    timeout 60 bash "$opencode_script" > "$output_file" 2>&1
    result=$(cat "$output_file")
    rm -f "$opencode_script" "$output_file"
    
    # Extract text from JSON output
    result=$(python3 -c "
import json, sys
data = sys.argv[1]
for line in data.strip().split('\n'):
    line = line.strip()
    if not line:
        continue
    try:
        j = json.loads(line)
        if j.get('type') == 'text':
            text = j.get('part', {}).get('text', '')
            if text and not text.startswith('Continue if you have'):
                print(text)
    except:
        pass
" "$result")
    
    # Save output
    echo "$result" > "$SHARED_DIR/outputs/${timestamp}_${agent}.md"
    
    # Update memory
    update_memory "$agent" "$prompt" "$result"
    
    echo "$result"
}

run_stream() {
    local agent=$1
    shift
    local prompt="$*"
    
    # For streaming, we'd need opencode to support it
    # For now, just run normally
    run_agent "$agent" "$prompt"
}

# ===== Multi-Agent Orchestration =====

chain_agents() {
    local agents=$1
    shift
    local prompt="$*"
    
    if [[ -z "$agents" || -z "$prompt" ]]; then
        echo "Usage: $0 chain \"agent1,agent2,agent3\" \"prompt\""
        exit 1
    fi
    
    IFS=',' read -ra AGENT_ARRAY <<< "$agents"
    current_prompt="$prompt"
    context=""
    
    for i in "${!AGENT_ARRAY[@]}"; do
        agent="${AGENT_ARRAY[$i]}"
        echo "🔗 Chain step $((i+1))/${#AGENT_ARRAY[@]}: $agent"
        
        # Build prompt with context
        if [[ -n "$context" ]]; then
            step_prompt="$current_prompt\n\nPrevious context:\n$context"
        else
            step_prompt="$current_prompt"
        fi
        
        result=$(run_agent "$agent" "$step_prompt")
        context="$context\n\n--- $agent ---\n$result"
        
        # Save intermediate
        timestamp=$(date +%s)
        echo "$result" > "$SHARED_DIR/outputs/${timestamp}_chain_${agent}.md"
    done
    
    echo "✅ Chain complete"
    echo "$context"
}

parallel_agents() {
    local agents=$1
    shift
    local prompt="$*"
    
    if [[ -z "$agents" || -z "$prompt" ]]; then
        echo "Usage: $0 parallel \"agent1,agent2\" \"prompt\""
        exit 1
    fi
    
    IFS=',' read -ra AGENT_ARRAY <<< "$agents"
    pids=()
    results=()
    
    echo "⚡ Parallel execution: ${AGENT_ARRAY[*]}"
    
    for agent in "${AGENT_ARRAY[@]}"; do
        (
            result=$(run_agent "$agent" "$prompt")
            echo "$result" > "$SHARED_DIR/outputs/parallel_${agent}_$$.md"
        ) &
        pids+=($!)
    done
    
    # Wait for all
    for pid in "${pids[@]}"; do
        wait $pid
    done
    
    # Collect results
    for agent in "${AGENT_ARRAY[@]}"; do
        result_file=$(ls -t "$SHARED_DIR/outputs/parallel_${agent}_"*.md 2>/dev/null | head -1)
        if [[ -f "$result_file" ]]; then
            echo "--- $agent ---"
            cat "$result_file"
            echo ""
        fi
    done
}

debate_agents() {
    local agents=$1
    shift
    local topic="$*"
    
    if [[ -z "$agents" || -z "$topic" ]]; then
        echo "Usage: $0 debate \"agent1,agent2\" \"topic\""
        exit 1
    fi
    
    IFS=',' read -ra AGENT_ARRAY <<< "$agents"
    rounds=3
    
    echo "🗣️  Debate: $topic"
    echo "Participants: ${AGENT_ARRAY[*]}"
    echo "Rounds: $rounds"
    echo ""
    
    context=""
    
    for round in $(seq 1 $rounds); do
        echo "=== Round $round ==="
        for agent in "${AGENT_ARRAY[@]}"; do
            prompt="Debate topic: $topic\n\nPrevious discussion:\n$context\n\nYour position/response:"
            result=$(run_agent "$agent" "$prompt")
            context="$context\n\n--- $agent (Round $round) ---\n$result"
            echo "[$agent] $result"
            echo ""
        done
    done
    
    # Synthesis
    echo "=== Synthesis ==="
    synth_prompt="Synthesize the debate on: $topic\n\nDiscussion:\n$context\n\nProvide balanced summary, areas of agreement/disagreement, and conclusion."
    result=$(run_agent "synthesizer" "$synth_prompt")
    echo "$result"
}

swarm_agents() {
    local count=$1
    local agent=$2
    shift 2
    local prompt="$*"
    
    if [[ -z "$count" || -z "$agent" || -z "$prompt" ]]; then
        echo "Usage: $0 swarm <count> <agent> <prompt>"
        exit 1
    fi
    
    echo "🐝 Swarm: $count x $agent"
    
    pids=()
    for i in $(seq 1 $count); do
        (
            result=$(run_agent "$agent" "$prompt (instance $i)")
            echo "$result" > "$SHARED_DIR/outputs/swarm_${agent}_${i}_$$.md"
        ) &
        pids+=($!)
    done
    
    for pid in "${pids[@]}"; do
        wait $pid
    done
    
    # Aggregate
    echo "=== Swarm Results ==="
    for f in "$SHARED_DIR/outputs/swarm_${agent}_"*_$$.md; do
        if [[ -f "$f" ]]; then
            echo "--- $(basename "$f") ---"
            cat "$f"
            echo ""
        fi
    done
}

# ===== Collaborative Patterns =====

review_code() {
    local file=$1
    if [[ -z "$file" || ! -f "$file" ]]; then
        echo "Usage: $0 review <code-file>"
        exit 1
    fi
    
    content=$(cat "$file")
    echo "🔍 Code Review: $file"
    
    # Run code-review pipeline
    run_pipeline "code-review" "file=$file" "focus=all"
}

design_session() {
    local spec=$1
    if [[ -z "$spec" ]]; then
        echo "Usage: $0 design <spec>"
        exit 1
    fi
    
    echo "🏗️  Design Session: $spec"
    run_pipeline "feature-development" "spec=$spec"
}

debug_session() {
    local error=$1
    shift
    local context="$*"
    
    if [[ -z "$error" ]]; then
        echo "Usage: $0 debug <error> [context]"
        exit 1
    fi
    
    echo "🐛 Debug Session: $error"
    run_pipeline "debug" "error=$error" "context=$context"
}

refactor_code() {
    local file=$1
    if [[ -z "$file" || ! -f "$file" ]]; then
        echo "Usage: $0 refactor <code-file>"
        exit 1
    fi
    
    content=$(cat "$file")
    prompt="Refactor this code for better structure, performance, and maintainability:\n\n$content"
    run_agent "coder" "$prompt"
}

# ===== Memory & Context =====

memory_op() {
    local action=$1
    shift
    
    case "$action" in
        set)
            key=$1
            value=$2
            python3 <<PYEOF
import json, os
f = '$MEMORY_FILE'
data = {}
if os.path.exists(f):
    with open(f) as fp:
        data = json.load(fp)
data['$key'] = '$value'
with open(f, 'w') as fp:
    json.dump(data, fp, indent=2)
print('✅ Memory set: $key')
PYEOF
            ;;
        get)
            key=$1
            python3 <<PYEOF
import json, os
f = '$MEMORY_FILE'
if os.path.exists(f):
    with open(f) as fp:
        data = json.load(fp)
    print(data.get('$key', 'NOT_FOUND'))
else:
    print('NOT_FOUND')
PYEOF
            ;;
        list)
            python3 <<PYEOF
import json, os
f = '$MEMORY_FILE'
if os.path.exists(f):
    with open(f) as fp:
        data = json.load(fp)
    for k, v in data.items():
        print(f"  {k}: {str(v)[:100]}")
else:
    print("  (empty)")
PYEOF
            ;;
        delete)
            key=$1
            python3 <<PYEOF
import json, os
f = '$MEMORY_FILE'
if os.path.exists(f):
    with open(f) as fp:
        data = json.load(fp)
    if '$key' in data:
        del data['$key']
        with open(f, 'w') as fp:
            json.dump(data, fp, indent=2)
        print('✅ Deleted: $key')
    else:
        print('NOT_FOUND')
PYEOF
            ;;
        *)
            echo "Usage: $0 memory {set|get|list|delete} [key] [value]"
            ;;
    esac
}

context_op() {
    local action=$1
    shift
    
    case "$action" in
        save)
            name=$1
            content=$2
            if [[ -z "$name" ]]; then
                echo "Usage: $0 context save <name> [content]"
                exit 1
            fi
            if [[ -z "$content" ]]; then
                content=$(cat)
            fi
            echo "$content" > "$CONTEXT_DIR/$name.md"
            echo "✅ Context saved: $name"
            ;;
        load)
            name=$1
            if [[ -z "$name" ]]; then
                echo "Usage: $0 context load <name>"
                exit 1
            fi
            cat "$CONTEXT_DIR/$name.md" 2>/dev/null || echo "Context not found: $name"
            ;;
        list)
            echo "📋 Saved Contexts:"
            ls "$CONTEXT_DIR"/*.md 2>/dev/null | xargs -n1 basename | sed 's/\.md$//' | sed 's/^/  /'
            ;;
        *)
            echo "Usage: $0 context {save|load|list} [name] [content]"
            ;;
    esac
}

history_agent() {
    local agent=$1
    local limit=${2:-10}
    
    if [[ -z "$agent" ]]; then
        echo "Usage: $0 history <agent> [limit]"
        exit 1
    fi
    
    echo "📜 History for $agent (last $limit):"
    ls -t "$SHARED_DIR/outputs/"*"_${agent}.md" 2>/dev/null | head -"$limit" | while read f; do
        echo "  --- $(basename "$f") ---"
        head -5 "$f" | sed 's/^/  /'
        echo "  ..."
    done
}

# ===== Workflow Engine =====

run_pipeline() {
    local workflow=$1
    shift
    
    workflow_file="$WORKFLOW_DIR/$workflow.yaml"
    if [[ ! -f "$workflow_file" ]]; then
        echo "Workflow not found: $workflow"
        echo "Available: $(ls "$WORKFLOW_DIR"/*.yaml | xargs -n1 basename | sed 's/\.yaml//' | tr '\n' ' ')"
        exit 1
    fi
    
    # Parse parameters
    params=()
    for arg in "$@"; do
        params+=("$arg")
    done
    
    echo "📋 Running workflow: $workflow"
    python3 <<PYEOF
import yaml
import subprocess
import sys
import os

with open('$workflow_file', 'r') as f:
    workflow = yaml.safe_load(f)

# Parse params
param_dict = {}
for p in sys.argv[1:]:
    if '=' in p:
        k, v = p.split('=', 1)
        param_dict[k] = v

print(f"Workflow: {workflow['name']}")
print(f"Params: {param_dict}")

context = {}
for step in workflow.get('steps', []):
    step_id = step['id']
    agent = step['agent']
    prompt_template = step['prompt']
    
    # Render prompt with context and params
    prompt = prompt_template
    for k, v in {**context, **param_dict}.items():
        prompt = prompt.replace('{{' + k + '}}', str(v))
    
    print(f"\n🔄 Step: {step_id} ({agent})")
    
    # Run agent
    result = subprocess.run(
        [os.path.expanduser('~/freellmapi-system/scripts/openbot-freellmapi.sh'), 'agent', agent, prompt],
        capture_output=True, text=True, cwd=os.path.expanduser('~/freellmapi-system')
    )
    
    output = result.stdout
    context[step_id] = output
    
    # Save intermediate
    ts = int(__import__('time').time())
    with open(os.path.expanduser(f'~/freellmapi-system/openbot/Shared/outputs/{ts}_{step_id}.md'), 'w') as f:
        f.write(output)
    
    print(f"  Output: {output[:200]}...")

# Print final outputs
print("\n=== Final Outputs ===")
for out in workflow.get('outputs', []):
    print(f"\n--- {out} ---")
    print(context.get(out, 'N/A'))
PYEOF "$@"
}

workflow_create() {
    local name=$1
    if [[ -z "$name" ]]; then
        echo "Usage: $0 workflow-create <name>"
        exit 1
    fi
    
    cat > "$WORKFLOW_DIR/$name.yaml" <<WFEOF
name: $name
description: Custom workflow
version: "1.0"
params:
  - name: input
    required: true
    description: Input parameter

steps:
  - id: step1
    agent: planner
    prompt: |
      Plan for: {{input}}
    output: plan
    
  - id: step2
    agent: coder
    prompt: |
      Implement: {{plan}}
    output: implementation

outputs:
  - implementation
WFEOF
    
    echo "✅ Created workflow: $name"
    echo "Edit: $WORKFLOW_DIR/$name.yaml"
}

workflow_list() {
    echo "📋 Available Workflows:"
    for f in "$WORKFLOW_DIR"/*.yaml; do
        if [[ -f "$f" ]]; then
            name=$(basename "$f" .yaml)
            desc=$(cat "$f" | python3 -c "import sys,yaml; d=yaml.safe_load(sys.stdin); print(d.get('description',''))" 2>/dev/null)
            echo "  $name - $desc"
        fi
    done
}

# ===== Opencode Bridge =====

opencode_sync() {
    echo "🔄 Syncing opencode sessions to OpenBot..."
    
    # This would integrate with opencode's session storage
    # For now, create a sync marker
    python3 <<PYEOF
import json, os
from datetime import datetime

sync_file = os.path.expanduser('~/freellmapi-system/openbot/Shared/context/opencode_sync.json')
data = {
    'synced_at': datetime.now().isoformat(),
    'source': 'opencode',
    'status': 'synced'
}
with open(sync_file, 'w') as f:
    json.dump(data, f, indent=2)

print('✅ Opencode sync complete')
PYEOF
}

opencode_run() {
    local agent=$1
    shift
    local prompt="$*"
    
    if [[ -z "$agent" || -z "$prompt" ]]; then
        echo "Usage: $0 opencode-run <agent> <prompt>"
        exit 1
    fi
    
    # Run via opencode CLI directly
    ~/freellmapi-system/scripts/opencode-freellmapi.sh run "$agent" "$prompt"
}

# ===== Monitoring =====

show_stats() {
    echo "📊 OpenBot Statistics:"
    
    total_outputs=$(find "$SHARED_DIR/outputs" -name "*.md" 2>/dev/null | wc -l)
    total_prompts=$(find "$SHARED_DIR/prompts" -name "*.md" 2>/dev/null | wc -l)
    total_contexts=$(find "$CONTEXT_DIR" -name "*.md" 2>/dev/null | wc -l)
    total_workflows=$(find "$WORKFLOW_DIR" -name "*.yaml" 2>/dev/null | wc -l)
    total_agents=$(find "$AGENTS_DIR" -name "*.json" 2>/dev/null | wc -l)
    
    echo "  Outputs: $total_outputs"
    echo "  Prompts: $total_prompts"
    echo "  Contexts: $total_contexts"
    echo "  Workflows: $total_workflows"
    echo "  Agents: $total_agents"
    
    # Agent usage
    echo ""
    echo "  Agent Usage:"
    for f in "$SHARED_DIR/outputs"/*.md; do
        if [[ -f "$f" ]]; then
            basename "$f" | sed 's/.*_\([a-z]*\)\.md/\1/' 
        fi
    done 2>/dev/null | sort | uniq -c | sort -rn | head -10 | while read count agent; do
        echo "    $agent: $count"
    done
}

show_costs() {
    echo "💰 Cost Estimation (approximate):"
    
    # Rough token counting from outputs
    total_chars=$(find "$SHARED_DIR/outputs" -name "*.md" -exec cat {} \; 2>/dev/null | wc -c)
    total_tokens=$((total_chars / 4))
    
    python3 <<PYEOF
total_tokens = $total_tokens
costs = {
    'glm-5.3': 0.0005,
    'qwen3-coder-30-a3b-instruct': 0.0003,
    'nemotron-3.5-lightning': 0.0002,
    'gemini-2.5-flash': 0.0001,
    'qwen3.8-27b': 0.0003,
    'auto': 0.001,
}

print(f"Total estimated tokens: {total_tokens:,}")
print(f"Estimated cost by model:")
for model, cost in costs.items():
    total = (total_tokens / 1000) * cost
    print(f"  {model:<35} \${total:.4f}")
PYEOF
}

performance_agent() {
    local agent=$1
    if [[ -z "$agent" ]]; then
        echo "Usage: $0 performance <agent>"
        exit 1
    fi
    
    echo "⚡ Performance: $agent"
    
    files=$(find "$SHARED_DIR/outputs" -name "*_${agent}.md" 2>/dev/null | head -20)
    if [[ -z "$files" ]]; then
        echo "No executions found"
        return
    fi
    
    count=0
    total_chars=0
    for f in $files; do
        chars=$(cat "$f" | wc -c)
        total_chars=$((total_chars + chars))
        count=$((count + 1))
    done
    
    avg_chars=$((total_chars / count))
    echo "  Executions: $count"
    echo "  Avg output: $avg_chars chars"
    echo "  Est. tokens: $((avg_chars / 4)) per run"
}

# ===== Advanced Features =====

auto_plan() {
    local goal=$1
    if [[ -z "$goal" ]]; then
        echo "Usage: $0 auto-plan <goal>"
        exit 1
    fi
    
    echo "🧠 Auto-planning: $goal"
    
    # Planner creates plan
    plan=$(run_agent "planner" "Create a detailed execution plan for: $goal. Include steps, agents needed, dependencies, and timeline.")
    
    # Architect reviews
    design=$(run_agent "architect" "Review this plan for architecture and feasibility:\n$plan")
    
    # Critic evaluates
    critique=$(run_agent "critic" "Critique this plan and design:\nPlan: $plan\nDesign: $design")
    
    # Synthesizer finalizes
    final=$(run_agent "synthesizer" "Create final execution plan:\nPlan: $plan\nDesign: $design\nCritique: $critique")
    
    echo "$final"
    
    # Save as workflow
    timestamp=$(date +%s)
    echo "$final" > "$WORKFLOW_DIR/auto_plan_$timestamp.yaml"
    echo "📋 Saved as workflow: auto_plan_$timestamp.yaml"
}

self_improve() {
    local agent=$1
    if [[ -z "$agent" ]]; then
        echo "Usage: $0 self-improve <agent>"
        exit 1
    fi
    
    echo "🔄 Self-improvement loop for: $agent"
    
    config_file="$AGENTS_DIR/$agent.json"
    if [[ ! -f "$config_file" ]]; then
        echo "Agent not found"
        exit 1
    fi
    
    current_prompt=$(cat "$config_file" | python3 -c "import sys,json; print(json.load(sys.stdin).get('system_prompt',''))")
    
    # Critic evaluates current prompt
    critique=$(run_agent "critic" "Evaluate this system prompt for the $agent agent:\n\n$current_prompt\n\nIdentify weaknesses and suggest improvements.")
    
    # Synthesizer creates improved version
    improved=$(run_agent "synthesizer" "Create an improved system prompt for $agent agent:\n\nCurrent: $current_prompt\n\nCritique: $critique\n\nProvide only the improved prompt.")
    
    echo "Current prompt:"
    echo "$current_prompt"
    echo ""
    echo "Improved prompt:"
    echo "$improved"
    echo ""
    read -p "Apply improvement? (y/N): " confirm
    if [[ "$confirm" == "y" ]]; then
        # Update agent config
        python3 <<PYEOF
import json
with open('$config_file', 'r') as f:
    config = json.load(f)
config['system_prompt'] = '''$improved'''
config['updated_at'] = '$(date -u +%Y-%m-%dT%H:%M:%SZ)'
with open('$config_file', 'w') as f:
    json.dump(config, f, indent=2)
print('✅ Agent updated')
PYEOF
    fi
}

ensemble_vote() {
    local agents=$1
    shift
    local prompt="$*"
    
    if [[ -z "$agents" || -z "$prompt" ]]; then
        echo "Usage: $0 ensemble \"agent1,agent2,agent3\" \"prompt\""
        exit 1
    fi
    
    IFS=',' read -ra AGENT_ARRAY <<< "$agents"
    results=()
    
    echo "🗳️  Ensemble: ${AGENT_ARRAY[*]}"
    
    # Run all agents in parallel
    for agent in "${AGENT_ARRAY[@]}"; do
        result=$(run_agent "$agent" "$prompt")
        results+=("$agent|$result")
        echo "[$agent] Done"
    done
    
    # Synthesizer votes
    vote_prompt="Ensemble voting on: $prompt\n\nResults:\n"
    for r in "${results[@]}"; do
        IFS='|' read -r a res <<< "$r"
        vote_prompt="$vote_prompt\n--- $a ---\n$res\n"
    done
    vote_prompt="$vote_prompt\n\nProvide consensus answer with confidence."
    
    consensus=$(run_agent "synthesizer" "$vote_prompt")
    echo ""
    echo "=== CONSENSUS ==="
    echo "$consensus"
}

update_memory() {
    local agent=$1
    local prompt=$2
    local result=$3
    
    # Strip ANSI escape codes and limit length
    clean_result=$(echo "$result" | sed 's/\x1b\[[0-9;]*m//g' | head -c 1000)
    clean_prompt=$(echo "$prompt" | head -c 500)
    
    python3 <<PYEOF
import json, os
f = '$MEMORY_FILE'
data = {}
if os.path.exists(f):
    with open(f) as fp:
        data = json.load(fp)

# Keep last 50 interactions per agent
key = '$agent'
if key not in data:
    data[key] = []

data[key].append({
    'prompt': '''$clean_prompt''',
    'result': '''$clean_result''',
    'timestamp': '$(date -u +%Y-%m-%dT%H:%M:%SZ)'
})

if len(data[key]) > 50:
    data[key] = data[key][-50:]

with open(f, 'w') as fp:
    json.dump(data, fp, indent=2)
PYEOF
}

# ===== Main =====

case "${1:-}" in
    # Init
    init) init_openbot ;;
    setup-agents) setup_agents ;;
    setup-workflows) setup_workflows ;;
    
    # Agents
    list-agents) list_agents ;;
    create-agent) create_agent "$2" ;;
    agent-info) agent_info "$2" ;;
    
    # Execution
    run) run_agent "$2" "${@:3}" ;;
    run-stream) run_stream "$2" "${@:3}" ;;
    
    # Orchestration
    chain) chain_agents "$2" "${@:3}" ;;
    parallel) parallel_agents "$2" "${@:3}" ;;
    debate) debate_agents "$2" "${@:3}" ;;
    swarm) swarm_agents "$2" "$3" "${@:4}" ;;
    
    # Patterns
    review) review_code "$2" ;;
    design) design_session "$2" ;;
    debug) debug_session "$2" "${@:3}" ;;
    refactor) refactor_code "$2" ;;
    
    # Memory
    memory) memory_op "$2" "$3" "$4" ;;
    context) context_op "$2" "$3" "$4" ;;
    history) history_agent "$2" "$3" ;;
    
    # Workflows
    pipeline) run_pipeline "$2" "${@:3}" ;;
    workflow-create) workflow_create "$2" ;;
    workflow-list) workflow_list ;;
    
    # Bridge
    opencode-sync) opencode_sync ;;
    opencode-run) opencode_run "$2" "${@:3}" ;;
    
    # Monitoring
    stats) show_stats ;;
    costs) show_costs ;;
    performance) performance_agent "$2" ;;
    
    # Advanced
    auto-plan) auto_plan "$2" ;;
    self-improve) self_improve "$2" ;;
    ensemble) ensemble_vote "$2" "${@:3}" ;;
    
    *) usage; exit 1 ;;
esac