#!/bin/bash
# Unified Cost Tracking for FreeLLMAPI
# Tracks costs across opencode and openbot

set -e

COST_DIR=~/freellmapi-system/openbot/Shared/costs
mkdir -p "$COST_DIR"/{data,reports,logs}

# Initialize cost database
init_cost_db() {
    cat > "$COST_DIR/init_db.py" <<'PYEOF'
#!/usr/bin/env python3
import sqlite3
import os

DB_DIR = os.path.expanduser("~/.freellmapi")
COST_DB = os.path.join(DB_DIR, "unified_costs.db")

conn = sqlite3.connect(COST_DB)
cursor = conn.cursor()

cursor.execute('''
    CREATE TABLE IF NOT EXISTS cost_entries (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        timestamp TEXT NOT NULL,
        system TEXT NOT NULL,
        agent TEXT,
        model TEXT NOT NULL,
        provider TEXT,
        input_tokens INTEGER DEFAULT 0,
        output_tokens INTEGER DEFAULT 0,
        input_cost REAL DEFAULT 0,
        output_cost REAL DEFAULT 0,
        total_cost REAL DEFAULT 0,
        task_type TEXT,
        session_id TEXT,
        request_id TEXT UNIQUE
    )
''')

cursor.execute('''
    CREATE TABLE IF NOT EXISTS budgets (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        name TEXT UNIQUE NOT NULL,
        period TEXT NOT NULL,
        amount REAL NOT NULL,
        alert_threshold REAL DEFAULT 0.8,
        created_at TEXT DEFAULT CURRENT_TIMESTAMP
    )
''')

cursor.execute('''
    CREATE TABLE IF NOT EXISTS budget_usage (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        budget_id INTEGER NOT NULL,
        period_start TEXT NOT NULL,
        period_end TEXT NOT NULL,
        spent REAL DEFAULT 0,
        FOREIGN KEY (budget_id) REFERENCES budgets(id)
    )
''')

cursor.execute('CREATE INDEX IF NOT EXISTS idx_cost_timestamp ON cost_entries(timestamp)')
cursor.execute('CREATE INDEX IF NOT EXISTS idx_cost_system ON cost_entries(system)')
cursor.execute('CREATE INDEX IF NOT EXISTS idx_cost_model ON cost_entries(model)')
cursor.execute('CREATE INDEX IF NOT EXISTS idx_cost_session ON cost_entries(session_id)')

cursor.execute('''
    INSERT OR IGNORE INTO budgets (name, period, amount, alert_threshold) VALUES
    ('daily_budget', 'daily', 10.0, 0.8),
    ('weekly_budget', 'weekly', 50.0, 0.8),
    ('monthly_budget', 'monthly', 200.0, 0.8)
''')

conn.commit()
conn.close()
print("✅ Unified cost database initialized at", COST_DB)
PYEOF
    python3 "$COST_DIR/init_db.py"
}

# Cost model pricing using Python
get_model_cost() {
    python3 -c "
cost_map = {
    'gpt-4.1': (0.015, 0.06),
    'gpt-4o': (0.005, 0.015),
    'gpt-4o-mini': (0.00015, 0.0006),
    'claude-opus-4-5': (0.015, 0.075),
    'claude-sonnet-4-5': (0.003, 0.015),
    'claude-haiku-4-5': (0.00025, 0.00125),
    'gemini-3.8-flash': (0.0001, 0.0004),
    'gemini-flash': (0.0001, 0.0004),
    'gemini-3.7-flash': (0.0001, 0.0004),
    'gemini-3.6-flash': (0.0001, 0.0004),
    'gemini-3.5-flash': (0.0001, 0.0004),
    'glm-5.3': (0.0005, 0.001),
    'glm-5.3-flash': (0.0001, 0.0003),
    'qwen3-coder-30b-a3b-instruct': (0.0002, 0.0006),
    'qwen3.8-27b': (0.0002, 0.0006),
    'qwen-3.8-27b': (0.0002, 0.0006),
    'deepseek-v4-flash': (0.0001, 0.0004),
    'deepseek-v4-pro': (0.0005, 0.002),
    'auto': (0.001, 0.003),
    'fusion': (0.001, 0.003),
}
model = '$1'
in_cost, out_cost = cost_map.get(model, (0.001, 0.003))
print(f'{in_cost} {out_cost}')
"
}

