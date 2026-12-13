# Database Schema & Business Logic Reference

## 1. SQLite Schema Overview (14 Tables)

Foreign keys are enabled on every connection (`PRAGMA foreign_keys = ON`).

| Domain | Tables | Key Relationships |
|---|---|---|
| **Inventory & Catalog** | `products`, `inventory_stock`, `inventory_memos`, `inventory_memo_items` | `inventory_stock.product_id → products.id (1:1)`, `inventory_memo_items.memo_id → inventory_memos.id (CASCADE)` |
| **Contacts** | `contacts` | Stores `is_customer`, `is_supplier`, `status`, `credit_limit`, `receivable_balance`, `payable_balance` |
| **Sales** | `sales_orders`, `sales_order_items`, `sales_payments`, `sales_returns`, `sales_return_items` | `sales_orders.customer_id → contacts.id (RESTRICT)`, `sales_orders.memo_id → inventory_memos.id` |
| **Purchases** | `purchase_orders`, `purchase_order_items`, `purchase_payments`, `purchase_returns`, `purchase_return_items` | `purchase_orders.supplier_id → contacts.id (RESTRICT)`, `purchase_orders.memo_id → inventory_memos.id` |

---

## 2. Exact Business Rules & Formulas

### A. Weighted Average Cost (WAC)
Executed in `InventoryService.applyInwardInTxn(txn, productId, qty, unitCost)`:
- `newQty = oldQty + qty`
- If `unitCost > 0` and `newQty > 0`:
  $$\text{newCost} = \text{round}\left(\frac{\text{oldQty} \times \text{oldCost} + \text{qty} \times \text{unitCost}}{\text{newQty}},\ 2\right)$$
- If `unitCost == 0` (e.g., order cancellation, sales return restock, memo reversal), `product_cost` is **preserved unchanged** so WAC is never diluted.

### B. Order Totals Formula (Sales & Purchases)
For each line item:
- `gross = qty * unitPrice`
- `itemDiscount = gross * (discountPercentage / 100)`
- `afterDiscount = gross - itemDiscount`
- `tax = afterDiscount * (taxPercentage / 100)`
- `lineTotal = afterDiscount + tax`

Order header:
- `grandTotal = max(0, subtotal - (itemsDiscount + extraDiscount)) + taxTotal + shippingFees`

### C. Remaining Balance & Derived Payment Status
- `remainingBalance = 0` if `status == 'cancelled'`, else `max(0, grandTotal - sum(payments) - sum(returns))`.
- Derived badge:
  - `cancelled` → `ملغى`
  - `remainingBalance <= 0.009` → `paid` (`مدفوع` / `مسدد`)
  - `paidAmount > 0 || returnedAmount > 0` → `partial` (`جزئي`)
  - otherwise → `unpaid` (`غير مدفوع` / `غير مسدد`)

### D. Transactional Invariants

| Operation | Validations | Atomic Side Effects |
|---|---|---|
| **Create Sale** | `customer.is_customer == 1 && status == 'customer'`; `qty_on_hand >= qty` | Deduct stock → create system `outward` memo → `receivable_balance += grand_total` |
| **Edit Sale (Net-Delta)** | Not cancelled; customer unchanged if payments/returns exist; `newGrandTotal >= totalPaid`; `newQty >= returnedQty`; `qty_on_hand + oldQty >= newQty` | Apply `(newQty - oldQty)` stock delta → adjust `receivable_balance` by `(newGrandTotal - oldGrandTotal)` |
| **Cancel Sale** | No linked payments or returns | Restore stock (no WAC dilution) → mark memo `reversed` → `receivable_balance -= grand_total` → `status = 'cancelled'` |
| **Sales Payment** | `amount > 0`; customer not `inactive`; if order-linked: `amount <= order.remainingBalance` | Insert `sales_payments` → `receivable_balance -= amount` |
| **Sales Return** | Parent order not cancelled; `qty <= origQty - prevReturned` | Restock **ONLY** `condition == 'resalable'` (`damaged` skips stock) → `receivable_balance -= returnTotal` |
| **Create Purchase** | `supplier.is_supplier == 1 && status != 'inactive'` | Add stock + recalculate **WAC** → create system `inward` memo → `payable_balance += grand_total` |
| **Edit Purchase (Net-Delta)** | Not cancelled; supplier unchanged if payments/returns exist; `newGrandTotal >= totalPaid`; `newQty >= returnedQty`; `qty_on_hand >= abs(delta)` on reductions | Apply stock delta (blend WAC on additions) → adjust `payable_balance` |
| **Cancel Purchase** | No linked payments or returns; `qty_on_hand >= order_qty` | Deduct stock → mark memo `reversed` → `payable_balance -= grand_total` → `status = 'cancelled'` |
| **Purchase Payment** | `amount > 0`; supplier not `inactive`; if order-linked: `amount <= order.remainingBalance` | Insert `purchase_payments` → `payable_balance -= amount` |
| **Purchase Return** | Parent order not cancelled; `qty <= origQty - prevReturned`; `qty_on_hand >= qty` | Deduct stock via `outward` memo → `payable_balance -= returnTotal` |
| **Reverse Manual Memo** | `linked_type == 'manual'` and `status == 'applied'` (system memos blocked); if inward reversal, `qty_on_hand >= qty` | Undo stock delta → `status = 'reversed'` |

---

## 3. Unit Test Coverage (`test/erp_business_logic_test.dart`)

Run with `flutter test`:
1. Purchase stock addition + Weighted Average Cost (WAC) calculation + supplier payable balance.
2. Sales rejection of `lead`/`inactive` customers and atomic rollback on insufficient stock.
3. Sales net-delta edit: order-aware stock check + `newGrandTotal >= totalPaid` enforcement.
4. Sales return: `resalable` restocks vs. `damaged` skips stock + order-linked payment cap + derived `paid` status.
5. Manual memo reversal + Inventory Report aggregate verification.
