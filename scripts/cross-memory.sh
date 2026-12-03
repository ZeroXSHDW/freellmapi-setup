#!/bin/bash
# Cross-System Memory & Context Sharing
# Shared memory layer between opencode and openbot

set -e

MEMORY_DIR=~/freellmapi-system/openbot/Shared/memory
mkdir -p "$MEMORY_DIR"/{sessions,contexts,artifacts,embeddings}

# Initialize databases
init_memory() {
    python3 <<'PYEOF'
import sqlite3
import os

db_path = os.path.expanduser('~/freellmapi-system/openbot/Shared/memory/memory.db')
conn = sqlite3.connect(db_path)
cursor = conn.cursor()

# Sessions table
cursor.execute('''
CREATE TABLE IF NOT EXISTS sessions (
    id TEXT PRIMARY KEY,
    system TEXT NOT NULL,  -- 'opencode' or 'openbot'
    agent TEXT,
    created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    updated_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    metadata TEXT  -- JSON
)
''')

# Context entries
cursor.execute('''
CREATE TABLE IF NOT EXISTS contexts (
    id TEXT PRIMARY KEY,
    session_id TEXT,
    key TEXT NOT NULL,
    value TEXT NOT NULL,  -- JSON serialized
    type TEXT,  -- 'fact', 'preference', 'decision', 'artifact', 'summary'
    tags TEXT,  -- JSON array
    created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    expires_at TIMESTAMP,
    FOREIGN KEY (session_id) REFERENCES sessions(id)
)
''')

# Artifacts (files, code, outputs)
cursor.execute('''
CREATE TABLE IF NOT EXISTS artifacts (
    id TEXT PRIMARY KEY,
    session_id TEXT,
    name TEXT NOT NULL,
    content TEXT NOT NULL,
    type TEXT,  -- 'code', 'document', 'output', 'log', 'image'
    language TEXT,
    metadata TEXT,  -- JSON
    created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    FOREIGN KEY (session_id) REFERENCES sessions(id)
)
''')

# Cross-system references
cursor.execute('''
CREATE TABLE IF NOT EXISTS cross_references (
    id TEXT PRIMARY KEY,
    opencode_session_id TEXT,
    openbot_session_id TEXT,
    relationship TEXT,  -- 'parent', 'child', 'related', 'continuation'
    created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP
)
''')

# Embeddings for semantic search
cursor.execute('''
CREATE TABLE IF NOT EXISTS embeddings (
    id TEXT PRIMARY KEY,
    context_id TEXT,
    embedding TEXT,  -- JSON array of floats
    model TEXT,
    created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    FOREIGN KEY (context_id) REFERENCES contexts(id)
)
''')

# Indexes
cursor.execute('CREATE INDEX IF NOT EXISTS idx_contexts_session ON contexts(session_id)')
cursor.execute('CREATE INDEX IF NOT EXISTS idx_contexts_key ON contexts(key)')
cursor.execute('CREATE INDEX IF NOT EXISTS idx_artifacts_session ON artifacts(session_id)')
cursor.execute('CREATE INDEX IF NOT EXISTS idx_cross_refs_oc ON cross_references(opencode_session_id)')
cursor.execute('CREATE INDEX IF NOT EXISTS idx_cross_refs_ob ON cross_references(openbot_session_id)')

conn.commit()
conn.close()
print("✅ Memory database initialized")
PYEOF
}

# Create a new session
create_session() {
    local system=$1
    local agent=$2
    local session_id="${system}_$(date +%s)_$$"
    
    python3 <<PYEOF
import sqlite3, json, os, sys
db_path = os.path.expanduser('~/freellmapi-system/openbot/Shared/memory/memory.db')
conn = sqlite3.connect(db_path)
cursor = conn.cursor()
cursor.execute('''
    INSERT INTO sessions (id, system, agent, metadata)
    VALUES (?, ?, ?, ?)
''', ('$session_id', '$system', '$agent', '{}'))
conn.commit()
conn.close()
print('$session_id')
PYEOF
}

# Store context
store_context() {
    local session_id=$1
    local key=$2
    local value=$3
    local type=${4:-"fact"}
    local tags=${5:-"[]"}
    local context_id="${session_id}_${key}_$(date +%s)"
    
    python3 <<PYEOF
import sqlite3, json, os, sys
db_path = os.path.expanduser('~/freellmapi-system/openbot/Shared/memory/memory.db')
conn = sqlite3.connect(db_path)
cursor = conn.cursor()
cursor.execute('''
    INSERT INTO contexts (id, session_id, key, value, type, tags)
    VALUES (?, ?, ?, ?, ?, ?)
''', ('$context_id', '$session_id', '$key', '$value', '$type', '$tags'))
conn.commit()
conn.close()
print('$context_id')
PYEOF
}

