#!/bin/bash

# Renkler
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m'

echo -e "${BLUE}================================================${NC}"
echo -e "${BLUE}Kubernetes DNS Sorunu Çözümü${NC}"
echo -e "${BLUE}================================================${NC}"
echo ""

echo -e "${YELLOW}1. Mevcut durumu kontrol ediyorum...${NC}"
kubectl get pods -n kube-system -l k8s-app=kube-dns

echo ""
echo -e "${YELLOW}2. CoreDNS loglarını kontrol ediyorum...${NC}"
COREDNS_POD=$(kubectl get pod -n kube-system -l k8s-app=kube-dns -o jsonpath='{.items[0].metadata.name}')
if [ ! -z "$COREDNS_POD" ]; then
    kubectl logs -n kube-system $COREDNS_POD --tail=20
fi

echo ""
echo -e "${YELLOW}3. Minikube durduruluyor...${NC}"
minikube stop

echo ""
echo -e "${YELLOW}4. Minikube siliniyor (temiz başlangıç)...${NC}"
minikube delete

echo ""
echo -e "${YELLOW}5. Minikube yeniden oluşturuluyor (Docker driver ile)...${NC}"
minikube start \
    --driver=docker \
    --cpus=4 \
    --memory=8192 \
    --disk-size=20g \
    --kubernetes-version=v1.28.3 \
    --cni=calico \
    --extra-config=kubelet.resolv-conf=/run/systemd/resolve/resolv.conf

echo ""
echo -e "${YELLOW}6. CoreDNS kontrolü...${NC}"
kubectl wait --for=condition=ready pod -l k8s-app=kube-dns -n kube-system --timeout=120s

echo ""
echo -e "${YELLOW}7. DNS testi yapılıyor...${NC}"
kubectl run -it --rm debug --image=busybox --restart=Never -- nslookup kubernetes.default

echo ""
echo -e "${GREEN}================================================${NC}"
echo -e "${GREEN}DNS düzeltmesi tamamlandı!${NC}"
echo -e "${GREEN}================================================${NC}"
echo ""
echo -e "${YELLOW}Şimdi deployment'ı yeniden çalıştırabilirsiniz:${NC}"
echo "  ./deploy.sh"
echo ""
