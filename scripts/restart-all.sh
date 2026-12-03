#!/bin/bash
# Restart all freellmapi services

~/freellmapi-system/scripts/stop-all.sh
sleep 2
~/freellmapi-system/scripts/start-all.sh