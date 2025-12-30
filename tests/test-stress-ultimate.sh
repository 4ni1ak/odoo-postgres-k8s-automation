#!/bin/bash
# verify-ultimate-system.sh

# Colors
GREEN='\033[0;32m'
RED='\033[0;31m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m'

NS="production"

log() { echo -e "${BLUE}[TEST]${NC} $1"; }
success() { echo -e "${GREEN}[PASS] $1${NC}"; }
fail() { echo -e "${RED}[FAIL] $1${NC}"; exit 1; }
warn() { echo -e "${YELLOW}[WARN] $1${NC}"; }

echo -e "${BLUE}================================================${NC}"
echo -e "${BLUE}   ULTIMATE SYSTEM STRESS & INTEGRATION TEST    ${NC}"
echo -e "${BLUE}================================================${NC}"

# --- 1. INFRASTRUCTURE HEALTH CHECK ---
log "1. Infrastructure Health Check (DNS & Networking)..."
# Pick a pod and test DNS from inside
TEST_POD=$(kubectl get pod -n $NS -l app=secret-store -o jsonpath='{.items[0].metadata.name}')
DNS_TEST=$(kubectl exec -n $NS $TEST_POD -c secret-store -- python3 -c "import socket; print(socket.gethostbyname('postgres-service'))" 2>/dev/null)

if [ ! -z "$DNS_TEST" ]; then
    success "DNS Resolution Successful: postgres-service -> $DNS_TEST"
else
    fail "DNS Resolution Failed! Pods cannot find each other."
fi

# --- 2. SECRET STORE CRYPTOGRAPHY TEST ---
log "2. Secret Store Cryptography Test..."

# Write test script inside pod
cat << 'EOF' > /tmp/test_crypto.py
import urllib.request
import json
import sys

def post(url, data):
    req = urllib.request.Request(
        url, 
        data=json.dumps(data).encode('utf-8'), 
        headers={'Content-Type': 'application/json'}
    )
    try:
        with urllib.request.urlopen(req) as response:
            return json.load(response)
    except urllib.error.HTTPError as e:
        print(f"HTTP Error: {e.code} - {e.read().decode()}")
        sys.exit(1)

# 1. Encrypt
msg = "SecretMessage123"
print(f"To Encrypt: {msg}")
res_enc = post('http://localhost:8080/encrypt', {'data': msg})
encrypted = res_enc.get('encrypted')
print(f"Encrypted: {encrypted}")

# 2. Decrypt
res_dec = post('http://localhost:8080/decrypt', {'data': encrypted})
decrypted = res_dec.get('decrypted')
print(f"Decrypted: {decrypted}")

if decrypted == msg:
    print("SUCCESS")
else:
    print("FAILURE")
    sys.exit(1)
EOF

# Copy and execute
kubectl cp /tmp/test_crypto.py $NS/$TEST_POD:/tmp/test_crypto.py -c secret-store
RESULT=$(kubectl exec -n $NS $TEST_POD -c secret-store -- python3 /tmp/test_crypto.py)

if echo "$RESULT" | grep -q "SUCCESS"; then
    success "Secret Store Encryption/Decryption Verified."
else
    echo "$RESULT"
    fail "Secret Store Cryptography Failed!"
fi
rm /tmp/test_crypto.py

# --- 3. POSTGRES DATA PERSISTENCE TEST ---
log "3. Postgres Data Persistence Test..."
PG_POD=$(kubectl get pod -n $NS -l app=postgres -o jsonpath='{.items[0].metadata.name}')

# Prepare SQL Script
echo "CREATE TABLE IF NOT EXISTS test_persistence (id serial, data text); INSERT INTO test_persistence (data) VALUES ('test_data_123');" > /tmp/test_insert.sql

# Copy SQL to Pod
kubectl cp /tmp/test_insert.sql $NS/$PG_POD:/tmp/test_insert.sql

log "Writing data to database..."
kubectl exec -n $NS $PG_POD -- sh -c 'export PGPASSWORD=$POSTGRES_PASSWORD; psql -U admin -d postgres -f /tmp/test_insert.sql' > /dev/null

