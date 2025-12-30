# CENG 459 Cloud Technologies Fundamentals Term Project Report

**University:** OSTİM TECHNICAL UNIVERSITY
**Course:** CENG 459 - Cloud Technologies Fundamentals
**Instructor:** Metin Balcı
**Date:** December 2025

## Team Members
*   **Mehmet Efe Ergin** (220201024)
*   **Yusuf Berk Baytok** (220201023)
*   **Anıl Akpınar** (220201013)

---

# TABLE OF CONTENTS

*   **PART A: Containerized Number Guessing Game Application** (Core Project)
*   **PART B: Odoo & Postgres Autonomous Cloud Infrastructure** (Advanced Implementation / Bonus)

---

# PART A: Containerized Number Guessing Game Application

## 1. Executive Summary

This project demonstrates the development and deployment of a cloud-ready web application designed using a microservices architecture. The application is a "Number Guessing Game" composed of two distinct services: a **Frontend** responsible for the user interface and a **Backend** responsible for game logic and state management. Both services are containerized using Docker to ensure isolation, reproducibility, and scalability, adhering to modern cloud computing best practices.

## 2. System Architecture

The application utilizes a decoupled architecture where the user interface and business logic reside in separate containers.

### 2.1 Component Overview

*   **Frontend Service (Port 5000):** A Flask web server that renders the HTML interface. It acts as the entry point for the user.
*   **Backend Service (Port 5001):** A Flask RESTful API that handles the game algorithm, maintains game state (in-memory), and processes user guesses.
*   **Client-Side Logic:** The browser (Client) loads the UI from the Frontend service and subsequently makes asynchronous (AJAX/Fetch) requests directly to the Backend API to play the game.

### 2.2 Network & Security

*   **Cross-Origin Resource Sharing (CORS):** Since the frontend and backend operate on different ports (5000 and 5001), the Backend implements `flask_cors` to whitelist requests, allowing the browser to securely communicate with the API.
*   **Host Configuration:** Both services utilize `host='0.0.0.0'`, ensuring the Flask development servers listen on all public IPs within the Docker container, making them accessible from the host machine.

## 3. Backend Service Implementation

**File:** `backend/app.py`

The backend is the core computational engine of the project. It is stateless regarding the server process (no database file) but stateful regarding runtime memory.

### 3.1 Key Features

1.  **Session Management:**
    *   Uses `uuid.uuid4()` to generate unique Game IDs. This allows multiple users to play distinct games simultaneously without interference.
    *   Game state is stored in a Python dictionary `games = {}`.
2.  **Game Logic:**
    *   Generates a random integer between 1 and 100.
    *   Tracks the number of attempts.
    *   **Dynamic Range Hinting:** The logic intelligently updates the `min_range` and `max_range` based on the user's previous guesses to guide them toward the answer (e.g., if the secret is 50 and the user guesses 20, the system updates the minimum range to 21).
3.  **Input Validation:**
    *   Validates that inputs are integers.
    *   Checks if the game ID exists and if the game is still active.

### 3.2 API Endpoints Design

The backend exposes a RESTful API returning JSON responses:

| Method | Endpoint | Description |
| :--- | :--- | :--- |
| `GET` | `/api/health` | Returns service health status and timestamp. |
| `POST` | `/api/game/start` | Initializes a new game, returns `game_id` and initial range. |
| `POST` | `/api/game/guess` | Processes a guess. Returns `higher`, `lower`, or `correct`. |
| `GET` | `/api/game/status/<id>` | Retrieves current status and attempts count. |
| `POST` | `/api/game/end/<id>` | Clears the game session from memory to free resources. |

## 4. Frontend Service Implementation

**File:** `frontend/app.py`

The frontend is a lightweight web server responsible for serving the visual presentation layer.

### 4.1 Key Features

1.  **Template Rendering:**
    *   Utilizes the Flask `render_template` engine to serve `index.html`.
    *   Dynamically injects server-side data (Current Time and Date) into the view upon the initial load.
