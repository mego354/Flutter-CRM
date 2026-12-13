# Deployment Guide — WEA Field Sales Rep Management System

## 1. Prerequisites
- **Docker** & **Docker Compose v2** (`docker compose version`)
- **Flutter SDK 3.24+** (for building/running the mobile app)

---

## 2. One-Command Docker Deployment

From the project root (`wea_flutter_app/`):

```powershell
# 1. Create your .env file from the template
Copy-Item .env.example .env

# 2. Build and start PostgreSQL + Django (Gunicorn)
docker compose up --build -d

# 3. Verify container health and logs
docker compose ps
docker compose logs -f web
```

### Verify Endpoints
- Admin Dashboard: `http://localhost:8000/dashboard/`
- Django Admin: `http://localhost:8000/admin/`
- Swagger UI: `http://localhost:8000/api/docs/`

---

## 3. Environment Variables (`.env`)

| Variable | Default | Description |
|---|---|---|
| `DEBUG` | `False` | Set `True` only for local debugging |
| `SECRET_KEY` | *(change in prod)* | Django cryptographic secret key |
| `ALLOWED_HOSTS` | `localhost,127.0.0.1,10.0.2.2,0.0.0.0` | Comma-separated allowed hostnames |
| `CORS_ALLOWED_ORIGINS` | `http://localhost:8000,...` | Allowed browser origins for CORS |
| `POSTGRES_DB` | `wea_field_sales` | PostgreSQL database name |
| `POSTGRES_USER` | `wea_user` | PostgreSQL username |
| `POSTGRES_PASSWORD` | `wea_secret_pass` | PostgreSQL password |
| `WEB_PORT` | `8000` | Host port exposed by the `web` container |
| `GUNICORN_WORKERS` | `3` | Number of Gunicorn worker processes |

---

## 4. Database Backup & Restore

### Backup PostgreSQL
```powershell
docker compose exec -T db pg_dump -U wea_user wea_field_sales > backup_$(Get-Date -Format yyyyMMdd_HHmm).sql
```

### Restore PostgreSQL
```powershell
Get-Content backup.sql | docker compose exec -T db psql -U wea_user -d wea_field_sales
```

### Reset Everything (Clean Demo State)
```powershell
docker compose down -v
docker compose up --build -d
```

---

## 5. Troubleshooting

1. **Docker Desktop not running on Windows:**
   - Error: `open //./pipe/dockerDesktopLinuxEngine: The system cannot find the file specified.`
   - Fix: Start **Docker Desktop**, wait until the engine shows "Running", then re-run `docker compose up --build -d`.
2. **Android Emulator cannot reach `localhost:8000`:**
   - Inside Android Emulator, `localhost` points to the emulator itself. Use `http://10.0.2.2:8000` (already the default in `ApiConfig` on Android).
3. **Physical Android device cannot reach backend:**
   - Ensure the phone and PC are on the same Wi-Fi network, allow TCP port `8000` in Windows Firewall, and enter `http://<PC_LAN_IP>:8000` in the Login screen's **API URL** setting.
4. **Re-seeding demo users/data manually:**
   ```powershell
   docker compose exec web python manage.py seed_demo_data
   ```
