#!/bin/bash
# test-full-rebuild.sh

# Colors
GREEN='\033[0;32m'
RED='\033[0;31m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m'

NS="production"

log() { echo -e "${BLUE}[SETUP]${NC} $1"; }

echo -e "${RED}================================================${NC}"
echo -e "${RED}  SYSTEM RESET AND FULL REBUILD  ${NC}"
echo -e "${RED}================================================${NC}"

# 1. CLEANUP
log "Cleaning up old resources..."
kubectl delete deployment,statefulset,service,job,cronjob,configmap,secret,pvc --all -n $NS --ignore-not-found --wait=false
log "Waiting for Pods to terminate..."
kubectl delete pod --all -n $NS --force --grace-period=0 --ignore-not-found > /dev/null 2>&1

# PVC Cleanup
log "Deleting Disks (PVCs)..."
kubectl delete pvc --all -n $NS --ignore-not-found

log "Deleting Namespace..."
kubectl delete ns $NS --ignore-not-found
log "Cleanup complete. Waiting 5s..."
sleep 5

# 2. DEPLOYMENT
log "Starting Deployment..."

# Namespace
kubectl apply -f k8s/00-namespace.yaml

# Basic Configs
log "Loading ConfigMaps and Secrets..."
kubectl apply -f k8s/01-secrets.yaml
kubectl apply -f k8s/02-secret-store-config.yaml

# Secret Store
log "Starting Secret Store..."
kubectl apply -f k8s/03-secret-store.yaml
log "Waiting for Secret Store..."
kubectl wait --for=condition=available deployment/secret-store -n $NS --timeout=180s

# Secret Refresher (Operator)
log "Starting Secret Refresher Operator..."
kubectl apply -f k8s/04-secret-refresher.yaml

# Database
log "Starting Postgres..."
kubectl apply -f k8s/05-postgres.yaml
log "Waiting for Postgres Pod..."
kubectl wait --for=condition=ready pod -l app=postgres -n $NS --timeout=300s

# Zabbix Infrastructure
log "Starting Zabbix DB and Server..."
kubectl apply -f k8s/06-zabbix-db.yaml
kubectl apply -f k8s/06-zabbix-server.yaml
kubectl wait --for=condition=available deployment/zabbix-server -n $NS --timeout=180s || true

# Odoo
log "Starting Odoo..."
kubectl apply -f k8s/07-odoo-config.yaml
kubectl apply -f k8s/07-odoo.yaml
kubectl wait --for=condition=available deployment/odoo -n $NS --timeout=300s

# Side Components
log "Loading Zabbix Host Register and Auto Rotate Jobs..."
kubectl apply -f k8s/06-zabbix-register.yaml
kubectl apply -f k8s/08-cronjob-rotate.yaml

log "Waiting 30s for system stabilization..."
sleep 30

# 3. VERIFICATION
log "STARTING VERIFICATION TESTS..."
chmod +x tests/verify-health.sh
./tests/verify-health.sh

# Test Result Check
if [ $? -eq 0 ]; then
    echo ""
    echo -e "${GREEN}================================================${NC}"
    echo -e "${GREEN}   ALL SYSTEMS OPERATIONAL (100/100)   ${NC}"
    echo -e "${GREEN}================================================${NC}"
    
    # 4. INTERACTIVE PORT FORWARDING
    echo ""
    echo -e "${YELLOW}Start Port-Forwarding for local access?${NC}"
    read -p "Your choice (y/n): " choice
    
    if [[ "$choice" == "y" || "$choice" == "Y" || "$choice" == "yes" ]]; then
        echo ""
        log "Opening access..."
        chmod +x scripts/start-access.sh
        ./scripts/start-access.sh
    else
        echo ""
        echo "Process complete. You can open access anytime with './scripts/start-access.sh'."
    fi
else
    echo -e "${RED}Tests failed. Please check the logs.${NC}"
    exit 1
fi