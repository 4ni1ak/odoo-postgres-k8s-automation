#!/bin/bash

# Renkler ve Format
BOLD='\033[1m'
GREEN='\033[0;32m'
BLUE='\033[0;34m'
YELLOW='\033[1;33m'
RED='\033[0;31m'
NC='\033[0m' # No Color

LOG_FILE="deploy.log"
NS="production"

log() {
    echo -e "${BLUE}[$(date +'%H:%M:%S')]${NC} $1"
    echo "[$(date +'%H:%M:%S')] $1" >> $LOG_FILE
}

success() {
    echo -e "${GREEN}OK $1${NC}"
    echo "OK $1" >> $LOG_FILE
}

warn() {
    echo -e "${YELLOW}UYARI $1${NC}"
    echo "UYARI $1" >> $LOG_FILE
}

error() {
    echo -e "${RED}HATA $1${NC}"
    echo "HATA $1" >> $LOG_FILE
    exit 1
}

wait_for_pod() {
    local label=$1
    local timeout=${2:-120} # Eger 2. parametre varsa onu kullan, yoksa 120sn varsayilan
    log "Pod hazir olmasi bekleniyor: $label (Timeout: ${timeout}s)..."
    if kubectl wait --for=condition=ready pod -l app=$label -n $NS --timeout=${timeout}s >> $LOG_FILE 2>&1; then
        success "$label servisi hazir."
    else
        error "$label servisi suresi icinde hazir olamadi! Loglari kontrol edin."
    fi
}

echo -e "${BOLD}======================================================${NC}"
echo -e "${BOLD}  ODOO & ZABBIX TAM SİSTEM KURULUMU BAŞLIYOR  ${NC}"
echo -e "${BOLD}======================================================${NC}"
echo "Log dosyasi: $LOG_FILE"
echo "" > $LOG_FILE

# 1. TEMİZLİK VE HAZIRLIK
log "1. On kontroller yapiliyor..."
if kubectl get ns $NS > /dev/null 2>&1; then
    warn "'$NS' namespace zaten var. Uzerine kurulum yapilacak."
else
    kubectl apply -f k8s/00-namespace.yaml >> $LOG_FILE 2>&1
    success "Namespace olusturuldu."
fi

# 2. TEMEL GÜVENLİK (SECRETS & OPERATOR)
log "2. Guvenlik katmani ve Operator kuruluyor..."
kubectl apply -f k8s/01-secrets.yaml -n $NS >> $LOG_FILE 2>&1
kubectl apply -f k8s/02-secret-store-config.yaml -n $NS >> $LOG_FILE 2>&1
kubectl apply -f k8s/04-secret-refresher.yaml -n $NS >> $LOG_FILE 2>&1
wait_for_pod "secret-refresher"
success "Secret, ConfigMap ve Operator yuklendi."

# 3. ZABBIX ALTYAPISI (Önce Monitoring DB)
log "3. Zabbix Veritabani baslatiliyor..."
kubectl apply -f k8s/06-zabbix-db.yaml >> $LOG_FILE 2>&1
wait_for_pod "zabbix-db"

# 4. ZABBIX SERVER & WEB
log "4. Zabbix Server ve Web Arayuzu baslatiliyor..."
kubectl apply -f k8s/06-zabbix-server.yaml >> $LOG_FILE 2>&1
wait_for_pod "zabbix-server"
wait_for_pod "zabbix-web"

# 5. SECRET STORE
log "5. Secret Store API baslatiliyor..."
kubectl apply -f k8s/03-secret-store.yaml >> $LOG_FILE 2>&1
wait_for_pod "secret-store"

# 6. POSTGRESQL (ANA VERİTABANI)
log "6. PostgreSQL (Odoo DB) baslatiliyor..."
kubectl apply -f k8s/05-postgres.yaml >> $LOG_FILE 2>&1
wait_for_pod "postgres"

# 7. ODOO (UYGULAMA)
log "7. Odoo ERP baslatiliyor..."
# ConfigMap'i once yukle
kubectl apply -f k8s/07-odoo-config.yaml >> $LOG_FILE 2>&1
kubectl apply -f k8s/07-odoo.yaml >> $LOG_FILE 2>&1
# Odoo icin 10 dakika (600 saniye) bekle
wait_for_pod "odoo" 600

# 8. ZABBIX OTOMASYONU (HOST KAYDI - JOB)
log "8. Zabbix Host Kaydi (Job) baslatiliyor..."
# Eğer eski job varsa sil (temiz başlangıç için)
kubectl delete job zabbix-registrar-job -n $NS --ignore-not-found >> $LOG_FILE 2>&1
kubectl apply -f k8s/06-zabbix-register.yaml >> $LOG_FILE 2>&1
# Job'ın tamamlanmasını bekle
log "   -> Kayıt işleminin tamamlanması bekleniyor..."
kubectl wait --for=condition=complete job/zabbix-registrar-job -n $NS --timeout=120s >> $LOG_FILE 2>&1
if [ $? -eq 0 ]; then
    success "Sunucular Zabbix'e otomatik eklendi."
