# Code Architecture & How to Read This Codebase (100% Guide)

This document explains how `wea_flutter_app` is structured, why every architectural choice was made, and the exact order to read the source files so you understand **100% of the code**.

---

## 1. Architectural Philosophy

The app intentionally avoids heavy frameworks (`bloc`, `riverpod`, `freezed`, `build_runner`, Clean Architecture multi-layer abstractions) in favor of a **flat, 3-layer feature-first architecture**:

```text
┌────────────────────────────────────────────────────────┐
│  UI Layer (Screens & Shared Widgets)                   │
│  StatefulWidget screens call Service methods directly  │
│  and reload local state after mutations.               │
└──────────────────────────┬─────────────────────────────┘
                           │ calls async methods
                           ▼
┌────────────────────────────────────────────────────────┐
│  Service Layer (*_service.dart)                        │
│  All business rules, validations, WAC math, and        │
│  multi-table updates wrapped in db.transaction(...)    │
└──────────────────────────┬─────────────────────────────┘
                           │ SQL queries / inserts
                           ▼
┌────────────────────────────────────────────────────────┐
│  Database Layer (lib/db/app_database.dart)             │
│  Single SQLite database (sqflite / FFI / Web WASM)     │
│  with PRAGMA foreign_keys = ON                         │
└────────────────────────────────────────────────────────┘
```

### Why This Works So Well Here
- **Single source of truth:** Because the database is local SQLite on the device, there is no remote cache invalidation or complex async stream synchronization needed.
- **Atomic safety:** Every mutating operation (creating/editing/cancelling an order, recording a payment, processing a return, reversing a memo) runs inside `db.transaction((txn) async { ... })`. If any validation fails mid-way, SQLite rolls back **everything** automatically.
- **Easy to trace:** To trace any button press, you only jump **one level** from the screen widget into its feature's `*_service.dart`.

---

## 2. Complete Directory & File Map

```text
lib/
├── main.dart                          # App entry, RTL MaterialApp, _HomeHost navigation & DB init
├── theme/
│   └── app_theme.dart                 # AppColors (exact hex tokens) + AppTheme (Cairo + monospace)
├── utils/
│   └── formatters.dart                # EGP money/qty formatters, normalizeArabic(), Sat–Fri DateRangeValue
├── db/
│   ├── app_database.dart              # Singleton SQLite connection + 14-table schema v1 + test hook
│   ├── db_factory_init_io.dart        # Desktop (Windows/Linux) FFI + Mobile default sqflite init
│   ├── db_factory_init_web.dart       # Chrome/Edge WebAssembly (databaseFactoryFfiWeb) init
│   └── seed_data.dart                 # First-run Arabic demo data (runs only when DB is empty)
├── widgets/                           # Reusable UI components matching WEA ERP mobile UI
│   ├── app_shell.dart                 # Top AppBar, 288dp RTL Drawer, 5-tab BottomNav, #27BEBE FAB + Sheet
│   ├── kpi_card.dart                  # 2-up (mobile) / 4-up (wide) KPI stat card grid
│   ├── status_badge.dart              # Semantic pills (success/warning/danger/info/neutral/purple)
│   ├── data_table_card.dart           # 16dp white horizontal-scroll DataTable + more_vert action sheet
│   ├── line_item_card.dart            # Stacked mobile item card used in Sales, Purchases & Memo forms
│   ├── search_select_sheet.dart       # Arabic-normalized searchable modal bottom sheet
│   ├── filter_drawer.dart             # Slide-over filter panel + active removable filter chips bar
│   ├── confirm_dialog.dart            # Centered 16dp delete/cancel confirmation modal
│   └── app_toast.dart                 # Floating SnackBar toasts + EmptyStateWidget
└── features/
    ├── dashboard/
    │   └── dashboard_screen.dart      # Date preset chips, 6 KPIs, recent Sales & Purchases lists
    ├── contacts/
    │   ├── contact_models.dart        # Contact, ContactLedgerEvent
    │   ├── contact_service.dart       # CRUD, sales/purchase eligibility queries, combined history
    │   ├── contacts_list_screen.dart  # KPIs, Cards/Table toggle, search, status filter
    │   ├── contact_detail_screen.dart # Profile card, balances, credit warning, history list
    │   └── contact_form_screen.dart   # Create/Edit contact form
    ├── inventory/
    │   ├── inventory_models.dart      # Product, InventoryMemo, InventoryMemoItem
    │   ├── inventory_service.dart     # Product CRUD + shared static stock/WAC/memo txn helpers
    │   ├── inventory_screen.dart      # 3-segment tabs: Stock, Products, Memos
    │   ├── product_form_screen.dart   # Create/Edit product form
    │   └── memo_form_screen.dart      # Create manual Inward/Outward memo
    ├── sales/
    │   ├── sales_models.dart          # SalesOrder, SalesOrderItem, SalesPayment, SalesReturn
    │   ├── sales_service.dart         # Atomic create, net-delta edit, cancel, capped payment, return
    │   ├── sales_list_screen.dart     # KPIs, search, filter drawer, horizontal-scroll orders table
    │   ├── sales_detail_screen.dart   # Order summary, inline Payment & Return bottom sheets
    │   └── sales_form_screen.dart     # Create/Edit sales order with stacked LineItemCard rows
    ├── purchases/
    │   ├── purchase_models.dart       # PurchaseOrder, PurchaseOrderItem, PurchasePayment, PurchaseReturn
    │   ├── purchase_service.dart      # Atomic create + WAC, net-delta edit, cancel, payment, return
    │   ├── purchases_list_screen.dart # Mirrors Sales list layout
    │   ├── purchase_detail_screen.dart# Order summary, inline Supplier Payment & Return bottom sheets
    │   └── purchase_form_screen.dart  # Create/Edit purchase order
    └── reports/
        ├── reports_service.dart       # Pure SQLite aggregate queries for Dashboard & 4 Reports
        ├── reports_hub_screen.dart    # 4 report launcher cards
        └── report_detail_screen.dart  # Shared report runner with period chips, KPIs & tables
```

