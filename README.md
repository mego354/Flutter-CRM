# WEA Field Sales Rep Management System
### نظام إدارة مناديب المبيعات الميدانية (Django REST + Flutter Offline-First + Docker)

A complete, graduation-ready **Field Sales Rep Management System** combining a **Django 4.2 + DRF + Admin Dashboard** backend (PostgreSQL, JWT auth, Leaflet.js live GPS map, Chart.js sales analytics, ReportLab PDF invoices) with an **Offline-First Arabic RTL Flutter Mobile App** (`#27BEBE` teal design system, SQLite cache + sync queue, GPS check-ins, and offline/online PDF invoices), containerized with **Docker Compose**.

> **ملخص عربي:** نظام متكامل لإدارة مناديب المبيعات الميدانية في شركات توزيع الأدوية (WEA Pharma)، يضم خادم **Django REST Framework** مع لوحة تحكم ويب تفاعلية (خريطة تتبع مباشر عبر GPS ورسوم بيانية للمبيعات والتحصيلات)، وتطبيق **Flutter** يدعم العمل أوفلاين (SQLite) مع المزامنة التلقائية وتسجيل الوصول الجغرافي (GPS Check-In) وإصدار فواتير PDF، وجاهز للتشغيل بأمر واحد عبر **Docker**.

---

## Project Structure

```text
wea_flutter_app/
├── backend/                    # Django 4.2 + DRF + Admin Dashboard + PDF Invoices
│   ├── config/                 # Settings (PostgreSQL + SQLite fallback), URLs, WSGI
│   ├── core/                   # Models, Atomic Services, ViewSets, Sync, Tests, Seed Command
│   ├── templates/              # Responsive Arabic/English Dashboard & Branded Django Admin
│   ├── static/css/             # #27BEBE Teal Admin Stylesheet
│   ├── Dockerfile              # Python 3.12-slim + Gunicorn + WhiteNoise
│   ├── entrypoint.sh           # Auto-migrate, seed_demo_data, collectstatic, Gunicorn
│   └── requirements.txt
├── mobile/                     # Flutter App (Arabic RTL, #27BEBE UI, SQLite, JWT, GPS, Sync, PDF)
│   ├── lib/
│   │   ├── db/                 # Local SQLite v2 schema (ERP + daily_visits + sync_queue)
│   │   ├── services/           # ApiConfig, AuthService (JWT), LocationService, SyncService, InvoicePdfService
│   │   ├── features/           # Auth, Visits (GPS), Dashboard, Inventory, Sales, Purchases, Contacts, Reports
│   │   ├── theme/              # #27BEBE Design System & Cairo Typography
│   │   └── widgets/            # AppShell (with Live Sync Pill), KPI Cards, Badges, Drawers
│   └── test/                   # ERP business logic & offline sync/GPS/PDF tests
├── docs/                       # Architecture, API Reference, Deployment & Codebase Docs
├── docker-compose.yml          # PostgreSQL 16 + Django (Gunicorn) one-command stack
├── .env.example                # Environment variables template
└── README.md
```

---

## Tech Stack

| Layer | Technology | Purpose |
|---|---|---|
| **Backend API** | Django 4.2, Django REST Framework, SimpleJWT | REST API, Role-based Auth (Admin / Rep), Atomic Transactions |
| **API Docs** | `drf-spectacular` (OpenAPI 3 / Swagger UI) | Interactive API documentation at `/api/docs/` |
| **Admin Dashboard** | Django Templates, Leaflet.js, Chart.js, WhiteNoise | Live GPS Tracking Map, Sales Analytics Charts, Master Data Admin |
| **Database** | PostgreSQL 16 (Docker) / SQLite (Local & Tests) | Relational storage with atomic stock & receivable updates |
| **PDF Invoices** | ReportLab (Backend) + `pdf`/`printing` (Flutter) | Downloadable branded PDF invoices online & offline |
| **Mobile App** | Flutter 3.x, `sqflite`, `geolocator`, `connectivity_plus`, `http` | Arabic RTL `#27BEBE` UI, Offline-First Sync, GPS Check-In |
| **Deployment** | Docker, Docker Compose, Gunicorn | Reproducible one-command deployment |

---

## Quick Start (One-Command Docker Backend)

1. Copy the environment template (optional — sensible defaults are built in):
   ```powershell
   Copy-Item .env.example .env
   ```
2. Build and launch PostgreSQL + Django backend:
   ```powershell
   docker compose up --build
   ```
   On startup, the `web` container automatically waits for PostgreSQL health, runs `migrate`, executes `seed_demo_data` (idempotently), collects static files, and starts Gunicorn on port `8000`.

3. Open the web interfaces:
   - **Live Admin Dashboard (Map + Charts):** `http://localhost:8000/dashboard/`
   - **Django Admin (Master Data):** `http://localhost:8000/admin/`
   - **Swagger API Docs:** `http://localhost:8000/api/docs/`

### Alternative: Run Backend Locally Without Docker (SQLite)
```powershell
cd backend
.\.venv\Scripts\python.exe manage.py migrate
.\.venv\Scripts\python.exe manage.py seed_demo_data
.\.venv\Scripts\python.exe manage.py runserver 0.0.0.0:8000
```

---

## Running the Flutter Mobile App (`mobile/`)

```powershell
cd mobile
flutter pub get
flutter run
```

### Configuring the Backend API URL
On the Flutter **Login Screen**, tap **"إعدادات عنوان الخادم (API URL)"** to set the backend URL:
- **Android Emulator:** `http://10.0.2.2:8000` *(default on Android)*
- **Windows Desktop / Chrome Web:** `http://127.0.0.1:8000` *(default on Web/Desktop)*
- **Physical Phone on Same Wi-Fi:** `http://<YOUR_PC_LAN_IP>:8000` (e.g. `http://192.168.1.15:8000`)

You can also tap **"المتابعة بالوضع المحلي (أوفلاين)"** to test all offline features without a running server.

---

## Default Demo Credentials

| Role | Username | Password | Access |
|---|---|---|---|
| **Admin** | `admin` | `admin123` | `/admin/`, `/dashboard/`, Full API |
| **Field Sales Rep 1** | `rep1` | `rep123` | Flutter Mobile App (East Cairo / Nasr City) |
| **Field Sales Rep 2** | `rep2` | `rep123` | Flutter Mobile App (Giza / Mohandessin) |

---

## Documentation
- [**API Reference & Sample Payloads**](docs/API_REFERENCE.md)
- [**System Architecture, Offline Sync & GPS Flow**](docs/ARCHITECTURE.md)
- [**Docker Deployment & Troubleshooting Guide**](docs/DEPLOYMENT.md)
- [**Mobile Codebase Reading Guide**](docs/CODE_ARCHITECTURE.md)
- [**Local SQLite ERP Business Logic Reference**](docs/DATABASE_AND_BUSINESS_LOGIC.md)
