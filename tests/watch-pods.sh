#!/bin/bash

NS="production"

# Eger 'watch' komutu yoksa kubectl'in kendi watch modunu kullan
if ! command -v watch &> /dev/null; then
    echo "Sistemde 'watch' komutu bulunamadi."
    echo "Alternatif mod baslatiliyor..."
    kubectl get pods -n $NS -o wide -w
    exit 0
fi

echo "Podlar izleniyor... (Cikmak icin CTRL+C basin)"

# watch komutu:
# -n 1 : Her 1 saniyede bir yenile
# -t   : Baslik (header) kismini kapatma
watch -n 1 "echo '=== PRODUCTION NAMESPACE POD DURUMU ===' && echo '' && kubectl get pods -n $NS -o wide"
