#!/bin/bash

# Renkler
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
NC='\033[0m'

NS="production"

echo -e "${RED}================================================${NC}"
echo -e "${RED}  SİSTEM TEMİZLİĞİ BAŞLATILIYOR  ${NC}"
echo -e "${RED}================================================${NC}"

echo -e "${YELLOW}UYARI: Bu işlem çalışan tüm Odoo, Postgres ve Zabbix servislerini durduracaktır.${NC}"
read -p "Devam etmek istiyor musunuz? (e/h): " choice

if [[ "$choice" != "e" && "$choice" != "E" ]]; then
    echo "İşlem iptal edildi."
    exit 0
fi

echo -e "\n${YELLOW}1. Deployment ve StatefulSet'ler siliniyor...${NC}"
kubectl delete deployment --all -n $NS
kubectl delete statefulset --all -n $NS
kubectl delete service --all -n $NS
kubectl delete configmap --all -n $NS
kubectl delete secret --all -n $NS
kubectl delete pod --all -n $NS --force --grace-period=0

echo -e "\n${YELLOW}2. Kalıcı Diskler (PVC) Hakkında Karar:${NC}"
echo -e "${RED}DİKKAT: Diskleri silerseniz VERİTABANI VERİLERİ KAYBOLUR!${NC}"
read -p "Diskleri (PVC) de silmek istiyor musunuz? (evet/hayir): " pvc_choice

if [[ "$pvc_choice" == "evet" ]]; then
    echo "Diskler siliniyor..."
    kubectl delete pvc --all -n $NS
    echo -e "${GREEN} Tüm veriler ve diskler silindi.${NC}"
else
    echo -e "${GREEN} Diskler (Veriler) korundu.${NC}"
fi

echo -e "\n${YELLOW}3. Namespace Temizliği...${NC}"
read -p "'$NS' namespace'ini tamamen silmek ister misiniz? (e/h): " ns_choice

if [[ "$ns_choice" == "e" || "$ns_choice" == "E" ]]; then
    kubectl delete ns $NS
    echo -e "${GREEN} Namespace silindi.${NC}"
fi

echo -e "\n${GREEN}TEMİZLİK TAMAMLANDI.${NC}"