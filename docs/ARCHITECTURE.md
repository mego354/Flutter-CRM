# System Architecture — WEA Field Sales Rep Management System

## 1. High-Level Architecture

```mermaid
flowchart LR
    subgraph Mobile["Flutter Mobile App (Offline-First)"]
        UI["Arabic RTL UI (#27BEBE)"]
        SQLite["Local SQLite Cache + sync_queue"]
        GPS["Geolocator GPS Service"]
        Sync["SyncService + Connectivity"]
        PDFMob["Offline/Online PDF Invoice"]
        UI --> SQLite
        UI --> GPS
        UI --> PDFMob
        SQLite <--> Sync
    end

    subgraph Backend["Django 4.2 + DRF (Docker / Gunicorn)"]
        API["REST API + SimpleJWT"]
        Services["Atomic Domain Services"]
        PDFSrv["ReportLab PDF Generator"]
        Dash["Admin Web Dashboard (Leaflet + Chart.js)"]
        PG[("PostgreSQL 16")]
        API --> Services --> PG
        API --> PDFSrv --> PG
        Dash --> PG
    end

    Sync -- "HTTPS / JWT (push & pull)" --> API
    GPS -- "Check-In & Location Pings" --> API
```

---

## 2. Core Data Model (`backend/core/models.py`)

- **`User` (Custom `AbstractUser`):** Supports `admin` and `rep` roles, `phone`, `territory`, and `employee_code`.
- **`Product`:** `sku`, `name`, `category`, `retail_price`, `cost_price`, `stock_qty`, `low_stock_threshold`, `is_active`.
- **`Customer`:** `code`, `name`, `phone`, `address`, `latitude`, `longitude`, `credit_limit`, `receivable_balance`, `assigned_rep`.
- **`Visit`:** `rep`, `customer`, `scheduled_date`, `status` (`pending` | `checked_in` | `completed` | `missed`), `check_in_lat`, `check_in_lng`, `check_in_time`, `completed_at`, `notes`, `client_uuid`.
- **`SalesOrder` & `SalesOrderItem`:** `order_number`, `rep`, `customer`, `visit` (optional), `subtotal`, `discount`, `total`, `paid_amount`, `status` (`confirmed` | `cancelled`), `client_uuid`.
  - **Atomic Integrity:** `create_sales_order()` runs inside `transaction.atomic()` with `select_for_update()` on `Product` and `Customer` rows, preventing overselling and guaranteeing `receivable_balance` consistency.
- **`PaymentCollection`:** `receipt_number`, `rep`, `customer`, `sales_order` (optional), `amount`, `payment_method`, `client_uuid`, `collected_at`.
  - **Atomic Integrity:** `create_payment_collection()` validates order remaining balance and atomically updates `sales_order.paid_amount` and `customer.receivable_balance`.
- **`RepLocationLog`:** `rep`, `latitude`, `longitude`, `accuracy`, `timestamp` — feeds the live Leaflet.js map on `/dashboard/`.

---

## 3. Offline-First Sync Flow

Field sales reps frequently visit pharmacies in basements or areas with weak cellular signal. The Flutter app is designed so **every action works instantaneously offline**:

1. **Local Commit First:**
   - Creating a Sales Order, recording a Payment Collection, checking in to a Visit, or sending a GPS ping writes immediately to local SQLite (`sales_orders`, `sales_payments`, `daily_visits`).
   - Simultaneously, `SyncService.enqueue()` appends a JSON payload with a unique `client_uuid` to the local `sync_queue` table (`status = 'pending'`).
   - The AppBar status pill updates immediately to show pending items (e.g., `أوفلاين (2)`).
2. **Automatic & Manual Reconciliation:**
   - `connectivity_plus` listens for network recovery and automatically triggers `SyncService.syncNow()`. Reps can also tap the AppBar Sync Pill at any time.
   - **Push Phase (`POST /api/sync/push/`):** Sends all pending visits, orders, payments, and GPS pings in one batch. The Django backend deduplicates using `client_uuid`, so network retries never create duplicate invoices or double-deduct stock.
   - **Pull Phase (`GET /api/sync/pull/`):** Downloads updated Products (latest prices & stock), Customers (latest credit limits & balances), and Daily Visits, upserting them into SQLite.

---

## 4. GPS Check-In & Live Tracking Flow

1. On the **Daily Route / Visits (`الزيارات`)** screen, the rep taps **"تسجيل وصول GPS"** for a scheduled customer.
2. `LocationService` requests location permissions and reads coordinates via `geolocator` (with a graceful Cairo demo fallback on desktop/emulators without GPS hardware).
3. If online, the app calls `POST /api/visits/<id>/check-in/` directly; if offline, it queues the check-in in `sync_queue`.
4. The backend updates the `Visit` record (`status = 'checked_in'`, `check_in_lat`, `check_in_lng`, `check_in_time`) and inserts a `RepLocationLog` row.
5. On `/dashboard/`, the Admin's **Leaflet.js Live Map** displays:
   - **Teal markers:** Each rep's latest GPS position + timestamp.
   - **Blue markers:** Customer pharmacy locations.
   - **Green markers:** Recent GPS check-ins.
