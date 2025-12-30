#!/bin/bash

# Renkler
GREEN='\033[0;32m'
RED='\033[0;31m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m'

if [ -z "$1" ]; then
    echo -e "${RED}Kullanım: ./rotate-db-password.sh <YENI_SIFRE>${NC}"
    exit 1
fi

NEW_PASSWORD="$1"
NS="production"
PG_POD="postgres-0"

echo -e "${BLUE}================================================${NC}"
echo -e "${BLUE}  POSTGRESQL & ODOO ŞİFRE ROTASYONU BAŞLIYOR  ${NC}"
echo -e "${BLUE}================================================${NC}"

# 1. ADIM: CANLI VERİTABANINDA ŞİFREYİ DEĞİŞTİR (SQL)
echo -e "${YELLOW}1. Canlı veritabanında şifre güncelleniyor (SQL)...${NC}"

# Postgres admin şifresini (eski şifreyi) env'den alarak psql çalıştır
# Tek tırnak ve çift tırnak karmaşasını önlemek için komutu basitleştiriyoruz
kubectl exec -n $NS $PG_POD -- sh -c "export PGPASSWORD=\$POSTGRES_PASSWORD && psql -U admin -d postgres -c \"ALTER USER odoo WITH PASSWORD '$NEW_PASSWORD';\""

if [ $? -eq 0 ]; then
    echo -e "${GREEN} SQL ile şifre değiştirildi.${NC}"
else
    echo -e "${RED} SQL Hatası! İşlem durduruluyor.${NC}"
    exit 1
fi

# 2. ADIM: KUBERNETES SECRET'I GÜNCELLE
echo -e "\n${YELLOW}2. Kubernetes 'master-secrets' güncelleniyor...${NC}"

# Base64 encode yap
ENCODED_PASS=$(echo -n "$NEW_PASSWORD" | base64 | tr -d '\n')

# kubectl patch kullanarak güncelle (Daha güvenli)
kubectl patch secret master-secrets -n $NS -p "{\"data\":{\"ODOO_DB_PASSWORD\":\"$ENCODED_PASS\"}}"

if [ $? -eq 0 ]; then
    echo -e "${GREEN} Kubernetes Secret güncellendi.${NC}"
else
    echo -e "${RED} Secret Güncelleme Hatası!${NC}"
    exit 1
fi

# 3. ADIM: ODOO'YU YENİDEN BAŞLAT (ROLLOUT RESTART)
echo -e "\n${YELLOW}3. Odoo servisi yenileniyor (Yeni şifreyi alması için)...${NC}"
kubectl rollout restart deployment/odoo -n $NS

echo "Odoo podlarının yenilenmesi bekleniyor..."
kubectl rollout status deployment/odoo -n $NS

# 4. ADIM: DOĞRULAMA TESTİ
echo -e "\n${YELLOW}4. Bağlantı testi yapılıyor...${NC}"
NEW_ODOO_POD=$(kubectl get pod -n $NS -l app=odoo -o jsonpath='{.items[0].metadata.name}')

# Loglarda hata var mı bak
echo "Log kontrolü..."
sleep 5
kubectl logs -n $NS $NEW_ODOO_POD | grep -i "Access denied"

if [ $? -ne 0 ]; then
    echo -e "${GREEN} HARİKA! Odoo yeni şifreyle başarıyla bağlandı.${NC}"
else
    echo -e "${RED} Odoo bağlantı hatası yaşıyor olabilir.${NC}"
fi

echo -e "${BLUE}================================================${NC}"
echo -e "${GREEN}ŞİFRE ROTASYONU TAMAMLANDI${NC}"
