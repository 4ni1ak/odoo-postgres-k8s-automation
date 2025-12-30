#!/bin/bash
# demo-install-with-screenshots.sh
# This script performs a full rebuild BUT pauses at key moments for screenshots.

# Colors
GREEN='\033[0;32m'
RED='\033[0;31m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
CYAN='\033[0;36m'
NC='\033[0m'

NS="production"
USER_PROMPT="[pervane@arch new_deployment]$"

# --- HELPER FUNCTIONS ---
print_header() {
    clear
    echo -e "${CYAN}============================================================${NC}"
    echo -e "${CYAN}   📸  DEMO STEP: $1   ${NC}"
    echo -e "${CYAN}============================================================${NC}"
    echo ""
    echo -e "${YELLOW}GOAL:${NC} $2"
    echo -e "${YELLOW}ACTION:${NC} System is executing..."
    echo ""
    # Fake User Input Look - ALWAYS VISIBLE
    echo -e "${GREEN}${USER_PROMPT} $3${NC}"
    echo ""
    sleep 1
}

wait_for_screenshot() {
    echo ""
    echo -e "${RED}📸  TAKE SCREENSHOT NOW!  📸${NC}"
    echo -e "${GREEN}Waiting 30 seconds... (Press CTRL+C to stop, or ENTER to skip wait)${NC}"
    
    # Allow user to skip wait by pressing Enter, or wait 30s
    read -t 30 -p "Press Enter to continue immediately..."
    echo -e "\n\n${BLUE}Moving to next step...${NC}\n"
    sleep 2
}

log() { echo -e "${BLUE}[SETUP]${NC} $1"; }

# ================= START =================

echo -e "${RED}================================================${NC}"
echo -e "${RED}  🔥 LIVE DEMO: FULL SYSTEM REBUILD WITH SCREENSHOTS 🔥  ${NC}"
echo -e "${RED}================================================${NC}"

# --- STEP 1: CLEANUP ---
print_header "1. CLEAN SLATE" "Show that the environment is being cleaned up." "kubectl delete all --all -n production"

log "Cleaning up old resources..."
kubectl delete deployment,statefulset,service,job,cronjob,configmap,secret,pvc --all -n $NS --ignore-not-found --wait=false
log "Waiting for Pods to terminate..."
kubectl delete pod --all -n $NS --force --grace-period=0 --ignore-not-found > /dev/null 2>&1
log "Deleting Disks (PVCs)..."
kubectl delete pvc --all -n $NS --ignore-not-found
log "Deleting Namespace..."
kubectl delete ns $NS --ignore-not-found
log "Cleanup complete."

echo -e "${YELLOW}>> System is now empty. Perfect time to show a clean state.${NC}"
wait_for_screenshot


# --- STEP 2: INFRASTRUCTURE SETUP ---
print_header "2. INFRASTRUCTURE & SECRETS" "Show the creation of Namespace, Secrets, and Secret Store." "kubectl apply -f k8s/01-secrets.yaml && kubectl get pods"

log "Creating Namespace..."
kubectl apply -f k8s/00-namespace.yaml
log "Loading ConfigMaps and Secrets..."
kubectl apply -f k8s/01-secrets.yaml
kubectl apply -f k8s/02-secret-store-config.yaml
log "Starting Secret Store..."
kubectl apply -f k8s/03-secret-store.yaml
log "Waiting for Secret Store..."
kubectl wait --for=condition=available deployment/secret-store -n $NS --timeout=180s

echo ""
echo -e "${GREEN}${USER_PROMPT} kubectl get pods -n production${NC}"
kubectl get pods -n $NS
echo -e "${YELLOW}>> Secret Store is RUNNING. Shows encryption infrastructure is ready.${NC}"
wait_for_screenshot


# --- STEP 3: DATABASE & OPERATOR ---
print_header "3. DATABASE & OPERATOR" "Show the Operator watching and Postgres starting with PVC." "kubectl apply -f k8s/05-postgres.yaml"

log "Starting Secret Refresher Operator..."
kubectl apply -f k8s/04-secret-refresher.yaml
log "Starting Postgres..."
kubectl apply -f k8s/05-postgres.yaml
log "Waiting for Postgres Pod..."
kubectl wait --for=condition=ready pod -l app=postgres -n $NS --timeout=300s

echo ""
echo -e "${GREEN}${USER_PROMPT} kubectl get pvc -n production${NC}"
kubectl get pvc -n $NS
echo -e "${GREEN}${USER_PROMPT} kubectl get pods -n production -l app=postgres${NC}"
kubectl get pods -n $NS -l app=postgres
echo -e "${YELLOW}>> Postgres is READY. PVC 'postgres-storage' should be visible.${NC}"
wait_for_screenshot


# --- STEP 4: APP & MONITORING ---
print_header "4. ODOO & ZABBIX" "Show the full application stack running." "kubectl apply -f k8s/07-odoo.yaml"

log "Starting Zabbix DB and Server..."
kubectl apply -f k8s/06-zabbix-db.yaml
kubectl apply -f k8s/06-zabbix-server.yaml
kubectl wait --for=condition=available deployment/zabbix-server -n $NS --timeout=180s || true

log "Starting Odoo..."
kubectl apply -f k8s/07-odoo-config.yaml
kubectl apply -f k8s/07-odoo.yaml
kubectl wait --for=condition=available deployment/odoo -n $NS --timeout=300s

log "Loading Zabbix Host Register and Auto Rotate Jobs..."
kubectl apply -f k8s/06-zabbix-register.yaml
kubectl apply -f k8s/08-cronjob-rotate.yaml

echo ""
echo -e "${GREEN}${USER_PROMPT} kubectl get pods -n production -o wide${NC}"
kubectl get pods -n $NS -o wide
echo -e "${YELLOW}>> FULL STACK is UP. All pods should be Running.${NC}"
wait_for_screenshot


# --- STEP 5: AUTOMATED TESTS ---
print_header "5. VERIFICATION TESTS" "Prove the system works (Data Persistence, Rotation, etc.)." "./tests/verify-health.sh"

log "🧪 STARTING VERIFICATION TESTS..."
chmod +x tests/verify-health.sh
./tests/verify-health.sh

# Capture the Test Result
TEST_EXIT_CODE=$?

if [ $TEST_EXIT_CODE -eq 0 ]; then
    echo ""
    echo -e "${GREEN}================================================${NC}"
    echo -e "${GREEN}   ✅ TESTS PASSED! CAPTURE THIS SUCCESS!   ${NC}"
    echo -e "${GREEN}================================================${NC}"
    wait_for_screenshot
    
    # 6. PORT FORWARDING
    print_header "6. ACCESS DASHBOARD" "Final Step: Access the Web UIs." "./scripts/start-access.sh"
    
    echo -e "${YELLOW}Start Port-Forwarding now? (y/n)${NC}"
    read -p "Choice: " choice
    
    if [[ "$choice" == "y" || "$choice" == "Y" || "$choice" == "yes" ]]; then
        echo ""
        log "Opening access..."
        chmod +x scripts/start-access.sh
        ./scripts/start-access.sh
    fi
else
    echo -e "${RED}Tests failed. Capture the error logs for the report.${NC}"
    wait_for_screenshot
    exit 1
fi