# Record cost entry
record_cost() {
    local system="$1"
    local agent="$2"
    local model="$3"
    local provider="$4"
    local input_tokens="$5"
    local output_tokens="$6"
    local task_type="$7"
    local session_id="$8"
    local request_id="$9"
    
    read -r in_cost out_cost <<< $(get_model_cost "$model")
    
    python3 -c "
import sqlite3
import os
DB_DIR = os.path.expanduser('~/.freellmapi')
conn = sqlite3.connect(os.path.join(DB_DIR, 'unified_costs.db'))
cursor = conn.cursor()
from datetime import datetime
timestamp = datetime.utcnow().isoformat()
input_cost = $input_tokens * $in_cost / 1000
output_cost = $output_tokens * $out_cost / 1000
total_cost = input_cost + output_cost
cursor.execute('''
    INSERT OR IGNORE INTO cost_entries 
    (timestamp, system, agent, model, provider, input_tokens, output_tokens, input_cost, output_cost, total_cost, task_type, session_id, request_id)
    VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
''', (timestamp, '$system', '$agent', '$model', '$provider', $input_tokens, $output_tokens, input_cost, output_cost, total_cost, '$task_type', '$session_id', '$request_id'))
conn.commit()
conn.close()
print(f'✅ Cost recorded: \${total_cost:.6f} (\$model, \${input_tokens}in/\${output_tokens}out)')
"
}

# Get cost summary
get_cost_summary() {
    local period="${1:-daily}"
    
    python3 -c "
import sqlite3
import os
from datetime import datetime, timedelta

DB_DIR = os.path.expanduser('~/.freellmapi')
conn = sqlite3.connect(os.path.join(DB_DIR, 'unified_costs.db'))
cursor = conn.cursor()

now = datetime.now()
if '$period' == 'daily':
    since = (now - timedelta(days=1)).isoformat()
elif '$period' == 'weekly':
    since = (now - timedelta(days=7)).isoformat()
elif '$period' == 'monthly':
    since = (now - timedelta(days=30)).isoformat()
else:
    since = '2000-01-01'

cursor.execute('''
    SELECT 
        COUNT(*) as requests,
        SUM(input_tokens) as total_input,
        SUM(output_tokens) as total_output,
        SUM(total_cost) as total_cost,
        system,
        model
    FROM cost_entries 
    WHERE timestamp > ?
    GROUP BY system, model
    ORDER BY total_cost DESC
''', (since,))

rows = cursor.fetchall()
print(f'Cost Summary ({period}):')
print(f'{\"System\":<12} {\"Model\":<35} {\"Requests\":<10} {\"Input Tokens\":<15} {\"Output Tokens\":<15} {\"Cost\":<10}')
print('-' * 100)
total = 0
for row in rows:
    print(f'{row[4]:<12} {row[5]:<35} {row[0]:<10} {row[1]:<15} {row[2]:<15} \${row[3]:.6f}')
    total += row[3] or 0
print('-' * 100)
print(f'{\"TOTAL\":<12} {\"\":<35} {\"\":<10} {\"\":<15} {\"\":<15} \${total:.6f}')

# Budget check
cursor.execute('SELECT name, period, amount, alert_threshold FROM budgets')
budgets = cursor.fetchall()
print()
print('Budget Status:')
for b in budgets:
    days = 1 if b[1]=='daily' else 7 if b[1]=='weekly' else 30
    period_start = (now - timedelta(days=days)).isoformat()
    cursor.execute('SELECT SUM(total_cost) FROM cost_entries WHERE timestamp > ?', (period_start,))
    spent = cursor.fetchone()[0] or 0
    pct = (spent / b[2] * 100) if b[2] > 0 else 0
    status = '🔴 OVER' if pct >= 100 else '🟡 WARNING' if pct >= b[3]*100 else '🟢 OK'
    print(f'  {b[0]} ({b[1]}): \${spent:.4f} / \${b[2]:.2f} ({pct:.1f}%) {status}')

conn.close()
"
}

