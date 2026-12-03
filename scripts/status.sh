#!/bin/bash
# System status dashboard for freellmapi

echo "═══════════════════════════════════════════════════════════════"
echo "           FreeLLMAPI System Status Dashboard"
echo "═══════════════════════════════════════════════════════════════"
echo ""

# Launch agents
echo "📦 Launch Agents:"
for plist in ~/freellmapi-system/launch-agents/com.freellmapi*.plist; do
    name=$(basename "$plist" .plist)
    if launchctl list | grep -q "$name"; then
        echo "  ✅ $name"
    else
        echo "  ❌ $name (not loaded)"
    fi
done
echo ""

# Gateway
echo "🌐 Gateway (port 3001):"
if curl -sf http://127.0.0.1:3001/health >/dev/null 2>&1; then
    echo "  ✅ Running"
    models=$(curl -sf http://127.0.0.1:3001/v1/models | python3 -c "import sys,json; d=json.load(sys.stdin); print(len(d.get('data',[])))" 2>/dev/null || echo "?")
    echo "  📊 Models: $models"
else
    echo "  ❌ Not responding"
fi
echo ""

# Metrics
echo "📈 Metrics (port 9090):"
if curl -sf http://127.0.0.1:9090/metrics >/dev/null 2>&1; then
    echo "  ✅ Running"
else
    echo "  ❌ Not responding"
fi
echo ""

# Health
echo "🏥 Health (port 8080):"
if curl -sf http://127.0.0.1:8080/health >/dev/null 2>&1; then
    echo "  ✅ Running"
else
    echo "  ❌ Not responding"
fi
echo ""

# CLI tools
echo "🔧 CLI Tools:"
count=$(ls ~/freellmapi-system/bin/freellmapi-* 2>/dev/null | wc -l)
echo "  📦 $count tools installed"
echo ""

# Databases
echo "💾 Databases:"
for db in ~/.freellmapi/*.db; do
    if [[ -f "$db" ]]; then
        size=$(du -h "$db" | cut -f1)
        echo "  📄 $(basename "$db") ($size)"
    fi
done
echo ""

# Backups
echo "💿 Backups:"
backup_count=$(ls ~/freellmapi/backups/freeapi.db.* 2>/dev/null | wc -l)
latest=$(ls -t ~/freellmapi/backups/freeapi.db.* 2>/dev/null | head -1)
if [[ -n "$latest" ]]; then
    echo "  📦 $backup_count backups (latest: $(basename "$latest"))"
else
    echo "  ❌ No backups found"
fi
echo ""

# Opencode
echo "🤖 Opencode:"
if [[ -f ~/.config/opencode/opencode.json ]]; then
    provider=$(cat ~/.config/opencode/opencode.json | python3 -c "import sys,json; d=json.load(sys.stdin); print('freellmapi' if 'freellmapi' in d.get('provider',{}) else 'not configured')" 2>/dev/null)
    echo "  Provider: $provider"
    agents=$(cat ~/.config/opencode/opencode.json | python3 -c "import sys,json; d=json.load(sys.stdin); print(len(d.get('agents',{})))" 2>/dev/null)
    echo "  Agents: $agents"
else
    echo "  ❌ Config not found"
fi
echo ""

# OpenBot
echo "🤖 OpenBot:"
if [[ -d ~/freellmapi-system/openbot/Shared ]]; then
    shared=$(ls ~/freellmapi-system/openbot/Shared/ 2>/dev/null | wc -l)
    echo "  Shared files: $shared"
else
    echo "  ❌ Not initialized"
fi
echo ""

# Logs
echo "📝 Recent Logs (last 5 lines):"
for log in ~/freellmapi/freellmapi.log ~/freellmapi/freellmapi-error.log ~/freellmapi/alert.log ~/freellmapi/warm.log; do
    if [[ -f "$log" && -s "$log" ]]; then
        echo "  --- $(basename "$log") ---"
        tail -3 "$log" | sed 's/^/  /'
    fi
done

echo ""
echo "═══════════════════════════════════════════════════════════════"
echo "  System folder: ~/freellmapi-system/"
echo "  Manifest: ~/freellmapi-system/MANIFEST.md"
echo "  Scripts: ~/freellmapi-system/scripts/"
echo "═══════════════════════════════════════════════════════════════"