#!/bin/bash
# Shared Prompt Template Library
# Common prompts used across opencode and openbot

set -e

TEMPLATE_DIR=~/freellmapi-system/openbot/Shared/prompts
mkdir -p "$TEMPLATE_DIR"/{coding,reasoning,analysis,documentation,planning,review,debugging,general}

# Initialize built-in templates
init_templates() {
    echo "🔄 Initializing shared prompt templates..."
    
    # Coding templates
    cat > "$TEMPLATE_DIR/coding/feature-implementation.md" <<'EOF'
# Feature Implementation Template

## Task
Implement: {{feature_description}}

## Requirements
{{requirements}}

## Technical Constraints
- Language: {{language}}
- Framework: {{framework}}
- Tests required: {{test_required}}
- Follow existing patterns in: {{codebase_path}}

## Implementation Steps
1. Analyze existing codebase structure
2. Design the implementation approach
3. Write implementation with tests
4. Verify with test run
5. Document any new APIs

## Output
Provide:
- Implementation files
- Test files
- Brief documentation
EOF

    cat > "$TEMPLATE_DIR/coding/bug-fix.md" <<'EOF'
# Bug Fix Template

## Bug Description
{{bug_description}}

## Reproduction Steps
{{reproduction_steps}}

## Expected Behavior
{{expected_behavior}}

## Actual Behavior
{{actual_behavior}}

## Environment
- Language: {{language}}
- Framework: {{framework}}
- Version: {{version}}

## Debugging Approach
1. Reproduce the bug
2. Isolate root cause
3. Implement minimal fix
4. Add regression test
5. Verify fix

## Output
Provide:
- Root cause analysis
- Fix implementation
- Test case for regression
EOF

    cat > "$TEMPLATE_DIR/coding/code-review.md" <<'EOF'
# Code Review Template

## Review Request
Review the following changes:

{{changes_description}}

## Files Changed
{{files_list}}

## Review Checklist
- [ ] Correctness: Does it solve the problem?
- [ ] Readability: Is the code clear and well-structured?
- [ ] Performance: Any obvious bottlenecks?
- [ ] Security: Any vulnerabilities?
- [ ] Maintainability: Easy to modify and extend?
- [ ] Tests: Adequate coverage?
- [ ] Conventions: Follows project style?

## Output
Provide:
- Summary of findings
- Specific issues with line references
- Suggested improvements with code examples
- Overall recommendation: Approve / Request Changes / Reject
EOF

    cat > "$TEMPLATE_DIR/coding/refactoring.md" <<'EOF'
# Refactoring Template

## Refactoring Goal
{{refactoring_goal}}

## Current Code
{{current_code}}

## Issues with Current Code
{{issues}}

## Desired Outcome
{{desired_outcome}}

## Constraints
- Maintain backward compatibility: {{maintain_compat}}
- Performance requirements: {{perf_requirements}}
- Test coverage must not decrease

## Output
Provide:
- Refactored code
- Explanation of changes
- Migration guide if needed
- Test updates
EOF

    # Reasoning templates
    cat > "$TEMPLATE_DIR/reasoning/problem-solving.md" <<'EOF'
# Problem Solving Template

## Problem Statement
{{problem_statement}}

## Context
{{context}}

## Constraints
{{constraints}}

## Analysis Framework
1. **Decompose**: Break into sub-problems
2. **Hypothesize**: Generate potential solutions
3. **Evaluate**: Assess each against constraints
4. **Select**: Choose best approach
5. **Plan**: Create implementation steps

## Output
Provide:
- Problem decomposition
- Solution options with trade-offs
- Recommended approach with rationale
- Implementation plan
- Risk assessment
EOF

    cat > "$TEMPLATE_DIR/reasoning/architecture-decision.md" <<'EOF'
# Architecture Decision Record (ADR) Template

## Title
{{title}}

## Status
{{status}} (Proposed / Accepted / Superseded)

## Context
{{context}}

## Decision
{{decision}}

## Options Considered
{{options}}

## Consequences
### Positive
{{positive_consequences}}

### Negative
{{negative_consequences}}

## Implementation Notes
{{implementation_notes}}
EOF

    cat > "$TEMPLATE_DIR/reasoning/trade-off-analysis.md" <<'EOF'
# Trade-off Analysis Template

## Decision Point
{{decision_point}}

## Options
{{options}}

## Evaluation Criteria
{{criteria}}

## Analysis
| Criteria | Option A | Option B | Option C |
|----------|----------|----------|----------|
| {{criterion_1}} |  |  |  |
| {{criterion_2}} |  |  |  |
| {{criterion_3}} |  |  |  |

## Recommendation
{{recommendation}}

## Rationale
{{rationale}}
EOF

    # Analysis templates
    cat > "$TEMPLATE_DIR/analysis/root-cause.md" <<'EOF'
# Root Cause Analysis Template

## Incident Summary
{{incident_summary}}

## Timeline
{{timeline}}

## 5 Whys Analysis
1. Why did this happen? {{why_1}}
2. Why? {{why_2}}
3. Why? {{why_3}}
4. Why? {{why_4}}
5. Why? {{why_5}}

## Root Cause
{{root_cause}}

## Contributing Factors
{{contributing_factors}}

## Corrective Actions
{{corrective_actions}}

## Preventive Measures
{{preventive_measures}}
EOF

    cat > "$TEMPLATE_DIR/analysis/performance.md" <<'EOF'
# Performance Analysis Template

## System Under Analysis
{{system_description}}

## Performance Issue
{{issue_description}}

## Metrics
- Latency (p50/p95/p99): {{latency}}
- Throughput: {{throughput}}
- Error Rate: {{error_rate}}
- Resource Utilization: {{resource_util}}

## Analysis
### Bottlenecks Identified
{{bottlenecks}}

### Root Causes
{{root_causes}}

## Recommendations
{{recommendations}}

## Expected Impact
{{expected_impact}}
EOF

    # Documentation templates
    cat > "$TEMPLATE_DIR/documentation/api-docs.md" <<'EOF'
# API Documentation Template

## Endpoint
{{method}} {{path}}

## Description
{{description}}

## Parameters
| Name | Type | Required | Description |
|------|------|----------|-------------|
| {{param_name}} | {{param_type}} | {{required}} | {{param_desc}} |

## Request Body
{{request_schema}}

## Response
### Success ({{success_code}})
{{success_schema}}

### Errors
| Code | Description |
|------|-------------|
| {{error_code}} | {{error_desc}} |

## Example
### Request
{{request_example}}

### Response
{{response_example}}
EOF

    cat > "$TEMPLATE_DIR/documentation/architecture.md" <<'EOF'
# Architecture Documentation Template

## System Overview
{{overview}}

## Components
{{components}}

## Data Flow
{{data_flow}}

## Technology Stack
{{tech_stack}}

## Deployment Architecture
{{deployment_arch}}

## Scaling Strategy
{{scaling_strategy}}

## Security Considerations
{{security}}

## Monitoring & Observability
{{monitoring}}
EOF

    cat > "$TEMPLATE_DIR/documentation/runbook.md" <<'EOF'
# Runbook Template

## Service
{{service_name}}

## Overview
{{overview}}

## Common Operations
### {{operation_1}}
{{steps_1}}

### {{operation_2}}
{{steps_2}}

## Troubleshooting
### {{issue_1}}
**Symptoms:** {{symptoms_1}}
**Diagnosis:** {{diagnosis_1}}
**Resolution:** {{resolution_1}}

### {{issue_2}}
**Symptoms:** {{symptoms_2}}
**Diagnosis:** {{diagnosis_2}}
**Resolution:** {{resolution_2}}

## Escalation
{{escalation_contacts}}

## Related Documentation
{{related_docs}}
EOF

    # Planning templates
    cat > "$TEMPLATE_DIR/planning/sprint-planning.md" <<'EOF'
# Sprint Planning Template

## Sprint Goal
{{sprint_goal}}

## Capacity
- Team size: {{team_size}}
- Available days: {{available_days}}
- Total capacity: {{capacity}} story points

## Selected Work
| Story | Points | Assignee | Priority |
|-------|--------|----------|----------|
| {{story_1}} | {{points_1}} | {{assignee_1}} | {{priority_1}} |
| {{story_2}} | {{points_2}} | {{assignee_2}} | {{priority_2}} |

## Risks & Dependencies
{{risks}}

## Definition of Done
{{dod}}
EOF

    cat > "$TEMPLATE_DIR/planning/project-roadmap.md" <<'EOF'
# Project Roadmap Template

## Vision
{{vision}}

## Time Horizons
### Now (0-3 months)
{{now_items}}

### Next (3-6 months)
{{next_items}}

### Later (6-12 months)
{{later_items}}

## Key Milestones
| Milestone | Target Date | Success Criteria |
|-----------|-------------|------------------|
| {{milestone_1}} | {{date_1}} | {{criteria_1}} |
| {{milestone_2}} | {{date_2}} | {{criteria_2}} |

## Risks & Mitigations
{{risks}}

## Resource Requirements
{{resources}}
EOF

    # Review templates
    cat > "$TEMPLATE_DIR/review/security-audit.md" <<'EOF'
# Security Audit Template

## Scope
{{scope}}

## Findings Summary
| Severity | Count |
|----------|-------|
| Critical | {{critical_count}} |
| High | {{high_count}} |
| Medium | {{medium_count}} |
| Low | {{low_count}} |

## Detailed Findings
### {{finding_1}}
**Severity:** {{severity_1}}
**Location:** {{location_1}}
**Description:** {{description_1}}
**Impact:** {{impact_1}}
**Remediation:** {{remediation_1}}

### {{finding_2}}
**Severity:** {{severity_2}}
**Location:** {{location_2}}
**Description:** {{description_2}}
**Impact:** {{impact_2}}
**Remediation:** {{remediation_2}}

## Compliance Status
{{compliance_status}}

## Recommendations
{{recommendations}}
EOF

    cat > "$TEMPLATE_DIR/review/architecture-review.md" <<'EOF'
# Architecture Review Template

## System
{{system_name}}

## Review Scope
{{scope}}

## Assessment
### Strengths
{{strengths}}

### Concerns
{{concerns}}

### Risks
{{risks}}

## Recommendations
| Area | Recommendation | Priority | Effort |
|------|----------------|----------|--------|
| {{area_1}} | {{rec_1}} | {{priority_1}} | {{effort_1}} |
| {{area_2}} | {{rec_2}} | {{priority_2}} | {{effort_2}} |

## Decision
{{decision}}
EOF

    # Debugging templates
    cat > "$TEMPLATE_DIR/debugging/incident.md" <<'EOF'
# Incident Debugging Template

## Incident
{{incident_id}} - {{incident_title}}

## Status
{{status}} (Investigating / Mitigating / Resolved)

## Impact
{{impact_description}}

## Timeline
{{timeline}}

## Current Hypothesis
{{hypothesis}}

## Investigation Steps
1. {{step_1}}
2. {{step_2}}
3. {{step_3}}

## Mitigation
{{mitigation}}

## Root Cause (when known)
{{root_cause}}

## Action Items
{{action_items}}
EOF

    cat > "$TEMPLATE_DIR/debugging/systematic.md" <<'EOF'
# Systematic Debugging Template

## Problem
{{problem_description}}

## Environment
{{environment}}

## Reproduction
{{reproduction_steps}}

## Hypotheses (ordered by likelihood)
1. {{hypothesis_1}} - Verification: {{verification_1}}
2. {{hypothesis_2}} - Verification: {{verification_2}}
3. {{hypothesis_3}} - Verification: {{verification_3}}

## Investigation Log
| Time | Action | Result |
|------|--------|--------|
| {{time_1}} | {{action_1}} | {{result_1}} |

## Resolution
{{resolution}}

## Prevention
{{prevention}}
EOF

    # General templates
    cat > "$TEMPLATE_DIR/general/explanation.md" <<'EOF'
# Explanation Template

## Topic
{{topic}}

## Audience
{{audience}}

## Key Concepts
{{key_concepts}}

## Explanation
{{explanation}}

## Examples
{{examples}}

## Common Misconceptions
{{misconceptions}}

## Further Reading
{{further_reading}}
EOF

    cat > "$TEMPLATE_DIR/general/comparison.md" <<'EOF'
# Comparison Template

## Subjects
{{subject_a}} vs {{subject_b}}

## Criteria
{{criteria}}

## Comparison
| Criteria | {{subject_a}} | {{subject_b}} |
|----------|---------------|---------------|
| {{criterion_1}} | {{a_1}} | {{b_1}} |
| {{criterion_2}} | {{a_2}} | {{b_2}} |
| {{criterion_3}} | {{a_3}} | {{b_3}} |

## Verdict
{{verdict}}

## Recommendation
{{recommendation}}
EOF

    cat > "$TEMPLATE_DIR/general/decision.md" <<'EOF'
# Decision Template

## Decision Required
{{decision_required}}

## Background
{{background}}

## Options
{{options}}

## Analysis
{{analysis}}

## Recommendation
{{recommendation}}

## Next Steps
{{next_steps}}
EOF

    echo "✅ Prompt templates initialized"
}

