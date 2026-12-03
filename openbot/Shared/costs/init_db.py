#!/usr/bin/env python3
import os
import sqlite3

DB_DIR = os.path.expanduser("~/.freellmapi")
COST_DB = os.path.join(DB_DIR, "unified_costs.db")

conn = sqlite3.connect(COST_DB)
cursor = conn.cursor()

cursor.execute("""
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
""")

cursor.execute("""
    CREATE TABLE IF NOT EXISTS budgets (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        name TEXT UNIQUE NOT NULL,
        period TEXT NOT NULL,
        amount REAL NOT NULL,
        alert_threshold REAL DEFAULT 0.8,
        created_at TEXT DEFAULT CURRENT_TIMESTAMP
    )
""")

cursor.execute("""
    CREATE TABLE IF NOT EXISTS budget_usage (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        budget_id INTEGER NOT NULL,
        period_start TEXT NOT NULL,
        period_end TEXT NOT NULL,
        spent REAL DEFAULT 0,
        FOREIGN KEY (budget_id) REFERENCES budgets(id)
    )
""")

cursor.execute(
    "CREATE INDEX IF NOT EXISTS idx_cost_timestamp ON cost_entries(timestamp)"
)
cursor.execute("CREATE INDEX IF NOT EXISTS idx_cost_system ON cost_entries(system)")
cursor.execute("CREATE INDEX IF NOT EXISTS idx_cost_model ON cost_entries(model)")
cursor.execute(
    "CREATE INDEX IF NOT EXISTS idx_cost_session ON cost_entries(session_id)"
)

cursor.execute("""
    INSERT OR IGNORE INTO budgets (name, period, amount, alert_threshold) VALUES
    ('daily_budget', 'daily', 10.0, 0.8),
    ('weekly_budget', 'weekly', 50.0, 0.8),
    ('monthly_budget', 'monthly', 200.0, 0.8)
""")

conn.commit()
conn.close()
print("✅ Unified cost database initialized at", COST_DB)