# Get cost by agent
get_cost_by_agent() {
    local period="${1:-daily}"
    
    python3 -c "
import sqlite3
import os
from datetime import datetime, timedelta

DB_DIR = os.path.expanduser('~/.freellmapi')
conn = sqlite3.connect(os.path.join(DB_DIR, 'unified_costs.db'))
cursor = conn.cursor()

now = datetime.now()
if '$period' == 'daily':
    since = (now - timedelta(days=1)).isoformat()
elif '$period' == 'weekly':
    since = (now - timedelta(days=7)).isoformat()
elif '$period' == 'monthly':
    since = (now - timedelta(days=30)).isoformat()
else:
    since = '2000-01-01'

cursor.execute('''
    SELECT 
        agent,
        system,
        COUNT(*) as requests,
        SUM(input_tokens + output_tokens) as total_tokens,
        SUM(total_cost) as total_cost
    FROM cost_entries 
    WHERE timestamp > ?
    GROUP BY agent, system
    ORDER BY total_cost DESC
''', (since,))

rows = cursor.fetchall()
print(f'Cost by Agent ({period}):')
print(f'{\"Agent\":<30} {\"System\":<10} {\"Requests\":<10} {\"Tokens\":<15} {\"Cost\":<10}')
print('-' * 80)
for row in rows:
    agent = row[0] or 'unknown'
    print(f'{agent:<30} {row[1]:<10} {row[2]:<10} {row[3]:<15} \${row[4]:.6f}')

conn.close()
"
}

# Get cost trend
get_cost_trend() {
    local days="${1:-7}"
    
    python3 -c "
import sqlite3
import os
from datetime import datetime, timedelta

DB_DIR = os.path.expanduser('~/.freellmapi')
conn = sqlite3.connect(os.path.join(DB_DIR, 'unified_costs.db'))
cursor = conn.cursor()

print(f'Cost Trend (last $days days):')
print(f'{\"Date\":<12} {\"Requests\":<10} {\"Tokens\":<15} {\"Cost\":<10}')
print('-' * 50)

for i in range($days - 1, -1, -1):
    day = (datetime.now() - timedelta(days=i)).date()
    day_start = day.isoformat()
    day_end = (day + timedelta(days=1)).isoformat()
    
    cursor.execute('''
        SELECT COUNT(*), SUM(input_tokens + output_tokens), SUM(total_cost)
        FROM cost_entries 
        WHERE timestamp >= ? AND timestamp < ?
    ''', (day_start, day_end))
    
    row = cursor.fetchone()
    requests = row[0] or 0
    tokens = row[1] or 0
    cost = row[2] or 0
    print(f'{day} {requests:<10} {tokens:<15} \${cost:.6f}')

conn.close()
"
}

# Check budget alerts
check_budget_alerts() {
    python3 -c "
import sqlite3
import os
from datetime import datetime, timedelta

DB_DIR = os.path.expanduser('~/.freellmapi')
conn = sqlite3.connect(os.path.join(DB_DIR, 'unified_costs.db'))
cursor = conn.cursor()

now = datetime.now()
cursor.execute('SELECT id, name, period, amount, alert_threshold FROM budgets')
budgets = cursor.fetchall()

alerts = []
for b in budgets:
    days = 1 if b[2]=='daily' else 7 if b[2]=='weekly' else 30
    period_start = (now - timedelta(days=days)).isoformat()
    cursor.execute('SELECT SUM(total_cost) FROM cost_entries WHERE timestamp > ?', (period_start,))
    spent = cursor.fetchone()[0] or 0
    pct = (spent / b[3] * 100) if b[3] > 0 else 0
    
    if pct >= 100:
        alerts.append(f'🔴 CRITICAL: {b[1]} budget EXCEEDED (\${spent:.4f} / \${b[3]:.2f})')
    elif pct >= b[4]*100:
        alerts.append(f'🟡 WARNING: {b[1]} budget at {pct:.1f}% (\${spent:.4f} / \${b[3]:.2f})')

if alerts:
    for a in alerts:
        print(a)
else:
    print('✅ All budgets within limits')

conn.close()
"
}

# Export cost data
export_costs() {
    local format="${1:-json}"
    local period="${2:-monthly}"
    
    python3 -c "
import sqlite3
import os
import json
import csv
import sys
from datetime import datetime, timedelta

DB_DIR = os.path.expanduser('~/.freellmapi')
conn = sqlite3.connect(os.path.join(DB_DIR, 'unified_costs.db'))
cursor = conn.cursor()

now = datetime.now()
if '$period' == 'daily':
    since = (now - timedelta(days=1)).isoformat()
elif '$period' == 'weekly':
    since = (now - timedelta(days=7)).isoformat()
elif '$period' == 'monthly':
    since = (now - timedelta(days=30)).isoformat()
else:
    since = '2000-01-01'

cursor.execute('SELECT * FROM cost_entries WHERE timestamp > ? ORDER BY timestamp', (since,))
rows = cursor.fetchall()
columns = [desc[0] for desc in cursor.description]

if '$format' == 'json':
    data = [dict(zip(columns, row)) for row in rows]
    json.dump(data, sys.stdout, indent=2, default=str)
elif '$format' == 'csv':
    writer = csv.writer(sys.stdout)
    writer.writerow(columns)
    writer.writerows(rows)

conn.close()
"
}

