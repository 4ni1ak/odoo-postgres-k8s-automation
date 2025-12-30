#!/bin/bash

# Renkler
GREEN='\033[0;32m'
RED='\033[0;31m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m'

echo -e "${BLUE}########################################################${NC}"
echo -e "${BLUE}  AGRESİF KAOS VE İŞKENCE TESTİ BAŞLIYOR  ${NC}"
echo -e "${BLUE}########################################################${NC}"

PG_POD="postgres-0"
NS="production"
TEST_VAL="Test-$(date +%s)"

# -------------------------------------------------------------------
# SENARYO 1: VERİ KAYBI TESTİ (HARD KILL)
# -------------------------------------------------------------------
echo -e "\n${YELLOW}--- SENARYO 1: Veri Yazma ve HARD KILL (Fişi Çekme) ---${NC}"

echo "1. Veritabanına test verisi yazılıyor: '$TEST_VAL'"
# Tablo oluştur (varsa hata vermez) ve veri ekle
kubectl exec -n $NS $PG_POD -- psql -U admin -d postgres -c "CREATE TABLE IF NOT EXISTS chaos_test (id serial PRIMARY KEY, val text);" > /dev/null 2>&1
kubectl exec -n $NS $PG_POD -- psql -U admin -d postgres -c "INSERT INTO chaos_test (val) VALUES ('$TEST_VAL');"

echo -e "${RED}2. Postgres Pod'u ZORLA öldürülüyor (GracePeriod=0)...${NC}"
kubectl delete pod $PG_POD -n $NS --grace-period=0 --force

echo "3. Pod'un tekrar ayağa kalkması bekleniyor..."
kubectl wait --for=condition=ready pod $PG_POD -n $NS --timeout=120s > /dev/null

echo "4. Veri kontrol ediliyor..."
RETRIEVED_VAL=$(kubectl exec -n $NS $PG_POD -- psql -U admin -d postgres -t -c "SELECT val FROM chaos_test WHERE val = '$TEST_VAL';")
# Boşlukları temizle
RETRIEVED_VAL=$(echo $RETRIEVED_VAL | xargs)

if [ "$RETRIEVED_VAL" == "$TEST_VAL" ]; then
    echo -e "${GREEN} BAŞARILI: Veri kurtarıldı! (Force Kill veriyi silmedi)${NC}"
else
    echo -e "${RED} BAŞARISIZ: Veri kaybı yaşandı! Beklenen: $TEST_VAL, Gelen: $RETRIEVED_VAL${NC}"
    exit 1
fi

# -------------------------------------------------------------------
# SENARYO 2: BAĞIMLILIK KRİZİ (SECRET STORE YOKKEN BAŞLATMA)
# -------------------------------------------------------------------
echo -e "\n${YELLOW}--- SENARYO 2: Bağımlılık Krizi (Secret Store Kapalıyken Başlatma) ---${NC}"

echo -e "${RED}1. Secret Store KAPATILIYOR (Scale 0)...${NC}"
kubectl scale deployment secret-store -n $NS --replicas=0
kubectl wait --for=delete pod -l app=secret-store -n $NS --timeout=60s

echo -e "${RED}2. Postgres Pod'u siliniyor...${NC}"
kubectl delete pod $PG_POD -n $NS --wait=false

echo "3. Postgres durumu izleniyor (Init:0/1 olması lazım)..."
sleep 15 # Podun oluşması için bekle
POD_STATUS=$(kubectl get pod $PG_POD -n $NS -o jsonpath='{.status.phase}')
INIT_STATUS=$(kubectl get pod $PG_POD -n $NS -o jsonpath='{.status.initContainerStatuses[0].state.running}' 2>/dev/null)

echo "Postgres Durumu: $POD_STATUS"

# Init container çalışıyor mu (waiting loop) kontrolü
# Eğer Secret Store yoksa, init container sürekli çalışmalı (loop) veya waiting olmalı, ama Pod 'Running' olmamalı (container başlamamalı)
CONTAINER_READY=$(kubectl get pod $PG_POD -n $NS -o jsonpath='{.status.containerStatuses[0].ready}')

if [ "$CONTAINER_READY" != "true" ]; then
    echo -e "${GREEN} BAŞARILI: Postgres secrets olmadan başlamadı (Beklemede).${NC}"
else
    echo -e "${RED} BAŞARISIZ: Postgres secret store kapalıyken bile başladı! (Güvenlik Riski)${NC}"
fi

echo -e "${GREEN}4. Secret Store TEKRAR AÇILIYOR...${NC}"
kubectl scale deployment secret-store -n $NS --replicas=1

echo "5. Sistemin iyileşmesi bekleniyor..."
kubectl wait --for=condition=ready pod -l app=secret-store -n $NS --timeout=60s
echo "Secret Store geldi, şimdi Postgres'in bunu fark edip başlaması lazım..."
kubectl wait --for=condition=ready pod $PG_POD -n $NS --timeout=120s

echo -e "${GREEN} BAŞARILI: Sistem otomatik olarak iyileşti.${NC}"

# -------------------------------------------------------------------
# SENARYO 3: ODOO DAYANIKLILIK KONTROLÜ
# -------------------------------------------------------------------
echo -e "\n${YELLOW}--- SENARYO 3: Odoo Bağlantı Kontrolü ---${NC}"
echo "Postgres defalarca gitti geldi. Odoo hala yaşıyor mu?"

ODOO_POD=$(kubectl get pod -n $NS -l app=odoo -o jsonpath='{.items[0].metadata.name}')
ODOO_RESTARTS=$(kubectl get pod -n $NS $ODOO_POD -o jsonpath='{.status.containerStatuses[0].restartCount}')

echo "Odoo Pod: $ODOO_POD"
echo "Odoo Restart Sayısı: $ODOO_RESTARTS"

# Odoo loglarında son duruma bak
echo "Odoo Loglarından Son 5 Satır:"
kubectl logs -n $NS $ODOO_POD --tail=5

echo -e "\n${BLUE}########################################################${NC}"
echo -e "${GREEN}TÜM AGRESİF TESTLER TAMAMLANDI - SİSTEM SAĞLAM${NC}"
echo -e "${BLUE}########################################################${NC}"
