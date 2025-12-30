#!/bin/bash

# Renkler
GREEN='\033[0;32m'
RED='\033[0;31m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m'

echo -e "${BLUE}########################################################${NC}"
echo -e "${BLUE}️  ZABBIX MONITORING SYSTEM CHECK  ️${NC}"
echo -e "${BLUE}########################################################${NC}"

NS="production"

# 1. POD DURUMLARI
echo -e "\n${YELLOW}1. Pod Durumları Bekleniyor...${NC}"
kubectl wait --for=condition=ready pod -l app=zabbix-db -n $NS --timeout=120s
kubectl wait --for=condition=ready pod -l app=zabbix-server -n $NS --timeout=120s
kubectl wait --for=condition=ready pod -l app=zabbix-web -n $NS --timeout=120s
# Postgres yeniden başlıyor (Sidecar eklendiği için), onu da bekle
kubectl wait --for=condition=ready pod -l app=postgres -n $NS --timeout=120s

echo -e "${GREEN} Tüm Podlar Hazır!${NC}"

# 2. AGENT LOGLARI (POSTGRES İÇİNDEKİ)
echo -e "\n${YELLOW}2. Zabbix Agent (Postgres Sidecar) Kontrolü...${NC}"
PG_POD="postgres-0"
# Loglarda "active check configuration update" ifadesini ara
AGENT_LOG=$(kubectl logs -n $NS $PG_POD -c zabbix-agent | grep -i "active check")

if [[ -n "$AGENT_LOG" ]]; then
    echo -e "${GREEN} Agent aktif ve çalışıyor! Log:${NC}"
    echo "$AGENT_LOG" | tail -n 2
else
    echo -e "${RED}️ Agent loglarında 'active check' bulunamadı. Bağlantı sorunu olabilir.${NC}"
    kubectl logs -n $NS $PG_POD -c zabbix-agent | tail -n 5
fi

# 3. ZABBIX SERVER LOGLARI
echo -e "\n${YELLOW}3. Zabbix Server Kontrolü...${NC}"
SERVER_POD=$(kubectl get pod -n $NS -l app=zabbix-server -o jsonpath='{.items[0].metadata.name}')
# Server database bağlantısı
SERVER_LOG=$(kubectl logs -n $NS $SERVER_POD | grep -i "database")
echo "Server DB Log:"
echo "$SERVER_LOG" | tail -n 2

# 4. WEB ARAYÜZ ERİŞİMİ
echo -e "\n${YELLOW}4. Web Arayüzü Erişimi...${NC}"
WEB_SVC_IP=$(kubectl get svc zabbix-web-service -n $NS -o jsonpath='{.spec.clusterIP}')
# Minikube/Local test için NodePort veya LoadBalancer IP gerekebilir ama cluster içinden test edelim
WEB_TEST=$(kubectl run curl-test --image=curlimages/curl -n $NS --restart=Never --rm -i --tty -- curl -s -o /dev/null -w "%{http_code}" http://zabbix-web-service:80 2>/dev/null | tr -d '\r\n')

if [[ "$WEB_TEST" == *"200"* ]] || [[ "$WEB_TEST" == *"302"* ]]; then
    echo -e "${GREEN} Zabbix Web Arayüzü Erişilebilir (HTTP 200/302).${NC}"
else
    echo -e "${RED} Web Arayüzü Hatası. Gelen Kod: '$WEB_TEST'${NC}"
fi

echo -e "\n${BLUE}########################################################${NC}"
echo -e "${GREEN}KURULUM TAMAMLANDI${NC}"
echo -e "Kullanıcı Adı: Admin"
echo -e "Şifre: zabbix"
echo -e "${BLUE}########################################################${NC}"