# Render template with variables
render_template() {
    local template_file=$1
    shift
    local vars=("$@")
    
    if [[ ! -f "$template_file" ]]; then
        echo "Template not found: $template_file"
        return 1
    fi
    
    local content=$(cat "$template_file")
    
    for var in "${vars[@]}"; do
        if [[ "$var" == *"="* ]]; then
            key="${var%=*}"
            value="${var#*=}"
            content="${content//\{\{$key\}\}/$value}"
        fi
    done
    
    echo "$content"
}

# List templates
list_templates() {
    local category=$1
    
    if [[ -n "$category" ]]; then
        find "$TEMPLATE_DIR/$category" -name "*.md" 2>/dev/null | sed "s|$TEMPLATE_DIR/||"
    else
        find "$TEMPLATE_DIR" -name "*.md" | sed "s|$TEMPLATE_DIR/||"
    fi
}

# Get template content
get_template() {
    local category=$1
    local name=$2
    
    local file="$TEMPLATE_DIR/$category/$name.md"
    if [[ ! -f "$file" ]]; then
        file="$TEMPLATE_DIR/$name.md"
    fi
    
    if [[ ! -f "$file" ]]; then
        echo "Template not found: $category/$name"
        return 1
    fi
    
    cat "$file"
}

# Create custom template
create_template() {
    local category=$1
    local name=$2
    local content=$3
    
    mkdir -p "$TEMPLATE_DIR/$category"
    local file="$TEMPLATE_DIR/$category/$name.md"
    
    if [[ -n "$content" ]]; then
        echo "$content" > "$file"
    else
        # Read from stdin
        cat > "$file"
    fi
    
    echo "✅ Created template: $category/$name"
}

