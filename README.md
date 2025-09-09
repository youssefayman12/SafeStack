# 🏗️ Full-Stack Auth Application with Docker Compose  

This project is a **containerized login/signup application** that demonstrates a complete stack with:  

- **Frontend**: Nginx serving static HTML/JS and load-balancing API requests.  
- **Backend**: Java Spring Boot REST API (two instances) handling authentication logic.  
- **Redis**: In-memory cache for sessions and login checks.  
- **MySQL**: Persistent database for user credentials, backed by bind-mounted storage and backups.  
- **Operations Layer**: Security scanning (Trivy), safe deployment scripts, cron-based backups, and a MySQL watchdog service.  

---

## 🚀 Architecture  

```
User Browser (http://localhost:3000)
        ↓
Frontend (Nginx: serves static files + load balances /api/*)
        ↓
Backend (Spring Boot REST APIs: 2 replicas)
        ↓
Redis (cache/session store)
        ↓
MySQL (persistent DB with bind-mounted storage)
```

### Persistence & Reliability  
- MySQL data is mounted to `/home/youssef/mysql_data`.  
- A cron job mirrors the data every minute to `/home/youssef/mysql_backup`.  
- A custom watchdog script (`mysql_watchdog.sh`) + systemd unit recreates the DB container if it crash-loops.  
- `run_safe.sh` script builds/pulls images, scans with **Trivy**, and only runs `docker compose up` if vulnerabilities are within policy.  

---

## 🛠️ Technologies  

- **Frontend**: HTML, CSS, JS (served by Nginx)  
- **Backend**: Java 17, Spring Boot, Spring Data JPA  
- **Database**: MySQL (official image)  
- **Cache**: Redis (official image)  
- **Containerization**: Docker & Docker Compose  
- **Security & Ops**:  
  - Trivy (image vulnerability scanning)  
  - Cron (incremental backups)  
  - systemd (MySQL watchdog service)  

---

## ⚙️ Getting Started  

### Prerequisites  
- [Docker](https://docs.docker.com/get-docker/)  
- [Docker Compose](https://docs.docker.com/compose/install/)  
- [Trivy](https://aquasecurity.github.io/trivy/v0.55/getting-started/installation/)  

### 1. Clone the repository  
```bash
git clone https://github.com/<your-username>/<repo-name>.git
cd <repo-name>
```

### 2. Build and run with safe script  
This script builds/pulls all images, scans them with Trivy, and only runs the application if the policy passes.  
```bash
./run_safe.sh
```

### 3. Or run directly with Docker Compose  
```bash
docker compose up -d --build
```

### 4. Access the app  
- Open: [http://localhost:3000](http://localhost:3000)  
- Features:  
  - **Login**: Enter username & password → verifies against DB (with Redis caching).  
  - **Signup**: Create a new account → persists in MySQL → updates Redis cache.  

---

## 📂 Project Structure  

```
.
├── backend/              # Spring Boot source code (Java)
│   └── src/main/resources/application.properties
├── frontend/             # HTML/CSS/JS + nginx.conf
├── docker-compose.yml    # Defines the 4 core services
├── run_safe.sh           # Build/scan/run script with Trivy
├── mysql_watchdog.sh     # MySQL crash loop recovery script
└── systemd/              # systemd unit file for watchdog
```

---

## 🔒 Security & Reliability Features  

- **Environment variables** for DB and Redis configs (no hardcoded secrets in code).  
- **Trivy integration**: scans all images, warns if HIGH vulnerabilities > threshold.  
- **Cron backup**: mirrors MySQL data directory to backup folder every minute.  
- **Watchdog service**: recreates MySQL container if it keeps failing.  
- **2 backend replicas**: load balanced by Nginx for resilience.  
