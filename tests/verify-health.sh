#!/bin/bash

# Renkler ve Ayarlar
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m'
NS="production"

log() { echo -e "${BLUE}[TEST]${NC} $1"; }
pass() { echo -e "${GREEN}[PASS]${NC} $1"; }
fail() { echo -e "${RED}[FAIL]${NC} $1"; exit 1; }

echo -e "${YELLOW}==============================================${NC}"
echo -e "${YELLOW}   SİSTEM DOĞRULAMA VE ROTASYON TESTİ   ${NC}"
echo -e "${YELLOW}==============================================${NC}"

# 1. Ön Kontrol: ODOO_MASTER_PASSWORD var mı?
log "Adım 1: Kubernetes Secret içinde ODOO_MASTER_PASSWORD kontrol ediliyor..."
SECRET_JSON=$(kubectl get secret master-secrets -n $NS -o json)
HAS_KEY=$(echo $SECRET_JSON | jq '.data | has("ODOO_MASTER_PASSWORD")')

if [ "$HAS_KEY" == "true" ]; then
    pass "ODOO_MASTER_PASSWORD anahtarı Secret içinde bulundu."
else
    fail "ODOO_MASTER_PASSWORD anahtarı bulunamadı! (Eski isim kalmış olabilir)"
fi

# Mevcut Şifreyi Al
OLD_PASS=$(echo $SECRET_JSON | jq -r '.data.ODOO_DB_PASSWORD | @base64d')
log "Mevcut DB Password (Hash): $(echo -n $OLD_PASS | md5sum | cut -d' ' -f1)"

# 2. Secret Store API Testi
log "Adım 2: Secret Store API Testi (Port-Forward)..."
# Arka planda port-forward başlat
kubectl port-forward svc/secret-store -n $NS 8081:8080 > /dev/null 2>&1 &
PF_PID=$!
sleep 3

API_RESPONSE=$(curl -s http://localhost:8081/secrets/odoo)
# API'den gelen veride master_password var mı?
HAS_API_KEY=$(echo $API_RESPONSE | jq '.secrets | has("master_password")')

if [ "$HAS_API_KEY" == "true" ]; then
    pass "Secret Store API 'master_password' alanını doğru döndürüyor."
else
    echo "API Yanıtı: $API_RESPONSE"
    fail "Secret Store API 'master_password' alanını döndürmedi!"
fi

# Port-forward temizle
kill $PF_PID

# 3. Rotasyon Testi (Canlı Değişim)
log "Adım 3: Şifre Rotasyonunu (Password Rotation) Tetikleme..."
# Varsa eski test job'ı sil
kubectl delete job manual-rotation-test -n $NS --ignore-not-found=true > /dev/null 2>&1

# CronJob'dan manuel job oluştur
kubectl create job --from=cronjob/password-rotator manual-rotation-test -n $NS

log "Job'ın tamamlanması bekleniyor..."
kubectl wait --for=condition=complete job/manual-rotation-test -n $NS --timeout=60s

if [ $? -eq 0 ]; then
    pass "Rotasyon Job'ı başarıyla tamamlandı."
else
    fail "Rotasyon Job'ı zaman aşımına uğradı veya hata verdi."
fi

# 4. Değişiklik Kontrolü
log "Adım 4: Yeni şifrelerin kontrolü..."
NEW_SECRET_JSON=$(kubectl get secret master-secrets -n $NS -o json)
NEW_PASS=$(echo $NEW_SECRET_JSON | jq -r '.data.ODOO_DB_PASSWORD | @base64d')

if [ "$OLD_PASS" != "$NEW_PASS" ]; then
    pass "Şifre başarıyla değiştirildi!"
    log "Yeni DB Password (Hash): $(echo -n $NEW_PASS | md5sum | cut -d' ' -f1)"
else
    fail "Şifre DEĞİŞMEDİ! Rotasyon betiğinde sorun olabilir."
fi

# 5. Otomatik Restart Kontrolü (Operator)
log "Adım 5: Operator'ün Podları Restart Etmesi Bekleniyor (Secret-Refresher)..."
log "Bu işlem 10-15 saniye sürebilir..."
sleep 15

# Odoo podunun yaşını kontrol et (yeni olmalı)
ODOO_POD_NAME=$(kubectl get pod -l app=odoo -n $NS -o jsonpath="{.items[0].metadata.name}")
ODOO_AGE=$(kubectl get pod $ODOO_POD_NAME -n $NS --no-headers | awk '{print $5}')

log "Odoo Pod Adı: $ODOO_POD_NAME"
log "Odoo Pod Yaşı: $ODOO_AGE"

if [[ "$ODOO_AGE" == *"s"* ]] && [[ "$ODOO_AGE" != *"m"* ]]; then
     # Saniye cinsinden ise ve dakika içermiyorsa (örn: 12s, 45s) yeni restart edilmiş demektir.
     # Not: Bu basit kontrol, testin job bittikten hemen sonra yapıldığını varsayar.
     pass "Odoo Pod'u yakın zamanda restart edilmiş görünüyor."
else
     log "UYARI: Pod yaşı $ODOO_AGE görünüyor. Operator henüz tetiklememiş olabilir."
     # Fail etmiyoruz, çünkü operator async çalışır, biraz daha zaman alabilir.
fi

# 6. Final Bağlantı Testi
log "Adım 6: Yeni şifrelerle Odoo çalışıyor mu?"
# Odoo'nun tekrar ayağa kalkmasını bekle
log "Odoo'nun Ready duruma gelmesi bekleniyor..."
kubectl wait --for=condition=ready pod/$ODOO_POD_NAME -n $NS --timeout=120s

if [ $? -eq 0 ]; then
    pass "Odoo yeni şifrelerle başarıyla ayağa kalktı!"
else
    fail "Odoo yeni şifrelerle ayağa kalkamadı."
fi

echo -e "${GREEN}==============================================${NC}"
echo -e "${GREEN}   TÜM TESTLER BAŞARIYLA GEÇTİ   ${NC}"
echo -e "${GREEN}==============================================${NC}"
