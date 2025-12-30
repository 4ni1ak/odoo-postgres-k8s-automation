#!/bin/bash

# Colors
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m' # No Color

NS="production"

echo -e "${GREEN}================================================${NC}"
echo -e "${GREEN}   FULL SYSTEM DEPLOYMENT (PRO)   ${NC}"
echo -e "${GREEN}================================================${NC}"

# 1. Namespace
echo -e "${YELLOW}1. Checking Namespace...${NC}"
kubectl create ns $NS --dry-run=client -o yaml | kubectl apply -f -

# 2. Basic Config
echo -e "${YELLOW}2. Loading ConfigMaps and Secrets...${NC}"
kubectl apply -f k8s/01-secrets.yaml
kubectl apply -f k8s/02-secret-store-config.yaml

# 3. Secret Store (Critical)
echo -e "${YELLOW}3. Starting Secret Store (Vault)...${NC}"
kubectl apply -f k8s/03-secret-store.yaml
echo "Waiting for Secret Store..."
kubectl wait --for=condition=available deployment/secret-store -n $NS --timeout=120s

# 4. Secret Refresher (Operator)
echo -e "${YELLOW}4. Starting Secret Refresher (Operator)...${NC}"
kubectl apply -f k8s/04-secret-refresher.yaml

# 5. Postgres (Database)
echo -e "${YELLOW}5. Starting PostgreSQL...${NC}"
kubectl apply -f k8s/05-postgres.yaml
echo "Waiting for Postgres Pod..."
kubectl wait --for=condition=ready pod -l app=postgres -n $NS --timeout=300s || echo -e "${RED}Postgres timed out, might continue in background.${NC}"

# 6. Zabbix Infrastructure
echo -e "${YELLOW}6. Installing Zabbix Monitoring...${NC}"
kubectl apply -f k8s/06-zabbix-db.yaml
kubectl apply -f k8s/06-zabbix-server.yaml
kubectl apply -f k8s/06-zabbix-register.yaml

# 7. Odoo (App)
echo -e "${YELLOW}7. Starting Odoo...${NC}"
kubectl apply -f k8s/07-odoo-config.yaml
kubectl apply -f k8s/07-odoo.yaml
echo "Waiting for Odoo to start..."
kubectl wait --for=condition=available deployment/odoo -n $NS --timeout=300s || echo -e "${RED}Odoo timed out.${NC}"

# 8. Automation (CronJob)
echo -e "${YELLOW}8. Installing Password Rotation CronJob...${NC}"
kubectl apply -f k8s/08-cronjob-rotate.yaml

echo ""
echo -e "${GREEN}================================================${NC}"
echo -e "${GREEN}DEPLOYMENT COMMANDS COMPLETED${NC}"
echo -e "${GREEN}================================================${NC}"

# Status Summary
echo -e "${BLUE}POD STATUS:${NC}"
kubectl get pods -n $NS
echo ""
echo -e "${YELLOW}To open access:${NC} ./scripts/start-access.sh"