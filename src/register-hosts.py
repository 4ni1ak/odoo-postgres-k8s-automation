import urllib.request
import json
import sys

# Ayarlar
ZABBIX_URL = "http://zabbix-web-service/api_jsonrpc.php"
USER = "Admin"
PASSWORD = "zabbix"

# Eklenecek Hostlar
HOSTS = [
    {"name": "Postgres-DB", "host": "postgres-0"},
    {"name": "Odoo-Server", "host": "odoo-server"},
    {"name": "Secret-Store", "host": "secret-store-server"}
]

def call_api(method, params, auth=None):
    data = {
        "jsonrpc": "2.0",
        "method": method,
        "params": params,
        "id": 1,
        "auth": auth
    }
    req = urllib.request.Request(ZABBIX_URL, data=json.dumps(data).encode(), headers={'Content-Type': 'application/json'})
    try:
        resp = urllib.request.urlopen(req)
        return json.loads(resp.read().decode())
    except Exception as e:
        print(f"API Hatası ({method}): {e}")
        return None

print("1. Zabbix'e giriş yapılıyor...")
login = call_api("user.login", {"username": USER, "password": PASSWORD})
if not login or 'result' not in login:
    print("Giriş başarısız!", login)
    sys.exit(1)

auth_token = login['result']
print(f"Giriş başarılı. Token: {auth_token[:10]}...")

print("\n2. 'Linux by Zabbix agent active' şablonu aranıyor...")
templates = call_api("template.get", {
    "output": ["templateid", "name"],
    "filter": {"name": ["Linux by Zabbix agent active"]}
}, auth_token)

if not templates or not templates['result']:
    print("HATA: Active Agent şablonu bulunamadı! Standart şablonu deniyorum...")
    # Alternatif standart şablon
    templates = call_api("template.get", {
        "output": ["templateid", "name"],
        "filter": {"name": ["Linux by Zabbix agent"]}
    }, auth_token)

if not templates or not templates['result']:
    print("HATA: Hiçbir Linux şablonu bulunamadı.")
    sys.exit(1)

template_id = templates['result'][0]['templateid']
template_name = templates['result'][0]['name']
print(f"Şablon Bulundu: {template_name} (ID: {template_id})")

print("\n3. Host Grubu ID'si alınıyor...")
groups = call_api("hostgroup.get", {
    "output": ["groupid"],
    "filter": {"name": ["Linux servers"]}
}, auth_token)
group_id = groups['result'][0]['groupid']

print("\n4. Sunucular ekleniyor...")
for host in HOSTS:
    print(f"--- {host['name']} ({host['host']}) ekleniyor... ---")
    
    # Host var mı kontrol et
    exist = call_api("host.get", {"filter": {"host": [host['host']]}}, auth_token)
    if exist and exist['result']:
        print(f"{host['name']} zaten mevcut. Atlanıyor.")
        continue

    # Host Oluştur
    create = call_api("host.create", {
        "host": host['host'],          # Agent'ın kullandığı hostname (ZBX_HOSTNAME)
        "name": host['name'],          # Ekranda görünecek isim
        "interfaces": [
            {
                "type": 1,             # Zabbix Agent
                "main": 1,
                "useip": 0,            # IP kullanma (DNS kullan) - Active Check için çok önemli değil ama gerekli
                "ip": "",
                "dns": "127.0.0.1",    # Formalite
                "port": "10050"
            }
        ],
        "groups": [{"groupid": group_id}],
        "templates": [{"templateid": template_id}]
    }, auth_token)

    if create and 'result' in create:
        print(f"✅ {host['name']} Başarıyla Eklendi! (ID: {create['result']['hostids'][0]})")
    else:
        print(f"❌ {host['name']} Eklenemedi!", create)

print("\nİşlem Tamamlandı.")