# Search templates
search_templates() {
    local query=$1
    
    grep -r -l "$query" "$TEMPLATE_DIR" --include="*.md" | sed "s|$TEMPLATE_DIR/||"
}

usage() {
    cat <<EOF
Shared Prompt Template Library

Usage: $0 <command> [args]

Commands:
  init                          - Initialize built-in templates
  render <template> [vars...]   - Render template with variables
  list [category]               - List templates
  get <category> <name>         - Get template content
  create <category> <name> [content] - Create custom template
  search <query>                - Search templates

Variables format: key=value
Example: $0 render coding/feature-implementation feature_description="Add user auth" language=python

Categories:
  coding, reasoning, analysis, documentation, planning, review, debugging, general

Examples:
  $0 init
  $0 list coding
  $0 render coding/feature-implementation feature_description="REST API" language=python
  $0 get reasoning/problem-solving
  $0 create custom/my-template "Custom template content"
  $0 search "bug"
EOF
}

case "${1:-}" in
    init) init_templates ;;
    render) 
        template=$2
        shift 2
        render_template "$TEMPLATE_DIR/$template.md" "$@" 
        ;;
    list) list_templates "$2" ;;
    get) get_template "$2" "$3" ;;
    create) create_template "$2" "$3" "$4" ;;
    search) search_templates "$2" ;;
    *) usage; exit 1 ;;
esac