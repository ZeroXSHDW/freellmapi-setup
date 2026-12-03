#!/bin/bash
# Cross-System Observability Dashboard
# Unified monitoring for opencode and openbot

set -e

DASHBOARD_DIR=~/freellmapi-system/openbot/Shared/dashboard
mkdir -p "$DASHBOARD_DIR"/{data,static,templates}

# Generate HTML dashboard
generate_dashboard() {
    local output_file="$DASHBOARD_DIR/index.html"
    
    cat > "$output_file" <<'HTML'
<!DOCTYPE html>
<html lang="en">
<head>
    <meta charset="UTF-8">
    <meta name="viewport" content="width=device-width, initial-scale=1.0">
    <title>FreeLLMAPI Unified Observability Dashboard</title>
    <script src="https://cdn.jsdelivr.net/npm/chart.js"></script>
    <style>
        * { box-sizing: border-box; margin: 0; padding: 0; }
        body { font-family: -apple-system, BlinkMacSystemFont, 'Segoe UI', Roboto, sans-serif; background: #f5f5f5; }
        .header { background: #1a1a2e; color: white; padding: 20px; display: flex; justify-content: space-between; align-items: center; }
        .header h1 { font-size: 1.5rem; }
        .status-indicators { display: flex; gap: 15px; }
        .status { padding: 5px 12px; border-radius: 20px; font-size: 0.85rem; font-weight: 500; }
        .status.healthy { background: #10b981; color: white; }
        .status.warning { background: #f59e0b; color: white; }
        .status.error { background: #ef4444; color: white; }
        .container { max-width: 1400px; margin: 0 auto; padding: 20px; }
        .grid { display: grid; grid-template-columns: repeat(auto-fit, minmax(400px, 1fr)); gap: 20px; }
        .card { background: white; border-radius: 12px; padding: 20px; box-shadow: 0 2px 8px rgba(0,0,0,0.1); }
        .card h2 { font-size: 1.1rem; margin-bottom: 16px; color: #1a1a2e; border-bottom: 2px solid #e5e7eb; padding-bottom: 8px; }
        .metric-row { display: flex; justify-content: space-between; padding: 10px 0; border-bottom: 1px solid #f3f4f6; }
        .metric-row:last-child { border-bottom: none; }
        .metric-label { color: #6b7280; }
        .metric-value { font-weight: 600; color: #1a1a2e; }
        .chart-container { height: 250px; position: relative; }
        .agent-list { list-style: none; }
        .agent-item { display: flex; justify-content: space-between; align-items: center; padding: 10px 0; border-bottom: 1px solid #f3f4f6; }
        .agent-item:last-child { border-bottom: none; }
        .agent-info { display: flex; flex-direction: column; gap: 2px; }
        .agent-name { font-weight: 500; }
        .agent-model { font-size: 0.8rem; color: #6b7280; }
        .agent-status { padding: 3px 8px; border-radius: 12px; font-size: 0.75rem; font-weight: 500; }
        .agent-status.active { background: #d1fae5; color: #065f46; }
        .agent-status.idle { background: #f3f4f6; color: #374151; }
        .tabs { display: flex; gap: 4px; margin-bottom: 20px; border-bottom: 2px solid #e5e7eb; }
        .tab { padding: 10px 20px; cursor: pointer; border-bottom: 2px solid transparent; margin-bottom: -2px; font-weight: 500; color: #6b7280; transition: all 0.2s; }
        .tab.active { color: #3b82f6; border-bottom-color: #3b82f6; }
        .tab-content { display: none; }
        .tab-content.active { display: block; }
        .refresh-btn { background: #3b82f6; color: white; border: none; padding: 8px 16px; border-radius: 6px; cursor: pointer; font-weight: 500; }
        .refresh-btn:hover { background: #2563eb; }
        .log-entry { padding: 8px 12px; background: #f9fafb; border-radius: 6px; margin-bottom: 8px; font-family: monospace; font-size: 0.8rem; border-left: 3px solid #3b82f6; }
        .log-entry.error { border-left-color: #ef4444; }
        .log-entry.warning { border-left-color: #f59e0b; }
        .cost-breakdown { display: flex; flex-direction: column; gap: 8px; }
        .cost-item { display: flex; justify-content: space-between; padding: 8px; background: #f9fafb; border-radius: 6px; }
        .loading { display: flex; justify-content: center; align-items: center; height: 200px; color: #6b7280; }
    </style>
</head>
<body>
    <div class="header">
        <h1>🔭 FreeLLMAPI Unified Observability</h1>
        <div class="status-indicators">
            <span class="status healthy" id="gateway-status">Gateway</span>
            <span class="status healthy" id="opencode-status">Opencode</span>
            <span class="status healthy" id="openbot-status">OpenBot</span>
            <span class="status healthy" id="router-status">Router</span>
            <button class="refresh-btn" onclick="loadAllData()">🔄 Refresh</button>
        </div>
    </div>

    <div class="container">
        <div class="tabs">
            <button class="tab active" onclick="showTab('overview')">Overview</button>
            <button class="tab" onclick="showTab('agents')">Agents</button>
            <button class="tab" onclick="showTab('models')">Models</button>
            <button class="tab" onclick="showTab('costs')">Costs</button>
            <button class="tab" onclick="showTab('logs')">Logs</button>
            <button class="tab" onclick="showTab('workflows')">Workflows</button>
        </div>

        <!-- Overview Tab -->
        <div class="tab-content active" id="tab-overview">
            <div class="grid">
                <div class="card">
                    <h2>📊 System Metrics</h2>
                    <div id="system-metrics">
                        <div class="metric-row"><span class="metric-label">Total Requests (24h)</span><span class="metric-value" id="total-requests">Loading...</span></div>
                        <div class="metric-row"><span class="metric-label">Success Rate</span><span class="metric-value" id="success-rate">Loading...</span></div>
                        <div class="metric-row"><span class="metric-label">Avg Latency (p50)</span><span class="metric-value" id="avg-latency">Loading...</span></div>
                        <div class="metric-row"><span class="metric-label">Error Rate</span><span class="metric-value" id="error-rate">Loading...</span></div>
                        <div class="metric-row"><span class="metric-label">Active Agents</span><span class="metric-value" id="active-agents">Loading...</span></div>
                        <div class="metric-row"><span class="metric-label">Models Available</span><span class="metric-value" id="models-available">Loading...</span></div>
                    </div>
                </div>
                <div class="card">
                    <h2>📈 Request Volume (24h)</h2>
                    <div class="chart-container"><canvas id="volume-chart"></canvas></div>
                </div>
                <div class="card">
                    <h2>⚡ Latency Distribution</h2>
                    <div class="chart-container"><canvas id="latency-chart"></canvas></div>
                </div>
                <div class="card">
                    <h2>🎯 Top Models by Usage</h2>
                    <div class="chart-container"><canvas id="model-usage-chart"></canvas></div>
                </div>
            </div>
        </div>

        <!-- Agents Tab -->
        <div class="tab-content" id="tab-agents">
            <div class="grid">
                <div class="card">
                    <h2>🤖 Opencode Agents</h2>
                    <ul class="agent-list" id="opencode-agents">
                        <li class="loading">Loading...</li>
                    </ul>
                </div>
                <div class="card">
                    <h2>🤖 OpenBot Agents</h2>
                    <ul class="agent-list" id="openbot-agents">
                        <li class="loading">Loading...</li>
                    </ul>
                </div>
                <div class="card">
                    <h2>🔄 Hybrid Workflows</h2>
                    <ul class="agent-list" id="hybrid-workflows">
                        <li class="loading">Loading...</li>
                    </ul>
                </div>
            </div>
        </div>

        <!-- Models Tab -->
        <div class="tab-content" id="tab-models">
            <div class="grid">
                <div class="card">
                    <h2>📋 Model Registry</h2>
                    <div id="model-registry">
                        <div class="loading">Loading models...</div>
                    </div>
                </div>
                <div class="card">
                    <h2>🎯 Routing Decisions</h2>
                    <div id="routing-decisions">
                        <div class="loading">Loading...</div>
                    </div>
                </div>
            </div>
        </div>

        <!-- Costs Tab -->
        <div class="tab-content" id="tab-costs">
            <div class="grid">
                <div class="card">
                    <h2>💰 Cost Summary</h2>
                    <div id="cost-summary">
                        <div class="metric-row"><span class="metric-label">Total (24h)</span><span class="metric-value" id="cost-24h">Loading...</span></div>
                        <div class="metric-row"><span class="metric-label">Total (7d)</span><span class="metric-value" id="cost-7d">Loading...</span></div>
                        <div class="metric-row"><span class="metric-label">Total (30d)</span><span class="metric-value" id="cost-30d">Loading...</span></div>
                        <div class="metric-row"><span class="metric-label">Daily Budget</span><span class="metric-value" id="daily-budget">Loading...</span></div>
                        <div class="metric-row"><span class="metric-label">Budget Used</span><span class="metric-value" id="budget-used">Loading...</span></div>
                    </div>
                </div>
                <div class="card">
                    <h2>📊 Cost by Model</h2>
                    <div class="chart-container"><canvas id="cost-model-chart"></canvas></div>
                </div>
                <div class="card">
                    <h2>📈 Cost Trend (7d)</h2>
                    <div class="chart-container"><canvas id="cost-trend-chart"></canvas></div>
                </div>
            </div>
        </div>

        <!-- Logs Tab -->
        <div class="tab-content" id="tab-logs">
            <div class="card">
                <h2>📝 Recent Logs</h2>
                <div style="display: flex; gap: 10px; margin-bottom: 15px;">
                    <select id="log-filter-system">
                        <option value="all">All Systems</option>
                        <option value="opencode">Opencode</option>
                        <option value="openbot">OpenBot</option>
                        <option value="gateway">Gateway</option>
                        <option value="router">Router</option>
                    </select>
                    <select id="log-filter-level">
                        <option value="all">All Levels</option>
                        <option value="error">Error</option>
                        <option value="warning">Warning</option>
                        <option value="info">Info</option>
                    </select>
                    <input type="text" id="log-search" placeholder="Search..." style="flex: 1; padding: 8px 12px; border: 1px solid #d1d5db; border-radius: 6px;">
                </div>
                <div id="log-entries" style="max-height: 500px; overflow-y: auto;">
                    <div class="loading">Loading logs...</div>
                </div>
            </div>
        </div>

        <!-- Workflows Tab -->
        <div class="tab-content" id="tab-workflows">
            <div class="grid">
                <div class="card">
                    <h2>🔄 Active Workflows</h2>
                    <ul class="agent-list" id="active-workflows">
                        <li class="loading">Loading...</li>
                    </ul>
                </div>
                <div class="card">
                    <h2>📋 Workflow History</h2>
                    <ul class="agent-list" id="workflow-history">
                        <li class="loading">Loading...</li>
                    </ul>
                </div>
            </div>
        </div>
    </div>

    <script>
        let charts = {};

        async function fetchAPI(endpoint) {
            try {
                const response = await fetch(`/api${endpoint}`);
                if (!response.ok) throw new Error(`HTTP ${response.status}`);
                return await response.json();
            } catch (e) {
                console.error(`API error for ${endpoint}:`, e);
                return null;
            }
        }

        function showTab(tabName) {
            document.querySelectorAll('.tab').forEach(t => t.classList.remove('active'));
            document.querySelectorAll('.tab-content').forEach(c => c.classList.remove('active'));
            document.querySelector(`.tab[onclick="showTab('${tabName}')"]`).classList.add('active');
            document.getElementById(`tab-${tabName}`).classList.add('active');
        }

        async function loadSystemMetrics() {
            const data = await fetchAPI('/metrics/system');
            if (data) {
                document.getElementById('total-requests').textContent = data.total_requests?.toLocaleString() || 'N/A';
                document.getElementById('success-rate').textContent = data.success_rate ? `${data.success_rate.toFixed(2)}%` : 'N/A';
                document.getElementById('avg-latency').textContent = data.avg_latency ? `${data.avg_latency.toFixed(0)}ms` : 'N/A';
                document.getElementById('error-rate').textContent = data.error_rate ? `${data.error_rate.toFixed(2)}%` : 'N/A';
                document.getElementById('active-agents').textContent = data.active_agents || 'N/A';
                document.getElementById('models-available').textContent = data.models_available || 'N/A';
            }
        }

        async function loadCharts() {
            const volumeData = await fetchAPI('/metrics/volume');
            if (volumeData && volumeData.labels) {
                createChart('volume-chart', 'line', {
                    labels: volumeData.labels,
                    datasets: [{
                        label: 'Requests/hour',
                        data: volumeData.data,
                        borderColor: '#3b82f6',
                        backgroundColor: 'rgba(59, 130, 246, 0.1)',
                        fill: true,
                        tension: 0.4
                    }]
                });
            }

            const latencyData = await fetchAPI('/metrics/latency');
            if (latencyData && latencyData.buckets) {
                createChart('latency-chart', 'bar', {
                    labels: latencyData.buckets,
                    datasets: [{
                        label: 'Request count',
                        data: latencyData.counts,
                        backgroundColor: 'rgba(59, 130, 246, 0.7)',
                        borderColor: '#3b82f6',
                        borderWidth: 1
                    }]
                });
            }

            const modelData = await fetchAPI('/metrics/model-usage');
            if (modelData && modelData.models) {
                createChart('model-usage-chart', 'doughnut', {
                    labels: modelData.models,
                    datasets: [{
                        data: modelData.counts,
                        backgroundColor: [
                            '#3b82f6', '#10b981', '#f59e0b', '#ef4444', '#8b5cf6',
                            '#ec4899', '#06b6d4', '#84cc16', '#f97316', '#6366f1'
                        ]
                    }]
                });
            }

            const costModelData = await fetchAPI('/metrics/cost-by-model');
            if (costModelData && costModelData.models) {
                createChart('cost-model-chart', 'bar', {
                    labels: costModelData.models,
                    datasets: [{
                        label: 'Cost ($)',
                        data: costModelData.costs,
                        backgroundColor: 'rgba(16, 185, 129, 0.7)',
                        borderColor: '#10b981',
                        borderWidth: 1
                    }]
                });
            }

            const costTrendData = await fetchAPI('/metrics/cost-trend');
            if (costTrendData && costTrendData.labels) {
                createChart('cost-trend-chart', 'line', {
                    labels: costTrendData.labels,
                    datasets: [{
                        label: 'Daily Cost ($)',
                        data: costTrendData.data,
                        borderColor: '#10b981',
                        backgroundColor: 'rgba(16, 185, 129, 0.1)',
                        fill: true,
                        tension: 0.4
                    }]
                });
            }
        }

        function createChart(canvasId, type, data) {
            const ctx = document.getElementById(canvasId);
            if (!ctx) return;
            if (charts[canvasId]) charts[canvasId].destroy();
            charts[canvasId] = new Chart(ctx, {
                type: type,
                data: data,
                options: {
                    responsive: true,
                    maintainAspectRatio: false,
                    plugins: { legend: { position: 'bottom', labels: { usePointStyle: true } } },
                    scales: type !== 'doughnut' ? { y: { beginAtZero: true } } : {}
                }
            });
        }

        async function loadAgents() {
            const [ocAgents, obAgents, hwWorkflows] = await Promise.all([
                fetchAPI('/agents/opencode'),
                fetchAPI('/agents/openbot'),
                fetchAPI('/workflows/hybrid')
            ]);

            renderAgentList('opencode-agents', ocAgents, 'opencode');
            renderAgentList('openbot-agents', obAgents, 'openbot');
            renderWorkflowList('hybrid-workflows', hwWorkflows);
        }

        function renderAgentList(elementId, agents, system) {
            const container = document.getElementById(elementId);
            if (!agents || agents.length === 0) {
                container.innerHTML = '<li style="color: #6b7280;">No agents found</li>';
                return;
            }
            container.innerHTML = agents.map(a => `
                <li class="agent-item">
                    <div class="agent-info">
                        <span class="agent-name">${a.name}</span>
                        <span class="agent-model">${a.model} · ${a.type}</span>
                    </div>
                    <span class="agent-status ${a.status === 'active' ? 'active' : 'idle'}">${a.status || 'idle'}</span>
                </li>
            `).join('');
        }

        function renderWorkflowList(elementId, workflows) {
            const container = document.getElementById(elementId);
            if (!workflows || workflows.length === 0) {
                container.innerHTML = '<li style="color: #6b7280;">No workflows found</li>';
                return;
            }
            container.innerHTML = workflows.map(w => `
                <li class="agent-item">
                    <div class="agent-info">
                        <span class="agent-name">${w.name}</span>
                        <span class="agent-model">${w.type} · ${w.steps} steps</span>
                    </div>
                    <span class="agent-status ${w.status === 'running' ? 'active' : 'idle'}">${w.status || 'completed'}</span>
                </li>
            `).join('');
        }

        async function loadModels() {
            const [registry, routing] = await Promise.all([
                fetchAPI('/models/registry'),
                fetchAPI('/models/routing')
            ]);
            renderModelRegistry(registry);
            renderRoutingDecisions(routing);
        }

        function renderModelRegistry(models) {
            const container = document.getElementById('model-registry');
            if (!models || models.length === 0) {
                container.innerHTML = '<div style="color: #6b7280;">No models found</div>';
                return;
            }
            container.innerHTML = `
                <table style="width: 100%; border-collapse: collapse; font-size: 0.85rem;">
                    <thead>
                        <tr style="text-align: left; border-bottom: 2px solid #e5e7eb;">
                            <th style="padding: 8px;">Model</th>
                            <th style="padding: 8px;">Tools</th>
                            <th style="padding: 8px;">Vision</th>
                            <th style="padding: 8px;">Context</th>
                            <th style="padding: 8px;">Status</th>
                        </tr>
                    </thead>
                    <tbody>
                        ${models.map(m => `
                            <tr style="border-bottom: 1px solid #f3f4f6;">
                                <td style="padding: 8px; font-family: monospace;">${m.id}</td>
                                <td style="padding: 8px;">${m.tools ? '✅' : '❌'}</td>
                                <td style="padding: 8px;">${m.vision ? '✅' : '❌'}</td>
                                <td style="padding: 8px;">${(m.context/1000).toFixed(0)}k</td>
                                <td style="padding: 8px;"><span class="status ${m.available ? 'healthy' : 'error'}">${m.available ? 'Available' : 'Unavailable'}</span></td>
                            </tr>
                        `).join('')}
                    </tbody>
                </table>
            `;
        }

        function renderRoutingDecisions(decisions) {
            const container = document.getElementById('routing-decisions');
            if (!decisions || decisions.length === 0) {
                container.innerHTML = '<div style="color: #6b7280;">No routing data</div>';
                return;
            }
            container.innerHTML = `
                <table style="width: 100%; border-collapse: collapse; font-size: 0.85rem;">
                    <thead>
                        <tr style="text-align: left; border-bottom: 2px solid #e5e7eb;">
                            <th style="padding: 8px;">Task Type</th>
                            <th style="padding: 8px;">Selected Model</th>
                            <th style="padding: 8px;">Reason</th>
                            <th style="padding: 8px;">Score</th>
                        </tr>
                    </thead>
                    <tbody>
                        ${decisions.map(d => `
                            <tr style="border-bottom: 1px solid #f3f4f6;">
                                <td style="padding: 8px;">${d.task_type}</td>
                                <td style="padding: 8px; font-family: monospace;">${d.model}</td>
                                <td style="padding: 8px;">${d.reason}</td>
                                <td style="padding: 8px;">${d.score}</td>
                            </tr>
                        `).join('')}
                    </tbody>
                </table>
            `;
        }

        async function loadCosts() {
            const [summary, trend] = await Promise.all([
                fetchAPI('/costs/summary'),
                fetchAPI('/costs/trend')
            ]);
            if (summary) {
                document.getElementById('cost-24h').textContent = `$${summary.cost_24h?.toFixed(4) || '0.0000'}`;
                document.getElementById('cost-7d').textContent = `$${summary.cost_7d?.toFixed(4) || '0.0000'}`;
                document.getElementById('cost-30d').textContent = `$${summary.cost_30d?.toFixed(4) || '0.0000'}`;
                document.getElementById('daily-budget').textContent = `$${summary.daily_budget?.toFixed(2) || '0.00'}`;
                document.getElementById('budget-used').textContent = summary.budget_used ? `${summary.budget_used.toFixed(1)}%` : 'N/A';
            }
        }

        async function loadLogs() {
            const system = document.getElementById('log-filter-system').value;
            const level = document.getElementById('log-filter-level').value;
            const search = document.getElementById('log-search').value;
            
            let endpoint = `/logs?limit=100`;
            if (system !== 'all') endpoint += `&system=${system}`;
            if (level !== 'all') endpoint += `&level=${level}`;
            if (search) endpoint += `&search=${encodeURIComponent(search)}`;
            
            const logs = await fetchAPI(endpoint);
            const container = document.getElementById('log-entries');
            
            if (!logs || logs.length === 0) {
                container.innerHTML = '<div style="color: #6b7280; text-align: center; padding: 40px;">No logs found</div>';
                return;
            }
            
            container.innerHTML = logs.map(log => `
                <div class="log-entry ${log.level || ''}">
                    <strong>[${log.timestamp}]</strong> <span style="color: #6b7280;">${log.system}</span> 
                    <span style="background: #e5e7eb; padding: 2px 6px; border-radius: 4px; margin: 0 8px;">${log.level || 'INFO'}</span>
                    ${log.message}
                </div>
            `).join('');
        }

        async function loadWorkflows() {
            const [active, history] = await Promise.all([
                fetchAPI('/workflows/active'),
                fetchAPI('/workflows/history')
            ]);
            renderWorkflowList('active-workflows', active);
            renderWorkflowList('workflow-history', history);
        }

        async function loadAllData() {
            await Promise.all([
                loadSystemMetrics(),
                loadCharts(),
                loadAgents(),
                loadModels(),
                loadCosts(),
                loadLogs(),
                loadWorkflows()
            ]);
        }

        // Event listeners
        document.getElementById('log-filter-system').addEventListener('change', loadLogs);
        document.getElementById('log-filter-level').addEventListener('change', loadLogs);
        document.getElementById('log-search').addEventListener('input', debounce(loadLogs, 300));

        function debounce(fn, delay) {
            let timeoutId;
            return (...args) => {
                clearTimeout(timeoutId);
                timeoutId = setTimeout(() => fn(...args), delay);
            };
        }

        // Initial load
        loadAllData();

        // Auto-refresh every 30 seconds
        setInterval(loadAllData, 30000);
    </script>
</body>
</html>
HTML

    echo "✅ Dashboard generated: $output_file"
}

# API server for dashboard data
start_api_server() {
    local port=${1:-9092}
    
    cat > "$DASHBOARD_DIR/api_server.py" <<'PYEOF'
#!/usr/bin/env python3
import http.server
import json
import sqlite3
import os
import subprocess
import time
from datetime import datetime, timedelta
from urllib.parse import urlparse, parse_qs

DASHBOARD_DIR = os.path.expanduser('~/freellmapi-system/openbot/Shared/dashboard')
DB_DIR = os.path.expanduser('~/.freellmapi')

class DashboardAPI(http.server.BaseHTTPRequestHandler):
    def do_GET(self):
        parsed = urlparse(self.path)
        path = parsed.path
        query = parse_qs(parsed.query)
        
        self.send_response(200)
        self.send_header('Content-Type', 'application/json')
        self.send_header('Access-Control-Allow-Origin', '*')
        self.end_headers()
        
        try:
            if path == '/api/metrics/system':
                self.wfile.write(json.dumps(self.get_system_metrics()).encode())
            elif path == '/api/metrics/volume':
                self.wfile.write(json.dumps(self.get_volume_metrics()).encode())
            elif path == '/api/metrics/latency':
                self.wfile.write(json.dumps(self.get_latency_metrics()).encode())
            elif path == '/api/metrics/model-usage':
                self.wfile.write(json.dumps(self.get_model_usage()).encode())
            elif path == '/api/metrics/cost-by-model':
                self.wfile.write(json.dumps(self.get_cost_by_model()).encode())
            elif path == '/api/metrics/cost-trend':
                self.wfile.write(json.dumps(self.get_cost_trend()).encode())
            elif path == '/api/agents/opencode':
                self.wfile.write(json.dumps(self.get_opencode_agents()).encode())
            elif path == '/api/agents/openbot':
                self.wfile.write(json.dumps(self.get_openbot_agents()).encode())
            elif path == '/api/workflows/hybrid':
                self.wfile.write(json.dumps(self.get_hybrid_workflows()).encode())
            elif path == '/api/models/registry':
                self.wfile.write(json.dumps(self.get_model_registry()).encode())
            elif path == '/api/models/routing':
                self.wfile.write(json.dumps(self.get_routing_decisions()).encode())
            elif path == '/api/costs/summary':
                self.wfile.write(json.dumps(self.get_cost_summary()).encode())
            elif path == '/api/costs/trend':
                self.wfile.write(json.dumps(self.get_cost_trend()).encode())
            elif path == '/api/logs':
                self.wfile.write(json.dumps(self.get_logs(query)).encode())
            elif path == '/api/workflows/active':
                self.wfile.write(json.dumps(self.get_active_workflows()).encode())
            elif path == '/api/workflows/history':
                self.wfile.write(json.dumps(self.get_workflow_history()).encode())
            else:
                self.send_response(404)
                self.wfile.write(json.dumps({'error': 'Not found'}).encode())
        except Exception as e:
            self.send_response(500)
            self.wfile.write(json.dumps({'error': str(e)}).encode())

    def get_system_metrics(self):
        try:
            conn = sqlite3.connect(os.path.join(DB_DIR, 'metrics.db'))
            cursor = conn.cursor()
            
            # Last 24 hours - use correct table name
            since = (datetime.now() - timedelta(hours=24)).isoformat()
            cursor.execute('SELECT COUNT(*) FROM request_logs WHERE timestamp > ?', (since,))
            total = cursor.fetchone()[0]
            
            # Status column has 'success', 'error', 'rate_limit' - not error column
            cursor.execute('SELECT COUNT(*) FROM request_logs WHERE timestamp > ? AND status = "success"', (since,))
            success = cursor.fetchone()[0]
            
            cursor.execute('SELECT AVG(latency_ms) FROM request_logs WHERE timestamp > ? AND latency_ms IS NOT NULL', (since,))
            avg_lat = cursor.fetchone()[0] or 0
            
            conn.close()
            
            # Models available
            try:
                import requests
                resp = requests.get('http://localhost:3001/v1/models', 
                    headers={'Authorization': 'Bearer freellmapi-d515b375e095973ed2fc259150d6858c7dccff944b5774d0'}, timeout=2)
                models = len(resp.json().get('data', []))
            except:
                models = 0
            
            return {
                'total_requests': total,
                'success_rate': (success/total*100) if total > 0 else 0,
                'avg_latency': avg_lat,
                'error_rate': ((total-success)/total*100) if total > 0 else 0,
                'active_agents': 5,
                'models_available': models
            }
        except Exception as e:
            return {'total_requests': 0, 'success_rate': 0, 'avg_latency': 0, 'error_rate': 0, 'active_agents': 0, 'models_available': 0}

    def get_volume_metrics(self):
        try:
            conn = sqlite3.connect(os.path.join(DB_DIR, 'metrics.db'))
            cursor = conn.cursor()
            
            labels = []
            data = []
            for i in range(23, -1, -1):
                hour_start = (datetime.now() - timedelta(hours=i)).replace(minute=0, second=0, microsecond=0)
                hour_end = hour_start + timedelta(hours=1)
                labels.append(hour_start.strftime('%H:00'))
                cursor.execute('SELECT COUNT(*) FROM request_logs WHERE timestamp >= ? AND timestamp < ?', 
                    (hour_start.isoformat(), hour_end.isoformat()))
                data.append(cursor.fetchone()[0])
            
            conn.close()
            return {'labels': labels, 'data': data}
        except:
            return {'labels': [], 'data': []}

    def get_latency_metrics(self):
        try:
            conn = sqlite3.connect(os.path.join(DB_DIR, 'metrics.db'))
            cursor = conn.cursor()
            since = (datetime.now() - timedelta(hours=24)).isoformat()
            cursor.execute('SELECT latency_ms FROM request_logs WHERE timestamp > ? AND latency_ms IS NOT NULL', (since,))
            latencies = [r[0] for r in cursor.fetchall()]
            conn.close()
            
            if not latencies:
                return {'buckets': [], 'counts': []}
            
            # Create buckets
            max_lat = max(latencies)
            buckets = []
            counts = []
            step = max(1, max_lat // 10)
            for i in range(0, max_lat + step, step):
                buckets.append(f'{i}-{i+step}ms')
                counts.append(sum(1 for l in latencies if i <= l < i+step))
            
            return {'buckets': buckets, 'counts': counts}
        except:
            return {'buckets': [], 'counts': []}

    def get_model_usage(self):
        try:
            conn = sqlite3.connect(os.path.join(DB_DIR, 'metrics.db'))
            cursor = conn.cursor()
            since = (datetime.now() - timedelta(hours=24)).isoformat()
            cursor.execute('''
                SELECT model, COUNT(*) as cnt FROM request_logs 
                WHERE timestamp > ? AND model IS NOT NULL
                GROUP BY model ORDER BY cnt DESC LIMIT 10
            ''', (since,))
            rows = cursor.fetchall()
            conn.close()
            return {'models': [r[0] for r in rows], 'counts': [r[1] for r in rows]}
        except:
            return {'models': [], 'counts': []}

    def get_cost_by_model(self):
        try:
            # Calculate cost from request_logs using token counts
            conn = sqlite3.connect(os.path.join(DB_DIR, 'metrics.db'))
            cursor = conn.cursor()
            since = (datetime.now() - timedelta(hours=24)).isoformat()
            cursor.execute('''
                SELECT model, SUM(input_tokens + output_tokens) as total_tokens FROM request_logs 
                WHERE timestamp > ? AND model IS NOT NULL
                GROUP BY model ORDER BY total_tokens DESC LIMIT 10
            ''', (since,))
            rows = cursor.fetchall()
            conn.close()
            
            # Rough cost estimate: $0.001 per 1k tokens (average across models)
            models = [r[0] for r in rows]
            costs = [(r[1] / 1000) * 0.001 for r in rows]
            return {'models': models, 'costs': costs}
        except:
            return {'models': [], 'costs': []}

    def get_cost_trend(self):
        try:
            conn = sqlite3.connect(os.path.join(DB_DIR, 'metrics.db'))
            cursor = conn.cursor()
            labels = []
            data = []
            for i in range(6, -1, -1):
                day = (datetime.now() - timedelta(days=i)).date()
                labels.append(day.strftime('%m/%d'))
                day_start = day.isoformat()
                day_end = (day + timedelta(days=1)).isoformat()
                cursor.execute('''
                    SELECT SUM(input_tokens + output_tokens) FROM request_logs 
                    WHERE timestamp >= ? AND timestamp < ?
                ''', (day_start, day_end))
                tokens = cursor.fetchone()[0] or 0
                cost = (tokens / 1000) * 0.001
                data.append(cost)
            conn.close()
            return {'labels': labels, 'data': data}
        except:
            return {'labels': [], 'data': []}

    def get_cost_summary(self):
        try:
            conn = sqlite3.connect(os.path.join(DB_DIR, 'metrics.db'))
            cursor = conn.cursor()
            
            now = datetime.now()
            day_ago = (now - timedelta(days=1)).isoformat()
            week_ago = (now - timedelta(days=7)).isoformat()
            month_ago = (now - timedelta(days=30)).isoformat()
            
            cursor.execute('SELECT SUM(input_tokens + output_tokens) FROM request_logs WHERE timestamp > ?', (day_ago,))
            tokens_24h = cursor.fetchone()[0] or 0
            cost_24h = (tokens_24h / 1000) * 0.001
            
            cursor.execute('SELECT SUM(input_tokens + output_tokens) FROM request_logs WHERE timestamp > ?', (week_ago,))
            tokens_7d = cursor.fetchone()[0] or 0
            cost_7d = (tokens_7d / 1000) * 0.001
            
            cursor.execute('SELECT SUM(input_tokens + output_tokens) FROM request_logs WHERE timestamp > ?', (month_ago,))
            tokens_30d = cursor.fetchone()[0] or 0
            cost_30d = (tokens_30d / 1000) * 0.001
            
            conn.close()
            
            daily_budget = 10.0  # Default
            return {
                'cost_24h': cost_24h,
                'cost_7d': cost_7d,
                'cost_30d': cost_30d,
                'daily_budget': daily_budget,
                'budget_used': (cost_24h / daily_budget * 100) if daily_budget > 0 else 0
            }
        except:
            return {'cost_24h': 0, 'cost_7d': 0, 'cost_30d': 0, 'daily_budget': 10, 'budget_used': 0}

    def get_opencode_agents(self):
        try:
            import json
            with open(os.path.expanduser('~/.config/opencode/opencode.json')) as f:
                config = json.load(f)
            agents = []
            for name, cfg in config.get('agents', {}).items():
                agents.append({
                    'name': name,
                    'model': cfg.get('model', 'unknown'),
                    'type': 'opencode',
                    'status': 'idle'
                })
            return agents
        except:
            return []

    def get_openbot_agents(self):
        try:
            import json
            agents_dir = os.path.expanduser('~/freellmapi-system/openbot/Agents')
            agents = []
            for f in os.listdir(agents_dir):
                if f.endswith('.json'):
                    with open(os.path.join(agents_dir, f)) as fp:
                        data = json.load(fp)
                    agents.append({
                        'name': data.get('name', f[:-5]),
                        'model': data.get('model', 'unknown'),
                        'type': 'openbot',
                        'status': 'idle'
                    })
            return agents
        except:
            return []

    def get_hybrid_workflows(self):
        try:
            bridge_dir = os.path.expanduser('~/freellmapi-system/openbot/Shared/bridge/workflows')
            workflows = []
            for f in os.listdir(bridge_dir):
                if f.endswith('.yaml') or f.endswith('.json'):
                    workflows.append({
                        'name': f[:-5] if f.endswith('.yaml') else f[:-5],
                        'type': 'hybrid',
                        'steps': 5,
                        'status': 'idle'
                    })
            return workflows
        except:
            return []

    def get_model_registry(self):
        try:
            caps_file = os.path.join(DASHBOARD_DIR, 'config/model-capabilities.json')
            with open(caps_file) as f:
                caps = json.load(f)
            models = []
            for mid, data in caps.items():
                models.append({
                    'id': mid,
                    'tools': data.get('supports_tools', False),
                    'vision': data.get('supports_vision', False),
                    'context': data.get('context_limit', 0),
                    'available': True
                })
            return models
        except:
            return []

    def get_routing_decisions(self):
        # This would come from router logs
        return [
            {'task_type': 'coding', 'model': 'qwen3-coder-30b-a3b-instruct', 'reason': 'Best for coding tasks', 'score': 170},
            {'task_type': 'reasoning', 'model': 'glm-5.3', 'reason': 'Best for complex reasoning', 'score': 140},
            {'task_type': 'fast', 'model': 'glm-5.3-flash', 'reason': 'Optimized for speed', 'score': 100},
            {'task_type': 'vision', 'model': 'gemini-3.8-flash', 'reason': 'Best vision capabilities', 'score': 120},
        ]

    def get_logs(self, query):
        try:
            limit = int(query.get('limit', [100])[0])
            system = query.get('system', ['all'])[0]
            level = query.get('level', ['all'])[0]
            search = query.get('search', [''])[0]
            
            # Read from log files
            log_dir = os.path.join(DASHBOARD_DIR, '../logs')
            logs = []
            
            for log_file in ['opencode.log', 'openbot.log', 'gateway.log', 'router.log']:
                log_path = os.path.join(log_dir, log_file)
                if os.path.exists(log_path):
                    with open(log_path) as f:
                        for line in f:
                            if system != 'all' and system not in line:
                                continue
                            if level != 'all' and level.upper() not in line:
                                continue
                            if search and search.lower() not in line.lower():
                                continue
                            logs.append({
                                'timestamp': datetime.now().strftime('%H:%M:%S'),
                                'system': log_file.replace('.log', ''),
                                'level': 'ERROR' if 'ERROR' in line else 'WARN' if 'WARN' in line else 'INFO',
                                'message': line.strip()[:200]
                            })
            
            return logs[-limit:]
        except:
            return []

    def get_active_workflows(self):
        return []

    def get_workflow_history(self):
        try:
            checkpoint_dir = os.path.expanduser('~/.freellmapi/workflow_checkpoints')
            workflows = []
            for f in sorted(os.listdir(checkpoint_dir), reverse=True)[:20]:
                if f.endswith('_final.json'):
                    with open(os.path.join(checkpoint_dir, f)) as fp:
                        data = json.load(fp)
                    workflows.append({
                        'name': data.get('workflow', 'unknown'),
                        'type': 'workflow',
                        'steps': len(data.get('step_results', {})),
                        'status': 'completed',
                        'duration': f"{data.get('duration', 0):.1f}s",
                        'completed': data.get('completed_at', '')
                    })
            return workflows
        except:
            return []

if __name__ == '__main__':
    port = 9092
    server = http.server.HTTPServer(('', port), DashboardAPI)
    print(f"Dashboard API server running on port {port}")
    server.serve_forever()
PYEOF

    python3 "$DASHBOARD_DIR/api_server.py" &
    echo "✅ Dashboard API server started on port 9092"
}

# Start full dashboard (static + API)
start_dashboard() {
    local port=${1:-8082}
    
    # Generate static dashboard
    generate_dashboard
    
    # Start API server
    start_api_server
    
    # Start static file server
    cd "$DASHBOARD_DIR"
    python3 -m http.server "$port" &
    
    echo "✅ Dashboard running at http://localhost:$port"
    echo "✅ API running at http://localhost:9092"
}

usage() {
    cat <<EOF
Cross-System Observability Dashboard

Usage: $0 <command> [args]

Commands:
  generate              - Generate static dashboard HTML
  api [port]            - Start API server (default 9092)
  serve [port]          - Start full dashboard (default 8082)

Examples:
  $0 generate
  $0 api 9092
  $0 serve 8082
EOF
}

case "${1:-}" in
    generate) generate_dashboard ;;
    api) start_api_server "${2:-9092}" ;;
    serve) start_dashboard "${2:-8082}" ;;
    *) usage; exit 1 ;;
esac