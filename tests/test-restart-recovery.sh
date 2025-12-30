#!/bin/bash

# Renkler
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
RED='\033[0;31m'
BLUE='\033[0;34m'
NC='\033[0m'

echo -e "${BLUE}================================================${NC}"
echo -e "${BLUE}️  KAOS VE DAYANIKLILIK TESTİ BAŞLIYOR ️${NC}"
echo -e "${BLUE}================================================${NC}"

# 1. MEVCUT PODLARI TESPİT ET
OLD_SECRET_POD=$(kubectl get pod -n production -l app=secret-store -o jsonpath='{.items[0].metadata.name}')
OLD_POSTGRES_POD=$(kubectl get pod -n production -l app=postgres -o jsonpath='{.items[0].metadata.name}')

echo -e "${YELLOW}Mevcut Podlar:${NC}"
echo "Secret Store: $OLD_SECRET_POD"
echo "Postgres: $OLD_POSTGRES_POD"
echo ""

# 2. PODLARI SİL (SİMÜLE EDİLMİŞ ÇÖKME)
echo -e "${RED}Podlar siliniyor (Crash simülasyonu)...${NC}"
kubectl delete pod $OLD_SECRET_POD -n production --wait=false
kubectl delete pod $OLD_POSTGRES_POD -n production --wait=false

echo "Podların kapanması ve yenilerinin başlaması bekleniyor..."
sleep 10

# 3. YENİ PODLARIN OLUŞMASINI BEKLE
echo -e "${YELLOW}Yeni podların hazır olması bekleniyor (Timeout: 120s)...${NC}"
kubectl wait --for=condition=ready pod -l app=secret-store -n production --timeout=120s
kubectl wait --for=condition=ready pod -l app=postgres -n production --timeout=120s

echo ""
NEW_SECRET_POD=$(kubectl get pod -n production -l app=secret-store -o jsonpath='{.items[0].metadata.name}')
NEW_POSTGRES_POD=$(kubectl get pod -n production -l app=postgres -o jsonpath='{.items[0].metadata.name}')

echo -e "${GREEN}Yeni Podlar Ayağa Kalktı:${NC}"
echo "Secret Store: $NEW_SECRET_POD"
echo "Postgres: $NEW_POSTGRES_POD"
echo ""

if [ "$OLD_SECRET_POD" == "$NEW_SECRET_POD" ]; then
    echo -e "${RED}HATA: Secret store podu değişmedi! Silme başarısız olabilir.${NC}"
else
    echo -e "${GREEN}Başarılı: Secret store yeniden oluşturuldu.${NC}"
fi

# 4. SECRET STORE TESTİ (YENİ POD ÜZERİNDE)
echo -e "${YELLOW}Secret Store Testi Yapılıyor...${NC}"
HEALTH_CHECK=$(kubectl exec -n production $NEW_SECRET_POD -- python3 -c "import urllib.request; print(urllib.request.urlopen('http://localhost:8080/health').read().decode())")

if [[ $HEALTH_CHECK == *"healthy"* ]]; then
     echo -e "${GREEN}Secret Store Sağlıklı.${NC}"
else
     echo -e "${RED}Secret Store HATA: $HEALTH_CHECK${NC}"
fi

# 5. POSTGRES TESTİ (VERİ TABANI BAĞLANTISI VE SECRET DOĞRULAMA)
echo -e "${YELLOW}PostgreSQL Testi Yapılıyor...${NC}"

# Postgres'in içinden env var kontrolü (Master secrets'tan gelmeli)
PG_USER=$(kubectl exec -n production $NEW_POSTGRES_POD -- env | grep POSTGRES_USER)
echo "Environment Kontrolü: $PG_USER"

if [[ $PG_USER == *"admin"* ]]; then
    echo -e "${GREEN}Postgres Environment Değişkenleri (Secrets) Doğru.${NC}"
else
    echo -e "${RED}Postgres Environment Hatası!${NC}"
fi

# Postgres bağlantı testi
echo "Veritabanı bağlantısı deneniyor..."
kubectl exec -n production $NEW_POSTGRES_POD -- pg_isready -U admin

if [ $? -eq 0 ]; then
    echo -e "${GREEN}Postgres Veritabanı Bağlantısı Başarılı!${NC}"
else
    echo -e "${RED}Postgres Veritabanına Bağlanılamadı!${NC}"
fi

echo -e "${BLUE}================================================${NC}"
echo -e "${GREEN}TÜM TESTLER TAMAMLANDI${NC}"