# Sync costs from request logs
sync_from_logs() {
    echo "🔄 Syncing costs from request logs..."
    
    python3 -c "
import sqlite3
import os
from datetime import datetime, timedelta

DB_DIR = os.path.expanduser('~/.freellmapi')
metrics_db = os.path.join(DB_DIR, 'metrics.db')
cost_db = os.path.join(DB_DIR, 'unified_costs.db')

metrics_conn = sqlite3.connect(metrics_db)
metrics_cursor = metrics_conn.cursor()
since = (datetime.now() - timedelta(hours=24)).isoformat()
metrics_cursor.execute('''
    SELECT id, timestamp, model, provider, input_tokens, output_tokens
    FROM request_logs 
    WHERE timestamp > ?
''', (since,))
rows = metrics_cursor.fetchall()
metrics_conn.close()

cost_conn = sqlite3.connect(cost_db)
cost_cursor = cost_conn.cursor()

cost_map = {
    'gpt-4.1': (0.015, 0.06),
    'gpt-4o': (0.005, 0.015),
    'gemini-3.8-flash': (0.0001, 0.0004),
    'glm-5.3': (0.0005, 0.001),
    'glm-5.3-flash': (0.0001, 0.0003),
    'qwen3-coder-30b-a3b-instruct': (0.0002, 0.0006),
    'qwen3.8-27b': (0.0002, 0.0006),
}

synced = 0
for row in rows:
    req_id, timestamp, model, provider, in_tokens, out_tokens = row
    
    cost_cursor.execute('SELECT 1 FROM cost_entries WHERE request_id = ?', (str(req_id),))
    if cost_cursor.fetchone():
        continue
    
    if provider in ['openai', 'anthropic']:
        system = 'opencode'
    else:
        system = 'openbot'
    
    in_cost, out_cost = cost_map.get(model, (0.001, 0.003))
    input_cost = (in_tokens or 0) * in_cost / 1000
    output_cost = (out_tokens or 0) * out_cost / 1000
    total_cost = input_cost + output_cost
    
    cost_cursor.execute('''
        INSERT INTO cost_entries 
        (timestamp, system, model, provider, input_tokens, output_tokens, input_cost, output_cost, total_cost, request_id)
        VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
    ''', (timestamp, system, model, provider, in_tokens or 0, out_tokens or 0, input_cost, output_cost, total_cost, str(req_id)))
    synced += 1

cost_conn.commit()
cost_conn.close()
print(f'✅ Synced {synced} cost entries from request logs')
"
}

usage() {
    cat <<EOF
Unified Cost Tracking for FreeLLMAPI

Usage: \$0 <command> [args]

Commands:
  init                    - Initialize cost database
  record <system> <agent> <model> <provider> <input_tokens> <output_tokens> <task_type> <session_id> <request_id>  - Record cost
  summary [period]        - Show cost summary (daily|weekly|monthly|all)
  by-agent [period]       - Show cost by agent
  trend [days]            - Show cost trend
  budgets                 - Check budget alerts
  export [format] [period] - Export costs (json|csv)
  sync                    - Sync costs from request logs

Examples:
  \$0 init
  \$0 record opencode coding qwen3-coder-30b-a3b-instruct openai 1000 500 coding sess-123 req-456
  \$0 summary daily
  \$0 by-agent weekly
  \$0 trend 14
  \$0 budgets
  \$0 export csv monthly
  \$0 sync
EOF
}
case "${1:-}" in

    init) init_cost_db ;;
    summary) get_cost_summary "\${2:-daily}" ;;
    by-agent) get_cost_by_agent "\${2:-daily}" ;;
    trend) get_cost_trend "\${2:-7}" ;;
    budgets) check_budget_alerts ;;
    export) export_costs "\${2:-json}" "\${3:-monthly}" ;;
    sync) sync_from_logs ;;
    *) usage; exit 1 ;;
esac