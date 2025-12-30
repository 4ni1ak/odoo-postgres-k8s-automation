#!/bin/bash

# Renkler
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m'

echo -e "${BLUE}================================================${NC}"
echo -e "${BLUE}Secret Store API Test${NC}"
echo -e "${BLUE}================================================${NC}"
echo ""

# Secret Store pod adını al
SECRET_STORE_POD=$(kubectl get pod -n production -l app=secret-store -o jsonpath='{.items[0].metadata.name}')

if [ -z "$SECRET_STORE_POD" ]; then
    echo "Secret Store pod bulunamadı!"
    exit 1
fi

echo -e "${YELLOW}Secret Store Pod: ${NC}$SECRET_STORE_POD"
echo ""

# Health check
echo -e "${YELLOW}1. Health Check:${NC}"
kubectl exec -n production $SECRET_STORE_POD -- python3 -c "import urllib.request; print(urllib.request.urlopen('http://localhost:8080/health').read().decode())"
echo ""

# PostgreSQL secrets
echo -e "${YELLOW}2. PostgreSQL Secrets:${NC}"
kubectl exec -n production $SECRET_STORE_POD -- python3 -c "import urllib.request; print(urllib.request.urlopen('http://localhost:8080/secrets/postgres').read().decode())"
echo ""

# Odoo secrets
echo -e "${YELLOW}3. Odoo Secrets:${NC}"
kubectl exec -n production $SECRET_STORE_POD -- python3 -c "import urllib.request; print(urllib.request.urlopen('http://localhost:8080/secrets/odoo').read().decode())"
echo ""

# Tek bir secret key
echo -e "${YELLOW}4. PostgreSQL Password (tek key):${NC}"
kubectl exec -n production $SECRET_STORE_POD -- python3 -c "import urllib.request; print(urllib.request.urlopen('http://localhost:8080/secrets/postgres/password').read().decode())"
echo ""

# Encryption/Decryption Test
echo -e "${YELLOW}5. Encryption/Decryption Test:${NC}"
ENCRYPTED=$(kubectl exec -n production $SECRET_STORE_POD -- python3 -c "import urllib.request; import json; data = json.dumps({'data': 'test-secret-data'}).encode(); req = urllib.request.Request('http://localhost:8080/encrypt', data=data, headers={'Content-Type': 'application/json'}); print(json.loads(urllib.request.urlopen(req).read().decode())['encrypted'])")
echo "Encrypted: $ENCRYPTED"
DECRYPTED=$(kubectl exec -n production $SECRET_STORE_POD -- python3 -c "import urllib.request; import json; data = json.dumps({'data': '$ENCRYPTED'}).encode(); req = urllib.request.Request('http://localhost:8080/decrypt', data=data, headers={'Content-Type': 'application/json'}); print(json.loads(urllib.request.urlopen(req).read().decode())['decrypted'])")
echo "Decrypted: $DECRYPTED"
echo ""

echo -e "${GREEN}Test tamamlandı!${NC}"