if [ $? -eq 0 ]; then
    success "Data written. Deleting Pod (Simulating Crash)..."
    kubectl delete pod $PG_POD -n $NS --grace-period=0 --force > /dev/null 2>&1
    
    log "Waiting for Pod to return..."
    kubectl wait --for=condition=ready pod -l app=postgres -n $NS --timeout=300s > /dev/null
    
    log "Pod is ready, waiting 15s for stability..."
    sleep 15

    NEW_PG_POD=$(kubectl get pod -n $NS -l app=postgres -o jsonpath='{.items[0].metadata.name}')
    
    # Check data (Use local file copy to avoid bash quoting issues)
    echo "SELECT data FROM test_persistence WHERE data='test_data_123' LIMIT 1;" > /tmp/check_data.sql
    kubectl cp /tmp/check_data.sql $NS/$NEW_PG_POD:/tmp/check_data.sql
    
    DATA_CHECK=$(kubectl exec -n $NS $NEW_PG_POD -- sh -c 'export PGPASSWORD=$POSTGRES_PASSWORD; psql -U admin -d postgres -t -f /tmp/check_data.sql' | xargs)
    
    if [ "$DATA_CHECK" == "test_data_123" ]; then
        success "EXCELLENT: Data survived pod deletion (PVC is working)."
        # Cleanup
        kubectl exec -n $NS $NEW_PG_POD -- sh -c 'export PGPASSWORD=$POSTGRES_PASSWORD; psql -U admin -d postgres -c "DROP TABLE test_persistence;"' > /dev/null
    else
        fail "DATA LOSS! Data is missing after pod restart."
    fi
else
    fail "Could not write data to Postgres."
fi

# --- 4. OPERATOR SELF-HEALING TEST ---
log "4. Operator Self-Healing Test..."
OP_POD=$(kubectl get pod -n $NS -l app=secret-refresher -o jsonpath='{.items[0].metadata.name}')
log "Killing Operator Pod: $OP_POD"
kubectl delete pod $OP_POD -n $NS --grace-period=0 --force > /dev/null 2>&1

log "Waiting for Deployment to revive the operator..."
sleep 5
kubectl wait --for=condition=ready pod -l app=secret-refresher -n $NS --timeout=120s > /dev/null

NEW_OP_POD=$(kubectl get pod -n $NS -l app=secret-refresher -o jsonpath='{.items[0].metadata.name}')
if [ "$OP_POD" != "$NEW_OP_POD" ]; then
    success "Operator automatically revived: $NEW_OP_POD"
else
    fail "Operator did not restart!"
fi

# --- 5. FULL ROTATION SIMULATION ---
log "5. System-Wide Password Rotation (Final Check)..."

# Pre-check: Ensure 'odoo' role exists (in case DB was reset)
log "Pre-Check: Verifying 'odoo' user exists in DB..."
kubectl exec -n $NS $PG_POD -- sh -c 'export PGPASSWORD=$POSTGRES_PASSWORD; psql -U admin -d postgres -c "CREATE ROLE odoo WITH LOGIN SUPERUSER CREATEDB CREATEROLE PASSWORD '\'placeholder\''";' 2>/dev/null || true

# Run rotation job
# Once eski job'in tamamen silinmesini bekle (Wait for deletion)
kubectl delete job manual-test-ultimate -n $NS --wait=true 2>/dev/null || true
kubectl create job --from=cronjob/password-rotator manual-test-ultimate -n $NS > /dev/null

log "Waiting for rotation job..."
kubectl wait --for=condition=complete job/manual-test-ultimate -n $NS --timeout=300s > /dev/null

if [ $? -eq 0 ]; then
    success "Rotation successful. Waiting for Odoo restart..."
    # Wait for Operator to trigger rollout
    sleep 10
    kubectl rollout status deployment/odoo -n $NS --timeout=300s > /dev/null
    
    # Get new pod
    NEW_ODOO_POD=$(kubectl get pod -n $NS -l app=odoo -o jsonpath='{.items[0].metadata.name}')
    
    # Check logs
    ODOO_LOGS=$(kubectl logs -n $NS $NEW_ODOO_POD --tail=50)
    if echo "$ODOO_LOGS" | grep -i "Access denied"; then
        fail "Odoo DB Access Error after rotation!"
    else
        success "System is stable after rotation."
    fi
else
    fail "Rotation Job timed out."
fi

# --- 6. ZABBIX API INTEGRATION CHECK ---
log "6. Zabbix Server API Check..."
ZBX_WEB_POD=$(kubectl get pod -n $NS -l app=zabbix-web -o jsonpath='{.items[0].metadata.name}')
# Simple HTTP check to Zabbix UI
HTTP_ZBX=$(kubectl exec -n $NS $ZBX_WEB_POD -- python3 -c "import urllib.request; print(urllib.request.urlopen('http://localhost:8080').getcode())" 2>/dev/null)

if [ "$HTTP_ZBX" == "200" ]; then
    success "Zabbix Web UI is running (HTTP 200)."
else
    warn "Could not access Zabbix Web from inside the pod (Code: $HTTP_ZBX). Check Service settings."
fi


echo -e "${BLUE}================================================${NC}"
echo -e "${GREEN}   ULTIMATE TEST REPORT: SYSTEM IS HEALTHY   ${NC}"
echo -e "${BLUE}================================================${NC}"