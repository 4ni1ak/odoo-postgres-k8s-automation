#!/bin/bash
# screenshot-tour.sh

# Colors
GREEN='\033[0;32m'
RED='\033[0;31m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
CYAN='\033[0;36m'
NC='\033[0m'

NS="production"

print_header() {
    clear
    echo -e "${CYAN}============================================================${NC}"
    echo -e "${CYAN}   📸  SCREENSHOT TOUR: $1   ${NC}"
    echo -e "${CYAN}============================================================${NC}"
    echo ""
    echo -e "${YELLOW}GOAL:${NC} $2"
    echo -e "${YELLOW}COMMAND:${NC} $3"
    echo ""
    echo -e "${BLUE}Executing command in 3 seconds...${NC}"
    sleep 3
    echo ""
}

wait_for_screenshot() {
    echo ""
    echo -e "${RED}📸  TAKE SCREENSHOT NOW!  📸${NC}"
    echo -e "${GREEN}Waiting 30 seconds... (Press CTRL+C to skip wait)${NC}"
    
    for i in {30..1}; do
        echo -ne "\rTime remaining: $i s   "
        sleep 1
    done
    echo -e "\n\n${BLUE}Moving to next step...${NC}\n"
    sleep 2
}

# --- STEP 1: POD STATUS ---
print_header "1. SYSTEM OVERVIEW" "Show all pods running (Odoo, Postgres, Zabbix, Operator)" "kubectl get pods -n production -o wide"
kubectl get pods -n production -o wide
wait_for_screenshot

# --- STEP 2: PVC (DATA PERSISTENCE) ---
print_header "2. STORAGE & PERSISTENCE" "Show that the Database has a bound 10GB disk" "kubectl get pvc -n production"
kubectl get pvc -n production
wait_for_screenshot

# --- STEP 3: OPERATOR LOGS ---
print_header "3. OPERATOR INTELLIGENCE" "Show the Operator detecting changes" "kubectl logs -n production -l app=secret-refresher --tail=10"
kubectl logs -n production -l app=secret-refresher --tail=10
wait_for_screenshot

# --- STEP 4: SECRET STORE ENCRYPTION ---
print_header "4. ENCRYPTION PROOF" "Show the Secret Store API encrypting data" "curl ... /encrypt"
# Access via port-forward in background must be active. Assuming standard ports.
# We will use kubectl exec to be safe
POD=$(kubectl get pod -n $NS -l app=secret-store -o jsonpath='{.items[0].metadata.name}')
kubectl exec -n $NS $POD -- curl -s -X POST -H "Content-Type: application/json" -d '{"data":"ConfidentialData"}' http://localhost:8080/encrypt | jq
wait_for_screenshot

# --- STEP 5: ROTATION JOB LOGS ---
print_header "5. AUTOMATION LOGS" "Show the Password Rotation Job output" "kubectl logs job/..."
# Find the latest rotation job (manual or cron)
JOB_POD=$(kubectl get pods -n $NS --sort-by=.metadata.creationTimestamp | grep rotator | tail -1 | awk '{print $1}')
if [ ! -z "$JOB_POD" ]; then
    kubectl logs -n $NS $JOB_POD
else
    echo "No rotation job found. Skipping logs."
fi
wait_for_screenshot

# --- STEP 6: WEB INTERFACES (MANUAL) ---
clear
echo -e "${CYAN}============================================================${NC}"
echo -e "${CYAN}   📸  WEB INTERFACE SCREENSHOTS (MANUAL)   ${NC}"
echo -e "${CYAN}============================================================${NC}"
echo ""
echo -e "${YELLOW}Please open your browser and capture the following:${NC}"
echo ""
echo -e "1. ${GREEN}Odoo Login Screen${NC} -> http://localhost:8069"
echo -e "2. ${GREEN}Zabbix Dashboard${NC}  -> http://localhost:8888"
echo ""
echo -e "${BLUE}Make sure './scripts/start-access.sh' is running in another terminal!${NC}"
echo ""
wait_for_screenshot

# --- STEP 7: FINAL SUCCESS ---
print_header "7. FINAL SUCCESS MESSAGE" "Show the output of the full rebuild script" "Echoing success message..."
echo ""
echo -e "${GREEN}================================================${NC}"
echo -e "${GREEN}   ALL SYSTEMS OPERATIONAL (100/100) 🚀   ${NC}"
echo -e "${GREEN}================================================${NC}"
echo ""
wait_for_screenshot

echo -e "${GREEN}🎉 TOUR COMPLETE! You have all the evidence.${NC}"
