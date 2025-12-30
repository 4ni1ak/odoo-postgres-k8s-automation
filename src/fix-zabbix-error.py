import urllib.request
import json
import sys

ZABBIX_URL = "http://zabbix-web-service.production/api_jsonrpc.php"
USER = "Admin"
PASSWORD = "zabbix"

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
        print(f"API Hatası: {e}")
        return None

print("1. Zabbix'e giriş yapılıyor...")
login = call_api("user.login", {"username": USER, "password": PASSWORD})
if not login or 'result' not in login:
    print("Giriş başarısız!")
    sys.exit(1)
auth = login['result']

print("2. Varsayılan 'Zabbix server' hostu bulunuyor...")
hosts = call_api("host.get", {"filter": {"host": ["Zabbix server"]}}, auth)

if hosts and hosts['result']:
    host_id = hosts['result'][0]['hostid']
    print(f"Bulundu (ID: {host_id}). Devre dışı bırakılıyor...")
    
    # status: 1 = Disabled, 0 = Enabled
    update = call_api("host.update", {"hostid": host_id, "status": 1}, auth)
    
    if update and 'result' in update:
        print("✅ Başarılı! 'Zabbix server' hostu devre dışı bırakıldı. Hata gidecek.")
    else:
        print("❌ Güncelleme başarısız:", update)
else:
    print("⚠️ 'Zabbix server' hostu bulunamadı, zaten silinmiş olabilir.")

print("İşlem tamam.")