---

## 3. How to Read & Understand 100% of the Code (Step-by-Step Order)

Follow this exact **6-step reading path** — each file builds directly on the previous one:

### Step 1: Boot & Design Foundation (~5 mins)
1. **`lib/main.dart`**: See how `WeaErpApp` enforces `Locale('ar')` + `TextDirection.rtl`, boots `_HomeHost` immediately, runs `seedInitialDataIfEmpty()`, and switches between the 6 `AppSection` tabs inside `AppShell`.
2. **`lib/theme/app_theme.dart`**: See every color hex token (`AppColors`) and the light `ThemeData` (`Cairo` font + `AppTheme.monoStyle` for tabular numbers).
3. **`lib/utils/formatters.dart`**: See `formatMoney()`, `formatQty()`, `normalizeArabic()` (for forgiving Arabic search), and `DateRangeValue.fromPreset()` (Saturday–Friday week math).

### Step 2: Database Layer (~5 mins)
4. **`lib/db/app_database.dart`**: Read `_createSchema(db)` top-to-bottom. All 14 tables, `CHECK` constraints, and `FOREIGN KEY` rules live in this single file. Also notice `openForTesting(Database db)` — that's how unit tests inject an in-memory SQLite DB.
5. **`lib/db/db_factory_init_io.dart` & `db_factory_init_web.dart`**: Conditional import (`if (dart.library.js_interop)`) that selects WebAssembly SQLite on Chrome/Edge, FFI on Windows/Linux, and native `sqflite` on Android/iOS.
6. **`lib/db/seed_data.dart`**: Shows real end-to-end calls to `ContactService`, `InventoryService`, `PurchaseService`, and `SalesService`. Reading this file is the fastest way to see how the services fit together!

### Step 3: Shared UI Building Blocks (~5 mins)
7. **`lib/widgets/app_shell.dart`**: Understand the global chrome (AppBar, Drawer, 5-tab BottomNav, Quick-Add FAB sheet).
8. Skim `kpi_card.dart`, `status_badge.dart`, `data_table_card.dart`, `line_item_card.dart`, `search_select_sheet.dart`, and `filter_drawer.dart`. Every feature screen is composed almost entirely from these 6 widgets.

