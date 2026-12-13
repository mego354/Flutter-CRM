# API Reference — WEA Field Sales Rep Management System

Interactive OpenAPI / Swagger UI is available automatically when the backend is running:
- **Swagger UI:** `http://localhost:8000/api/docs/`
- **ReDoc:** `http://localhost:8000/api/redoc/`
- **Raw OpenAPI Schema:** `http://localhost:8000/api/schema/`

All protected endpoints expect a JWT Bearer token in the header:
```http
Authorization: Bearer <access_token>
```

---

## Endpoint Summary

| Category | Method | Endpoint | Description |
|---|---|---|---|
| **Auth** | `POST` | `/api/auth/login/` | Obtain JWT `access` + `refresh` tokens & rep profile |
| **Auth** | `POST` | `/api/auth/refresh/` | Refresh expired access token |
| **Auth** | `GET` | `/api/auth/me/` | Return authenticated user profile |
| **Products** | `GET/POST` | `/api/products/` | List/search products (Admin can create/update) |
| **Products** | `GET/PATCH/DELETE` | `/api/products/<id>/` | Product detail & stock levels |
| **Customers** | `GET/POST` | `/api/customers/` | List/create customers (scoped to assigned rep) |
| **Customers** | `GET/PATCH/DELETE` | `/api/customers/<id>/` | Customer detail, GPS coordinates & receivable balance |
| **Visits** | `GET/POST` | `/api/visits/` | Daily route visits (`?today=1`, `?status=pending`) |
| **Visits** | `POST` | `/api/visits/<id>/check-in/` | Validate & save GPS lat/lng + timestamp + location ping |
| **Visits** | `POST` | `/api/visits/<id>/complete/` | Mark visit completed with notes |
| **Orders** | `GET/POST` | `/api/orders/` | List/create sales orders (atomic stock & balance update) |
| **Orders** | `POST` | `/api/orders/<id>/cancel/` | Atomically cancel order & restore stock/balance |
| **PDF Invoice** | `GET` | `/api/orders/<id>/invoice.pdf` | Download ReportLab PDF invoice (`application/pdf`) |
| **Payments** | `GET/POST` | `/api/payments/` | Record payment collection (atomically reduces receivable) |
| **GPS Tracking** | `POST` | `/api/locations/ping/` | Record live rep GPS ping |
| **GPS Tracking** | `GET` | `/api/locations/` | List rep GPS location logs |
| **Offline Sync** | `POST` | `/api/sync/push/` | Idempotent batch push (visits, orders, payments, locations) |
| **Offline Sync** | `GET` | `/api/sync/pull/` | Pull fresh products, customers, visits, orders & payments |
| **Dashboard** | `GET` | `/api/dashboard/metrics/` | KPIs, Chart.js series, and Leaflet.js GPS map markers |

---

## Sample Payloads

### 1. Login (`POST /api/auth/login/`)
**Request:**
```json
{
  "username": "rep1",
  "password": "rep123"
}
```
**Response (`200 OK`):**
```json
{
  "refresh": "eyJhbGciOiJIUzI1NiIs...",
  "access": "eyJhbGciOiJIUzI1NiIs...",
  "user": {
    "id": 2,
    "username": "rep1",
    "full_name": "أحمد منصور",
    "role": "rep",
    "phone": "01012345678",
    "territory": "شرق القاهرة - مدينة نصر",
    "employee_code": "REP-101"
  }
}
```

### 2. GPS Check-In (`POST /api/visits/1/check-in/`)
**Request:**
```json
{
  "latitude": "30.056150",
  "longitude": "31.330180",
  "notes": "وصلت إلى صيدلية الشفاء"
}
```
**Response (`200 OK`):**
```json
{
  "id": 1,
  "customer": 1,
  "customer_name": "صيدلية الشفاء الحديثة",
  "status": "checked_in",
  "check_in_lat": "30.056150",
  "check_in_lng": "31.330180",
  "check_in_time": "2026-12-13T09:15:00+02:00",
  "notes": "وصلت إلى صيدلية الشفاء"
}
```

### 3. Create Sales Order (`POST /api/orders/`)
Atomically locks product rows, verifies `stock_qty`, deducts inventory, and increments `customer.receivable_balance`.

**Request:**
```json
{
  "customer": 1,
  "visit": 1,
  "discount": "50.00",
  "notes": "طلبية صباحية",
  "client_uuid": "so-local-101-1734072000",
  "items": [
    { "product_id": 1, "quantity": 10 },
    { "product_id": 2, "quantity": 5, "unit_price": "52.00" }
  ]
}
```

### 4. Record Payment Collection (`POST /api/payments/`)
**Request:**
```json
{
  "customer": 1,
  "sales_order": 1,
  "amount": "500.00",
  "payment_method": "cash",
  "notes": "تحصيل نقدي",
  "client_uuid": "pay-local-12-1734072100"
}
```

### 5. Offline Batch Sync Push (`POST /api/sync/push/`)
All items are idempotent via `client_uuid` (retrying the same batch will never duplicate orders or payments).

**Request:**
```json
{
  "visits": [
    {
      "id": 3,
      "status": "checked_in",
      "check_in_lat": "30.091200",
      "check_in_lng": "31.318900",
      "client_uuid": "visit-3-1734072200"
    }
  ],
  "orders": [
    {
      "customer": 1,
      "discount": "0.00",
      "client_uuid": "so-15-1734072210",
      "items": [{ "product_id": 1, "quantity": 4 }]
    }
  ],
  "payments": [
    {
      "customer": 1,
      "order_client_uuid": "so-15-1734072210",
      "amount": "200.00",
      "payment_method": "cash",
      "client_uuid": "pay-15-1734072220"
    }
  ],
  "locations": [
    { "latitude": "30.091200", "longitude": "31.318900", "accuracy": 12.0 }
  ]
}
```

### 6. Download PDF Invoice (`GET /api/orders/1/invoice.pdf`)
Returns `200 OK` with `Content-Type: application/pdf` and `Content-Disposition: attachment; filename="invoice-SO-....pdf"`.