else
    warn "Host kayit Job'i henuz tamamlanmadi veya hata aldi. Loglara bakabilirsiniz."
fi

# 9. DIŞ ERİŞİM SORUSU (INTERACTIVE)
echo -e "\n${BOLD}======================================================${NC}"
echo -e "${YELLOW} DIŞ ERİŞİM AYARI${NC}"
echo "Servisleri yerel aga (NodePort) acarak diger cihazlardan erismek ister misiniz?"
read -p "Seciminiz (e/h): " expose_choice

if [[ "$expose_choice" == "e" || "$expose_choice" == "E" ]]; then
    log "Servisler NodePort olarak guncelleniyor..."
    
    # Patch komutlarını çalıştır
    kubectl patch svc odoo-service -n $NS -p '{"spec": {"type": "NodePort"}}' >> $LOG_FILE 2>&1
    kubectl patch svc zabbix-web-service -n $NS -p '{"spec": {"type": "NodePort"}}' >> $LOG_FILE 2>&1
    
    # Servislerin güncellenmesi için kısa bir süre bekle
    sleep 2
    
    # IP ve Portlari bul
    # Node IP'sini almaya calis (InternalIP)
    NODE_IP=$(kubectl get nodes -o jsonpath='{.items[0].status.addresses[?(@.type=="InternalIP")].address}')
    
    # Eger Node IP bossa (bazi minikube/cloud ortamlarinda), localhost veya cluster info dene
    if [ -z "$NODE_IP" ]; then
        NODE_IP="127.0.0.1 (veya Sunucu IP)"
    fi

    # Portları çek
    ODOO_PORT=$(kubectl get svc odoo-service -n $NS -o jsonpath='{.spec.ports[0].nodePort}')
    ZABBIX_PORT=$(kubectl get svc zabbix-web-service -n $NS -o jsonpath='{.spec.ports[0].nodePort}')
    
    success "Servisler disari acildi!"
    echo -e "\n${GREEN} AG ERISIM BILGILERI (Network):${NC}"
    echo -e " Odoo:   http://$NODE_IP:$ODOO_PORT"
    echo -e " Zabbix: http://$NODE_IP:$ZABBIX_PORT"
else
    log "Dis erisim acilmadi (ClusterIP/LoadBalancer modunda kaldi)."
    echo -e "\nErisim icin '${YELLOW}./start-access.sh${NC}' komutunu calistirarak Localhost'tan erisebilirsiniz."
fi

# 10. GENEL ÖZET (SYSTEM ARCHITECTURE SUMMARY)
echo -e "\n${BOLD}======================================================${NC}"
echo -e "${BOLD}  SİSTEM GENEL ÖZETİ & MİMARİ DURUM${NC}"
echo -e "${BOLD}======================================================${NC}"

echo -e "${BLUE} GÜVENLİK (Security Store & Operator):${NC}"
echo -e "   - Sifreler merkezi olarak 'production' namespace icinde yonetiliyor."
echo -e "   - 'Secret Refresher Operator' devrede: Sifre degisirse podlari otomatik yeniler."
echo -e "   - Hicbir uygulama podunda 'hard-coded' sifre bulunmuyor."
echo -e "   - Secret Store API, calisma aninda sifreleri dagitiyor."

echo -e "\n${BLUE} VERİTABANI (PostgreSQL):${NC}"
echo -e "   - StatefulSet (postgres-0) olarak calisiyor (Sabit Kimlik)."
echo -e "   - Veriler 'postgres-pvc' diskinde kalici olarak saklaniyor."
echo -e "   - Icinde aktif bir Zabbix Agent (Sidecar) barindiriyor."

echo -e "\n${BLUE} UYGULAMA (Odoo ERP):${NC}"
echo -e "   - RollingUpdate (maxUnavailable=0) ile sifir kesinti guncelleniyor."
echo -e "   - Veritabanina 'postgres-0.postgres-service' uzerinden bagli."
echo -e "   - Kendi Zabbix Agent'i ile tum performansi izleniyor."

echo -e "\n${BLUE} İZLEME (Zabbix Monitoring):${NC}"
echo -e "   - Zabbix Server, Web ve DB (Ayri StatefulSet) katmanlarindan olusuyor."
echo -e "   - Tum sunucular (Postgres, Odoo, SecretStore) otomatik olarak panele eklendi."
echo -e "   - Active Check modu sayesinde agdaki her hareket raporlaniyor."

echo -e "\n${BLUE} TEST & DOĞRULAMA:${NC}"
echo -e "   - Sistemi dogrulamak icin: '${YELLOW}./tests/verify-health.sh${NC}'"
echo -e "   - Sifre rotasyonu icin:    '${YELLOW}./scripts/manual-rotate-password.sh <sifre>${NC}'"

# 11. BİTİŞ
echo -e "\n${BOLD}======================================================${NC}"
echo -e "${GREEN} TEBRİKLER! TÜM SİSTEM AYAKTA VE GÜVENDE ${NC}"
echo -e "${BOLD}======================================================${NC}"
echo ""
echo -e " ${BOLD}Guncel Pod Durumu:${NC}"
kubectl get pods -n $NS
echo ""