### Step 4: Core Domain Services (~10 mins)
Read the services in dependency order:
9. **`lib/features/contacts/contact_service.dart`**: Simple CRUD + `listSalesEligibleCustomers()` (`is_customer=1 AND status='customer'`) and `listPurchaseEligibleSuppliers()`.
10. **`lib/features/inventory/inventory_service.dart`**: **Critical file.** Pay special attention to the 3 static transactional helpers at the bottom:
    - `applyInwardInTxn(txn, productId, qty, unitCost)` — adds stock and updates WAC when `unitCost > 0`.
    - `applyOutwardInTxn(txn, productId, qty)` — validates `qty_on_hand >= qty` and deducts stock.
    - `createMemoInTxn(...)` — aggregates duplicate product lines, applies stock changes, and writes `inventory_memos` + `inventory_memo_items`.
    - Both `SalesService` and `PurchaseService` reuse these exact helpers inside their own transactions!
11. **`lib/features/sales/sales_service.dart`**: Read `createOrder`, `updateOrder` (net-delta stock & balance math), `cancelOrder`, `recordPayment` (order remaining cap), and `createReturn` (`resalable` vs. `damaged`).
12. **`lib/features/purchases/purchase_service.dart`**: Mirror of `SalesService`, except purchases flow **inward** (updating WAC) and affect `contacts.payable_balance`.
13. **`lib/features/reports/reports_service.dart`**: Read-only SQLite `SUM`/`COUNT`/`GROUP BY` queries powering the Dashboard and all 4 Reports.

### Step 5: Feature Screens (~5 mins)
Every module follows the exact same UI pattern:
- **`*_list_screen.dart`**: `RefreshIndicator` → Header + CTA → `KpiGrid` → Search + Filter Drawer → `ActiveFilterChipsBar` → `DataTableCard` (or cards) with `showRowActionSheet`.
- **`*_detail_screen.dart`**: Header card with action buttons → `KpiGrid` → Items list → Linked Payments & Returns lists (with inline modal bottom sheets for recording payments/returns).
- **`*_form_screen.dart`**: Header card (`showSearchSelectSheet` for Contact + date pickers) → dynamic `List<DraftLineItem>` rendered via `LineItemCard` → Totals summary card → bottom Cancel/Save buttons.

### Step 6: Unit Tests (Verification of Every Invariant)
14. **`test/erp_business_logic_test.dart`**: Read all 5 tests to see every critical business rule verified against real in-memory SQLite.

---

## 4. Key Patterns & Conventions

- **No State Management Magic:** Screens hold their own `List<T>`, `_loading`, and filter fields inside `State<T>`. Calling `reload()` re-queries local SQLite (which takes < 2ms) and calls `setState()`.
- **Derived Payment Status (Never Stored Manually):** `SalesOrder.derivedPaymentStatus` and `PurchaseOrder.derivedPaymentStatus` are computed dynamically from `remainingBalance = max(0, grandTotal - paidAmount - returnedAmount)`. It is impossible for a status badge to drift out of sync with actual payments/returns.
- **Order-Aware Editing:** When editing a Sales Order in `SalesFormScreen`, each line item's displayed available stock is `currentQtyOnHand + ownOrderQty`, matching `SalesService.updateOrder`'s net-delta calculation (`delta = newQty - oldQty`).
- **Safe Refresh After Navigation:** Whenever a screen pushes a Form or Detail screen (`await Navigator.of(context).push<bool>(...)`), it calls `await reload()` upon returning so KPIs, stock, and balances always reflect the latest transaction.

---

## 5. How to Extend the App Safely

- **Adding a new field to a model:**
  1. Add the column in `AppDatabase._createSchema` (and bump `version` + add `onUpgrade` if preserving existing user DBs).
  2. Map it in `*_models.dart` (`fromMap`) and `*_service.dart` (`insert`/`update`).
  3. Add the input/display widget in `*_form_screen.dart` and `*_detail_screen.dart`.
- **Adding a new Report:**
  1. Add a summary class and query method in `lib/features/reports/reports_service.dart`.
  2. Add a new enum value to `ReportType` in `report_detail_screen.dart` and a card entry in `reports_hub_screen.dart`.
- **Testing changes:** Always add or update a test in `test/erp_business_logic_test.dart` and run `flutter analyze && flutter test`.
