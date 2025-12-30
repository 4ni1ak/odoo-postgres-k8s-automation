import urllib.request
import json
import sys

ZABBIX_URL = "http://localhost:8888/api_jsonrpc.php"
USER = "Admin"
PASSWORD = "zabbix"

def call_api(method, params, auth=None):
    data = {"jsonrpc": "2.0", "method": method, "params": params, "id": 1, "auth": auth}
    req = urllib.request.Request(ZABBIX_URL, data=json.dumps(data).encode(), headers={'Content-Type': 'application/json'})
    try:
        return json.loads(urllib.request.urlopen(req).read().decode())
    except Exception as e:
        print(e)
        return None

login = call_api("user.login", {"username": USER, "password": PASSWORD})
token = login['result']

hosts = call_api("host.get", {"output": ["hostid", "name"], "filter": {"host": ["postgres-0", "odoo-server", "secret-store-server"]}}, token)

print("KAYITLI HOSTLAR:")
for h in hosts['result']:
    print(f"- {h['name']} (ID: {h['hostid']})")
