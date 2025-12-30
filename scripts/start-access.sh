#!/bin/bash
NS="production"
LOG_FILE="port-forward.log"

echo "Starting Port Forwarding..." > $LOG_FILE

# Clean up old processes
pkill -f "kubectl port-forward -n $NS"

# 1. Odoo (8069 -> 8069)
echo "Starting Odoo (8069)..."
nohup kubectl port-forward -n $NS svc/odoo-service 8069:8069 >> $LOG_FILE 2>&1 &

# 2. Secret Store (8080 -> 8080)
echo "Starting Secret Store (8080)..."
nohup kubectl port-forward -n $NS svc/secret-store 8080:8080 >> $LOG_FILE 2>&1 &

# 3. Zabbix Web (8888 -> 80)
echo "Starting Zabbix Web (8888)..."
nohup kubectl port-forward -n $NS svc/zabbix-web-service 8888:80 >> $LOG_FILE 2>&1 &

# 4. Postgres (5432 -> 5432)
echo "Starting Postgres (5432)..."
nohup kubectl port-forward -n $NS svc/postgres-service 5432:5432 >> $LOG_FILE 2>&1 &

sleep 3

# Colors
GREEN='\033[0;32m'
RED='\033[0;31m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
CYAN='\033[0;36m'
NC='\033[0m'

echo -e "${GREEN}################################################################${NC}"
echo -e "${GREEN}   SYSTEM ACCESSIBLE - CONNECTION DETAILS   ${NC}"
echo -e "${GREEN}################################################################${NC}"
echo ""
echo -e "${CYAN}WEB INTERFACES:${NC}"
echo -e "   ------------------------------------------------------------"
echo -e "   [O] ${YELLOW}ODOO (ERP)${NC}          ->  http://localhost:8069"
echo -e "      ${BLUE}User:${NC} admin"
echo -e "      ${BLUE}Pass:${NC} admin"
echo -e "   ------------------------------------------------------------"
echo -e "   [Z] ${YELLOW}ZABBIX (Monitoring)${NC} ->  http://localhost:8888"
echo -e "      ${BLUE}User:${NC} Admin"
echo -e "      ${BLUE}Pass:${NC} zabbix"
echo -e "   ------------------------------------------------------------"
echo -e "   [S] ${YELLOW}SECRET STORE API${NC}    ->  http://localhost:8080/health"
echo -e "   ------------------------------------------------------------"
echo ""
echo -e "${CYAN}DATABASE:${NC}"
echo -e "   ------------------------------------------------------------"
echo -e "   [P] ${YELLOW}POSTGRESQL${NC}          ->  localhost:5432"
echo -e "      ${BLUE}User:${NC} admin"
echo -e "      ${BLUE}DB:${NC}   postgres"
echo -e "   ------------------------------------------------------------"
echo ""
echo -e "${CYAN}COMMAND TO REVEAL PASSWORDS:${NC}"
echo -e "${RED}   kubectl get secret master-secrets -n production -o json | jq '.data | map_values(@base64d)'${NC}"
echo ""
echo -e "${GREEN}Logs are being written to 'port-forward.log'.${NC}"
echo -e "${GREEN}Enjoy!${NC}"
