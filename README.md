# Odoo & Postgres Autonomous Cloud Infrastructure - OPERATIONS MANUAL

This document explains **what each file does**, the logic behind the scripts, and **how to manage** the system (Start, Stop, Recover) in detail.

---

## 1. What Do The Scripts (.sh) Do?

The `.sh` files in the `scripts/` directory are your toolkit. Here is a detailed analysis:

### ESSENTIAL SCRIPTS

#### scripts/test-full-rebuild.sh (The Master Setup Wizard)
*   **Function:** "Factory Reset" button.
*   **Details:**
    1.  Deletes all pods, services, disks (PVCs), and the Namespace.
    2.  Rebuilds the entire system (Postgres, Odoo, Zabbix, Secret Store) from scratch using files in `k8s/`.
    3.  Automatically runs tests upon completion.
    4.  Offers to open port-forwarding for access.

#### tests/test-stress-ultimate.sh (System Auditor)
*   **Function:** Proves that the system is actually working.
*   **What it Tests:**
    *   **Data Persistence:** Do data survive if the DB pod crashes?
    *   **Privacy:** Does Encryption/Decryption work?
    *   **Resilience:** Does the Operator revive if killed?
    *   **Automation:** Does the system auto-refresh when secrets change?

#### src/register-hosts.py (Zabbix Registrar)
*   **Function:** Connects to Zabbix Server and automatically registers running pods (Postgres, Odoo) for monitoring.
*   **Note:** Runs automatically via `zabbix-register-job.yaml`.

---

### HELPER TOOLS

#### scripts/fix-dns.sh (DNS Mechanic)
*   **When to use:** If pods cannot find each other or there is no internet.
*   **Function:** **DELETES** Minikube and rebuilds it with corrected DNS settings.

#### tests/watch-pods.sh (Observer)
*   **Function:** Shortcut for `kubectl get pods -w`.

#### scripts/start-access.sh (Access Dashboard)
*   **Function:** Opens ports (Port-Forwarding) to localhost and displays credentials/URLs.

---

## 2. Installation & System Management

### 1. Fresh Install (Recommended)
**Script:** `./scripts/start-all.sh`
*   **Type:** Detailed, Guided, Interactive.
*   **Use Case:** Best for first-time setup. It guides you through the process and checks prerequisites.
```bash
./scripts/start-all.sh
```

### 2. Resume / Update
**Script:** `./scripts/deploy.sh`
*   **Type:** Fast, Practical, Non-interactive.
*   **Use Case:** Quickly restarting a stopped system or applying configuration updates. Reconnects to existing data automatically.
```bash
./scripts/deploy.sh
```

### 3. Factory Reset
**Script:** `./scripts/test-full-rebuild.sh`
*   **Type:** Destructive, Cleaning.
*   **Use Case:** Wipes ALL data (Pods, PVCs, Secrets) and starts from scratch. Use with caution.
```bash
./scripts/test-full-rebuild.sh
```

### Stop System (Preserving Data)
To shut down applications but **keep data on disks**:
```bash
# Deletes deployments/statefulsets only. PVCs remain.
kubectl delete deployment,statefulset --all -n production
```

---

## 3. Troubleshooting

### Case 1: "Odoo is not loading."
1.  **Check Pods:** `kubectl get pods -n production`
2.  **Read Logs:** `kubectl logs -n production -l app=odoo`
    *   *If "Connection refused": Postgres is not ready.*
    *   *If "Access denied": Password mismatch.*

### Case 2: "Database password mismatch, nothing works."
If something went wrong during auto-rotation:

1.  **Get current password from Pod:**
    `kubectl exec -it postgres-0 -n production -- env | grep POSTGRES_PASSWORD`
2.  **Enter DB:**
    `kubectl exec -it postgres-0 -n production -- psql -U admin -d postgres`
3.  **Manually fix:**
    `ALTER USER odoo WITH PASSWORD '12345';`
4.  **Update K8s Secret:**
    `kubectl create secret generic master-secrets --from-literal=ODOO_DB_PASSWORD='12345' --dry-run=client -o yaml | kubectl apply -f - -n production`
5.  **Restart Odoo:**
    `kubectl rollout restart deployment/odoo -n production`

---

## 4. YAML Files Guide (in `k8s/`)

| File | Description |
| :--- | :--- |
| `00-namespace.yaml` | Creates `production` namespace. |
| `01-secrets.yaml` | Holds initial credentials. |
| `05-postgres.yaml` | **Database.** Uses `StatefulSet` (No data loss). |
| `07-odoo.yaml` | Odoo Application. |
| `04-secret-refresher.yaml` | **The Brain.** Refreshes system on secret change. |
| `08-cronjob-rotate.yaml` | **Automation.** Rotates passwords weekly. |

---

## 5. Script & Test Reference Table (Summary)

### Operational Scripts (`/scripts`)

| Script File | Purpose |
| :--- | :--- |
| `deploy.sh` | Minimal deployment script. |
| `start-all.sh` | **Recommended** full deployment script with logging and checks. |
| `start-access.sh` | Port-forwarding helper for accessing UIs. |
| `cleanup.sh` | **Destructive:** Deletes all resources in the namespace. |
| `manual-rotate-password.sh` | Manually rotates DB password securely. Usage: `./manual-rotate-password.sh <new_pass>` |
| `test-full-rebuild.sh` | Wipes everything and rebuilds from scratch (End-to-End Test). |
| `fix-dns.sh` | Fixes Minikube DNS issues. |
| `demo-install-with-screenshots.sh` | Guided install for demos/presentations. |

### Verification Tests (`/tests`)

| Test File | Purpose |
| :--- | :--- |
| `verify-health.sh` | Quick system health check (Secrets, Pods, Rotation). |
| `test-secret-store.sh` | Validates the Secret Store API encryption/decryption. |
| `test-zabbix.sh` | Checks Zabbix Server, Agent, and Web UI availability. |
| `test-chaos-aggressive.sh` | **Chaos Testing:** Kills pods forcefully to prove resilience. |
| `test-stress-ultimate.sh` | Deep integration testing (Persistence, Cryptography, Self-Healing). |
| `watch-pods.sh` | Utility to watch pod status in real-time. |

---
*Prepared by Pervane*
