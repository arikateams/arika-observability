#!/usr/bin/env bash
set -euo pipefail

# Colors
GREEN='\033[0;32m'
RED='\033[0;31m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m'

echo -e "${BLUE}=====================================================${NC}"
echo -e "${BLUE}     Arika Observability Stack Verification Script    ${NC}"
echo -e "${BLUE}=====================================================${NC}\n"

check_endpoint() {
    local name="$1"
    local url="$2"
    local pattern="${3:-}"

    echo -n "Checking $name ($url)... "
    response=$(curl -fsS --max-time 5 "$url" 2>&1 || true)

    if [[ -z "$response" ]] || [[ "$response" == *"Failed"* ]] || [[ "$response" == *"Connection refused"* ]]; then
        echo -e "${RED}[FAILED]${NC} - Service unreachable or returned error"
        return 1
    fi

    if [[ -n "$pattern" ]] && [[ "$response" != *"$pattern"* ]]; then
        echo -e "${YELLOW}[WARNING]${NC} - Responded but missing expected pattern: '$pattern'"
        return 1
    fi

    echo -e "${GREEN}[OK]${NC}"
    return 0
}

ERRORS=0

echo -e "${YELLOW}>> 1. Application Metrics Tier${NC}"
check_endpoint "NestJS Backend (/metrics via Nginx)" "http://127.0.0.1:8080/metrics" "http_requests_total" || ((ERRORS++)) || true
check_endpoint "Next.js Frontend (/api/metrics)" "http://127.0.0.1:3000/api/metrics" "arika_fe_" || ((ERRORS++)) || true
check_endpoint "Python Sidecar Health" "http://127.0.0.1:8000/healthz" "status" || ((ERRORS++)) || true
check_endpoint "Python Sidecar Combined Metrics" "http://127.0.0.1:8000/metrics" "python_http_requests_total" || ((ERRORS++)) || true

echo -e "\n${YELLOW}>> 2. Infrastructure & Host Tier${NC}"
check_endpoint "Node Exporter" "http://127.0.0.1:9100/metrics" "node_cpu_seconds_total" || ((ERRORS++)) || true

echo -e "\n${YELLOW}>> 3. Core Monitoring Engine Tier${NC}"
check_endpoint "Prometheus Health" "http://127.0.0.1:9090/-/healthy" "Prometheus Server is Healthy" || ((ERRORS++)) || true
check_endpoint "Prometheus Scrape Targets API" "http://127.0.0.1:9090/api/v1/targets" "activeTargets" || ((ERRORS++)) || true
check_endpoint "Alertmanager Health" "http://127.0.0.1:9093/-/healthy" "OK" || ((ERRORS++)) || true
check_endpoint "Grafana Health" "http://127.0.0.1:3005/api/health" "ok" || ((ERRORS++)) || true

echo -e "\n${BLUE}=====================================================${NC}"
if [ $ERRORS -eq 0 ]; then
    echo -e "${GREEN}All observability checks passed successfully!${NC}"
else
    echo -e "${RED}Total checks failed: $ERRORS${NC}"
    echo -e "${YELLOW}If services are not yet running, start them with:${NC}"
    echo -e "  cd /home/zeus/projects/arika/arika-observability && docker compose up -d"
fi
echo -e "${BLUE}=====================================================${NC}"