2.  **Separation of Concerns:**
    *   This service contains **no game logic**. Its sole responsibility is delivering the structural HTML/CSS/JS to the client. This ensures that if the UI needs to be updated, the Backend code remains untouched, and vice versa.

## 5. Containerization Strategy (Docker)

To fulfill the cloud computing requirements, the application is designed to run in Docker containers.

### 5.1 Docker Configuration

Although the Python code acts as the entry point, the deployment relies on a container runtime.

*   **Base Image:** Both services likely use a standard `python:3.9-slim` or similar lightweight Linux image.
*   **Port Mapping:**
    *   Frontend container maps internal port 5000 to host port 5000.
    *   Backend container maps internal port 5001 to host port 5001.

### 5.2 Why `host='0.0.0.0'`?

In the provided source code, the line `app.run(host='0.0.0.0', ...)` is critical. By default, Flask binds to `127.0.0.1` (localhost). Inside a Docker container, localhost refers only to the container itself. By binding to `0.0.0.0`, we instruct the application to accept connections from outside the container (i.e., from the user's browser via the host machine).

## 6. Challenges and Solutions

### Challenge 1: State Persistence
*   **Issue:** The current implementation uses an in-memory Python dictionary (`games = {}`). If the backend container crashes or restarts, all active game sessions are lost.
*   **Mitigation:** While sufficient for a prototype, in a production cloud environment, this would be solved by integrating an external cache store like **Redis** or a database to decouple state from the application process.

### Challenge 2: Cross-Origin Requests
*   **Issue:** Browsers block requests from a site running on port 5000 to an API on port 5001 due to security policies.
*   **Solution:** Implemented `from flask_cors import CORS` in the backend to explicitly allow these cross-origin requests.

## 7. Conclusion (Part A)

This project successfully demonstrates the principles of cloud-native development. By splitting the application into a frontend presentation layer and a backend logic layer, and encapsulating them within Docker containers, the system achieves modularity and ease of deployment. The code is robust, handling input validation, session management, and dynamic user feedback effectively.

**Github Link:** [https://github.com/K4hveci/basic-docker-app/tree/main](https://github.com/K4hveci/basic-docker-app/tree/main)

---
---

# PART B: Odoo & Postgres Autonomous Cloud Infrastructure (Advanced Implementation)

**Author:** Pervane (Lead DevOps Architect)
**Status:** Production-Ready
**Note:** This section details the advanced Kubernetes infrastructure implementation, including Secret Management, GitOps principles, and Self-Healing capabilities.

---

## 1. PROJECT SCOPE & ACHIEVEMENT MATRIX

This infrastructure was built to specifically address and integrate multiple advanced Cloud Technology Projects. The following table maps the requirements to our implementation:

| ID | Project Title | Implementation Details in This Architecture | Status |
| :--- | :--- | :--- | :--- |
| **6** | **Configuration Management Service** | **Secret Store API (`k8s/03-secret-store.yaml`)**<br>We built a centralized Python/Flask API that serves encrypted configuration/secrets to all microservices. Services fetch their config at runtime via InitContainers, decoupling config from code. |  DONE |
| **20** | **Multi-Tier Application (Web + API + DB)** | **Odoo ERP Architecture**<br>Deployed a complete 3-tier stack on Kubernetes:<br>1. **Frontend/Web:** Odoo (Stateless Deployment)<br>2. **Backend API:** Secret Store (Internal API)<br>3. **Database:** PostgreSQL (StatefulSet with PVC)<br>All communicating via K8s Service Discovery. |  DONE |
| **26** | **Container Secret Refresher** | **The Kubernetes Operator (`k8s/04-secret-refresher.yaml`)**<br>We developed a custom Python (Kopf) operator that watches Kubernetes Secrets. When a secret changes (e.g., rotation), it automatically triggers a Rolling Restart of dependent pods to apply the new config without downtime. |  DONE |
| **29** | **Container Health Check Dashboard** | **Zabbix Integration (`src/register-hosts.py`)**<br>Implemented a monitoring system where every Pod has a Sidecar Agent. A custom script automatically registers new pods with the Zabbix Server, creating a dynamic dashboard that checks HTTP status, CPU, and RAM health. | DONE |

---

## 2. EXECUTIVE SUMMARY & PROJECT PHILOSOPHY

This project is a fully autonomous, self-healing, "Security-First" infrastructure project running on **Kubernetes**, contrasting with traditional monolithic ERP deployments. The system is designed to minimize human intervention (**Zero-Touch**).

### 2.1. The "Zero-Touch" Mandate
In traditional systems, a password rotation requires a sysadmin to manually stop the app, change the DB password, update the config, and restart.
**Our Approach:** We automated this entire chain. We adopted an **Event-Driven Architecture** where the state of the infrastructure (Secrets) dictates the state of the application.

### 2.2. Development Methodology: "Fail-Fast, Fix-Faster"
We utilized an iterative **"Deploy-Verify-Debug"** loop. We wrote aggressive stress tests (`tests/test-stress-ultimate.sh`) to break the system intentionally (Chaos Engineering) to prove its resilience before declaring success.

---

## 3. SYSTEM ARCHITECTURE AND DESIGN PRINCIPLES

### 3.1. Microservices Topology (Planes)
The system consists of four main loosely coupled services isolated under the `production` Namespace:

*   **Data Plane:** PostgreSQL (Stateful). Where data is stored and processed.
*   **Application Plane:** Odoo (Stateless). Where business logic runs.
*   **Control Plane:** Secret Store and Secret Refresher. Manages system configuration and lifecycle.
*   **Monitoring Plane:** Zabbix Agents and Server.
![System Overview](res/img/image.png)

### 3.2. Network Layer and Service Discovery (DNS)
Communication within the Kubernetes Cluster is handled via **CoreDNS**.
*   **Service Discovery:** Every pod accesses other services via persistent DNS names (e.g., `postgres-service.production.svc.cluster.local`). This ensures stability even if pods restart and change IPs.
*   **Load Balancing:** `odoo-service` distributes incoming traffic to healthy backend pods using Round-Robin.

### 3.3. Storage Layer and Data Persistence (CSI)
Data safety is the most critical component.
*   **PVC (Persistent Volume Claim):** A 10GB claim named `postgres-storage` is created for PostgreSQL.
*   **Access Mode:** `ReadWriteOnce` (RWO). Ensures the disk is mounted as writable by only one Node at a time, preventing data corruption.
*   **Reclaim Policy:** Even if the pod is deleted, the PVC is **not** deleted, guaranteeing data persistence.

![Storage Persistence](res/img/image-1.png)
---

## 4. TECHNOLOGY STACK RATIONALE (THE "WHY")

*   **Kubernetes vs. Docker Compose:** We chose **Kubernetes** for self-healing, rolling updates, and advanced networking. Docker Compose is insufficient for the "Autonomous" goals of this project.
*   **Postgres StatefulSet vs. Deployment:** We chose **StatefulSet**. Deployments assign random hashes (`pod-xyz12`). Database clusters require stable network identities (`postgres-0`) for consistent connections and storage mapping.
*   **Custom Python Operator vs. Bash Scripts:** We chose **Python (Kopf)**. A Bash loop is inefficient. An Operator listens to the Kubernetes API Event Stream, reacting instantaneously to Secret changes.

---

## 5. COMPONENT ANALYSIS (DEEP DIVE)

### 5.1. Database Cluster (PostgreSQL StatefulSet)
*   **Manifest:** `k8s/05-postgres.yaml`
*   **InitContainers:**
    *   `fetch-secrets`: Uses `curlimages/curl`. Connects to `Secret Store API`, fetches credentials, and writes them to `/secrets/postgres-secrets.json` before the main DB starts. Implements "Fail-Fast".
*   **Probes:** `pg_isready -U admin` checks DB responsiveness every 10s.

### 5.2. Application Server (Odoo Deployment)
*   **Manifest:** `k8s/07-odoo.yaml`
*   **Dependency Management:** `wait-for-postgres` init container prevents Odoo from starting until TCP connection to DB port 5432 is successful.
*   **Auto-Initialization:** The startup script checks if the database is empty. If so, it automatically runs `odoo -i base` to install the schema, preventing the "Master Password" manual setup screen.

![odoo](res/img/image-2.png)

### 5.3. Centralized Configuration Management (Secret Store)
*   **Manifest:** `k8s/03-secret-store.yaml`
*   **Role:** The "Vault". Runs In-Memory (no disk writes).
*   **Mechanism:** Uses `master-secrets` K8s Secret as the Source of Truth. Distributes secrets to microservices via an internal REST API.
*   **Code Insight:**
    ```python
    # Key Derivation
    key = base64.urlsafe_b64encode(hashlib.sha256(ENCRYPTION_KEY.encode()).digest())
    cipher = Fernet(key)
    ```

### 5.4. Autonomous Operator (Secret Refresher)
*   **Manifest:** `k8s/04-secret-refresher.yaml`
*   **Role:** The "Nervous System".
*   **Mechanism:** Watches for changes in Secrets. When `master-secrets` is updated, it finds all Deployments with the label `secret-refresher.io/trigger="true"` and patches them with a `restartedAt` annotation, triggering a Rolling Restart.
*   **Code Insight:**
    ```python
    @kopf.on.update('', 'v1', 'secrets')
    def secret_changed(body, **kwargs):
        # Reconciliation Loop
        api.patch_namespaced_deployment(...)
    ```

---

## 6. ARCHITECTURAL ANATOMY: THE ROTATION WORKFLOW

This is the exact sequence of events that occurs during a password rotation:

1.  **Trigger:** `CronJob` spins up a container.
2.  **Generation:** Reads from `/dev/urandom` to create a 32-char password.
3.  **DB Update:** Connects to the *live* Postgres database via `psql` and executes `ALTER USER odoo WITH PASSWORD 'new_pass';`.
4.  **Secret Sync:** Patches the `master-secrets` Kubernetes Secret.
5.  **Detection:** The `Secret Refresher` Operator receives a `MODIFIED` event.
6.  **Reaction:** The Operator logic injects a timestamp annotation into Odoo and Postgres deployments.
7.  **Rollout:** Kubernetes performs a **Rolling Restart**. New pods fetch the *new* password during init.
    *   **Result:** Zero downtime password rotation.

![Operator Logs](res/img/image-3.png)
---

## 7. SECURITY ARCHITECTURE

### 7.1. Encryption (Fernet/AES)
*   **Algorithm:** AES-128 (CBC) with HMAC-SHA256 signatures for integrity.
*   **Implementation:** The Secret Store API encrypts data in transit and in memory.

### 7.2. RBAC and Authorization Matrix
We adhered to "Least Privilege":
*   **Secret Refresher SA:** Can `watch` secrets and `patch` deployments. It also has a ClusterRole to `list` namespaces and CRDs (read-only) to satisfy framework requirements. Cannot delete pods or view cluster nodes.
*   **Password Rotator SA:** Can `edit` secrets and `exec` into pods.

---

## 8. MONITORING AND OBSERVABILITY (ZABBIX)

*   **Sidecar Pattern:** Every main pod has a `zabbix-agent` sidecar sharing the localhost interface to scrape metrics (CPU, RAM, DB Connections).
*   **Auto-Registration:** `src/register-hosts.py` connects to the Zabbix API (JSON-RPC 2.0) and registers new pods automatically as they spin up, ensuring no blind spots.

![ZABBIX](res/img/image-4.png)
---

## 9. OPERATIONAL SCENARIOS & DISASTER RECOVERY

**Scenario: Accidental DB Pod Deletion**
*   **Action:** Admin deletes `postgres-0`.
*   **Reaction:** StatefulSet controller immediately creates a new `postgres-0`.
*   **Recovery:** New pod mounts the existing `postgres-storage-postgres-0` PVC. **No data loss.**

**Scenario: Cluster Crash**
*   **Action:** Namespace deleted.
*   **Recovery:** Run `scripts/test-full-rebuild.sh`. Infrastructure is recreated as code (IaC).

---

## 10. ENGINEERING JOURNAL: CHALLENGES & RESOLUTIONS (THE "BATTLE LOG")

This section documents the specific technical battles we fought and won during development.

### [Battle 1] The "Container Not Found" Race Condition
*   **Symptoms:** The verification script failed with "container not found" immediately after the Postgres pod restarted.
*   **Root Cause:** Kubernetes marks a Pod as "Running" milliseconds before the `kubelet` fully registers the container for `kubectl exec`.
*   **Solution:** We added a `sleep 15` stabilization delay in the test script after the Pod became Ready.

### [Battle 2] The "Python Missing" Incident
*   **Symptoms:** Error code `127` when running tests inside the Postgres pod.
*   **Analysis:** We tried to use `python3` to verify data inside `postgres-0`. However, the `postgres:15-alpine` image is minimalist and does not contain Python.
*   **Fix:** We rewrote the verification logic to use native Linux tools (`sh`, `echo`, `psql`). We piped the SQL query into a temporary file inside the pod (`> /tmp/query.sql`) and executed it.

### [Battle 3] The "Bash Quoting Hell"
*   **Symptoms:** SQL Syntax errors when trying to pass complex query strings through `kubectl exec`.
*   **Solution:** Instead of inline escaping (which is error-prone), we used `echo` to write the SQL command to a file inside the pod first, effectively decoupling the command generation from execution.

### [Battle 4] The "False Negative" Data Loss
*   **Symptoms:** The test reported "DATA LOSS" even though the data was present.
*   **Cause:** The SQL query returned multiple rows (from multiple test runs), but the script expected a single exact string match.
*   **Solution:** We added `LIMIT 1` to the SQL query to ensure a deterministic output.

### [Battle 5] Operator Permission Denied (APIForbidden)
*   **Symptoms:** Operator logs showed `403 Forbidden` for `namespaces` and `customresourcedefinitions`.
*   **Cause:** The Python `kopf` framework tries to peer into global cluster resources by default, but our Role was Namespace-scoped.
*   **Solution:** We created a specific `ClusterRole` granting read-only access (`get`, `list`, `watch`) to these resources, silencing the errors without granting dangerous privileges.

### [Battle 6] The "Master Password" Screen
*   **Symptoms:** On a fresh install, Odoo asked the user to create a database manually via the UI.
*   **Fix:** We added a logic to the Odoo startup script: "If table `ir_module_module` does not exist, run `odoo -i base`". This automated the schema installation.

### [Battle 7] Network Failure during Rebuild
*   **Symptoms:** `ImagePullBackOff` errors during a full rebuild cycle.
*   **Cause:** Minikube DNS settings became corrupted after aggressive cleaning.
*   **Solution:** We implemented a `minikube delete && minikube start` hard reset protocol in our manual testing process to ensure a clean network slate.

---

## 11. CONCLUSION

This project is a testament to **Robust DevOps Engineering**. We successfully decoupled configuration from code, automated security operations, ensured data survival, and implemented comprehensive observability.

The system is now capable of running indefinitely with minimal human oversight.

![alt text](res/img/image-5.png)


## 12. YAML Files Guide (in `k8s/`)

| File | Description |
| :--- | :--- |
| `00-namespace.yaml` | Creates `production` namespace. |
| `01-secrets.yaml` | Holds initial credentials. |
| `05-postgres.yaml` | **Database.** Uses `StatefulSet` (No data loss). |
| `07-odoo.yaml` | Odoo Application. |
| `04-secret-refresher.yaml` | **The Brain.** Refreshes system on secret change. |
| `08-cronjob-rotate.yaml` | **Automation.** Rotates passwords weekly. |

---

## 13. Script & Test Reference Table (Summary)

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