# Get context
get_context() {
    local session_id=$1
    local key=$2
    
    python3 <<PYEOF
import sqlite3, json, os, sys
db_path = os.path.expanduser('~/freellmapi-system/openbot/Shared/memory/memory.db')
conn = sqlite3.connect(db_path)
cursor = conn.cursor()
cursor.execute('''
    SELECT value, type, tags FROM contexts
    WHERE session_id = ? AND key = ?
    ORDER BY created_at DESC LIMIT 1
''', ('$session_id', '$key'))
row = cursor.fetchone()
conn.close()
if row:
    print(json.dumps({"value": row[0], "type": row[1], "tags": json.loads(row[2])}))
else:
    print("null")
PYEOF
}

# List contexts for session
list_contexts() {
    local session_id=$1
    
    python3 <<PYEOF
import sqlite3, json, os, sys
db_path = os.path.expanduser('~/freellmapi-system/openbot/Shared/memory/memory.db')
conn = sqlite3.connect(db_path)
cursor = conn.cursor()
cursor.execute('''
    SELECT key, value, type, tags, created_at FROM contexts
    WHERE session_id = ?
    ORDER BY created_at DESC
''', ('$session_id',))
rows = cursor.fetchall()
conn.close()
for row in rows:
    print(json.dumps({"key": row[0], "value": row[1], "type": row[2], "tags": json.loads(row[3]), "created_at": row[4]}))
PYEOF
}

# Store artifact
store_artifact() {
    local session_id=$1
    local name=$2
    local content=$3
    local type=${4:-"document"}
    local language=${5:-""}
    local artifact_id="${session_id}_${name}_$(date +%s)"
    
    python3 <<PYEOF
import sqlite3, json, os, sys
db_path = os.path.expanduser('~/freellmapi-system/openbot/Shared/memory/memory.db')
conn = sqlite3.connect(db_path)
cursor = conn.cursor()
cursor.execute('''
    INSERT INTO artifacts (id, session_id, name, content, type, language, metadata)
    VALUES (?, ?, ?, ?, ?, ?, ?)
''', ('$artifact_id', '$session_id', '$name', '$content', '$type', '$language', '{}'))
conn.commit()
conn.close()
print('$artifact_id')
PYEOF
}

# Get artifact
get_artifact() {
    local session_id=$1
    local name=$2
    
    python3 <<PYEOF
import sqlite3, json, os, sys
db_path = os.path.expanduser('~/freellmapi-system/openbot/Shared/memory/memory.db')
conn = sqlite3.connect(db_path)
cursor = conn.cursor()
cursor.execute('''
    SELECT content, type, language, metadata FROM artifacts
    WHERE session_id = ? AND name = ?
    ORDER BY created_at DESC LIMIT 1
''', ('$session_id', '$name'))
row = cursor.fetchone()
conn.close()
if row:
    print(json.dumps({"content": row[0], "type": row[1], "language": row[2], "metadata": json.loads(row[3])}))
else:
    print("null")
PYEOF
}

# Link opencode and openbot sessions
link_sessions() {
    local oc_session=$1
    local ob_session=$2
    local relationship=${3:-"related"}
    local link_id="link_$(date +%s)_$$"
    
    python3 <<PYEOF
import sqlite3, os, sys
db_path = os.path.expanduser('~/freellmapi-system/openbot/Shared/memory/memory.db')
conn = sqlite3.connect(db_path)
cursor = conn.cursor()
cursor.execute('''
    INSERT INTO cross_references (id, opencode_session_id, openbot_session_id, relationship)
    VALUES (?, ?, ?, ?)
''', ('$link_id', '$oc_session', '$ob_session', '$relationship'))
conn.commit()
conn.close()
print('$link_id')
PYEOF
}

# Get linked sessions
get_linked_sessions() {
    local session_id=$1
    local system=$2  # 'opencode' or 'openbot'
    
    python3 -c "
import sqlite3, json, os, sys
db_path = os.path.expanduser('~/freellmapi-system/openbot/Shared/memory/memory.db')
conn = sqlite3.connect(db_path)
cursor = conn.cursor()
if '$system' == 'opencode':
    cursor.execute('''
        SELECT openbot_session_id, relationship FROM cross_references
        WHERE opencode_session_id = ?
    ''', ('$session_id',))
else:
    cursor.execute('''
        SELECT opencode_session_id, relationship FROM cross_references
        WHERE openbot_session_id = ?
    ''', ('$session_id',))
rows = cursor.fetchall()
conn.close()
for row in rows:
    print(json.dumps({'session_id': row[0], 'relationship': row[1]}))
"
}

# Search contexts across all sessions
search_contexts() {
    local query=$1
    local limit=${2:-10}
    
    python3 <<PYEOF
import sqlite3, json, os, sys
db_path = os.path.expanduser('~/freellmapi-system/openbot/Shared/memory/memory.db')
conn = sqlite3.connect(db_path)
cursor = conn.cursor()
cursor.execute('''
    SELECT c.id, c.session_id, c.key, c.value, c.type, c.tags, c.created_at, s.system, s.agent
    FROM contexts c
    JOIN sessions s ON c.session_id = s.id
    WHERE c.value LIKE ? OR c.key LIKE ?
    ORDER BY c.created_at DESC LIMIT ?
''', ('%$query%', '%$query%', $limit))
rows = cursor.fetchall()
conn.close()
for row in rows:
    print(json.dumps({"id": row[0], "session_id": row[1], "key": row[2], "value": row[3], "type": row[4], "tags": json.loads(row[5]), "created_at": row[6], "system": row[7], "agent": row[8]}))
PYEOF
}

