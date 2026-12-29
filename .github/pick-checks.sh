#!/usr/bin/env bash
# Reads changed file names and prints which checks must run. Used by workflows/checks.yml.
set -euo pipefail
files=$(cat)
pick() { if grep -qE "^($2)" <<<"$files"; then echo "$1=true"; else echo "$1=false"; fi; }
# A change to the checks themselves runs all of them.
ci='\.github/'
pick ios "$ci|apps/ios/"
pick mcp "$ci|mcp/|server/src/"
pick server "$ci|server/|mcp/src/crypto\.js$"
pick web "$ci|apps/web/"