# Export session as JSON
export_session() {
    local session_id=$1
    
    python3 <<PYEOF
import sqlite3, json, os, sys
db_path = os.path.expanduser('~/freellmapi-system/openbot/Shared/memory/memory.db')
conn = sqlite3.connect(db_path)
cursor = conn.cursor()

# Get session
cursor.execute('SELECT * FROM sessions WHERE id = ?', ('$session_id',))
session = cursor.fetchone()
if not session:
    print("null")
    sys.exit(0)

# Get contexts
cursor.execute('SELECT * FROM contexts WHERE session_id = ?', ('$session_id',))
contexts = cursor.fetchall()

# Get artifacts
cursor.execute('SELECT * FROM artifacts WHERE session_id = ?', ('$session_id',))
artifacts = cursor.fetchall()

conn.close()

result = {
    "session": {
        "id": session[0], "system": session[1], "agent": session[2],
        "created_at": session[3], "updated_at": session[4], "metadata": json.loads(session[5])
    },
    "contexts": [
        {"id": c[0], "session_id": c[1], "key": c[2], "value": c[3], "type": c[4], "tags": json.loads(c[5]), "created_at": c[6], "expires_at": c[7]}
        for c in contexts
    ],
    "artifacts": [
        {"id": a[0], "session_id": a[1], "name": a[2], "content": a[3], "type": a[4], "language": a[5], "metadata": json.loads(a[6]), "created_at": a[7]}
        for a in artifacts
    ]
}
print(json.dumps(result, indent=2))
PYEOF
}

# Cleanup old sessions
cleanup() {
    local days=${1:-30}
    
    python3 <<PYEOF
import sqlite3, os, sys
from datetime import datetime, timedelta
db_path = os.path.expanduser('~/freellmapi-system/openbot/Shared/memory/memory.db')
conn = sqlite3.connect(db_path)
cursor = conn.cursor()
cutoff = (datetime.now() - timedelta(days=$days)).isoformat()

cursor.execute('DELETE FROM contexts WHERE created_at < ?', (cutoff,))
ctx_deleted = cursor.rowcount
cursor.execute('DELETE FROM artifacts WHERE created_at < ?', (cutoff,))
art_deleted = cursor.rowcount
cursor.execute('DELETE FROM sessions WHERE created_at < ?', (cutoff,))
sess_deleted = cursor.rowcount

conn.commit()
conn.close()
print(f"Deleted {sess_deleted} sessions, {ctx_deleted} contexts, {art_deleted} artifacts older than $days days")
PYEOF
}

usage() {
    cat <<EOF
Cross-System Memory & Context Sharing

Usage: $0 <command> [args]

Commands:
  init                        - Initialize memory database
  session create <system> <agent>  - Create new session
  context set <session> <key> <value> [type] [tags]  - Store context
  context get <session> <key>  - Get context
  context list <session>      - List all contexts for session
  context search <query> [limit]  - Search contexts across sessions
  artifact set <session> <name> <content> [type] [language]  - Store artifact
  artifact get <session> <name>  - Get artifact
  link <oc_session> <ob_session> [relationship]  - Link opencode and openbot sessions
  linked <session> <system>   - Get linked sessions
  export <session>            - Export session as JSON
  cleanup [days]              - Clean up old sessions (default 30 days)

Types: fact, preference, decision, artifact, summary
Systems: opencode, openbot
Relationships: parent, child, related, continuation

Examples:
  $0 init
  $0 session create openbot researcher
  $0 context set session_123 "user_preference" '{"theme": "dark"}' preference
  $0 context get session_123 "user_preference"
  $0 artifact set session_123 "api_spec" '{"openapi": "3.0"}' code json
  $0 link oc_session_123 ob_session_456 continuation
  $0 export session_123
EOF
}

case "${1:-}" in
    init) init_memory ;;
    session)
        case "${2:-}" in
            create) create_session "$3" "$4" ;;
            *) usage; exit 1 ;;
        esac
        ;;
    context)
        case "${2:-}" in
            set) store_context "$3" "$4" "$5" "$6" "$7" ;;
            get) get_context "$3" "$4" ;;
            list) list_contexts "$3" ;;
            search) search_contexts "$3" "$4" ;;
            *) usage; exit 1 ;;
        esac
        ;;
    artifact)
        case "${2:-}" in
            set) store_artifact "$3" "$4" "$5" "$6" "$7" ;;
            get) get_artifact "$3" "$4" ;;
            *) usage; exit 1 ;;
        esac
        ;;
    link) link_sessions "$2" "$3" "$4" ;;
    linked) get_linked_sessions "$2" "$3" ;;
    export) export_session "$2" ;;
    cleanup) cleanup "$2" ;;
    *) usage; exit 1 ;;
esac