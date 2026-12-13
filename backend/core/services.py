"""
Atomic domain services for Sales Orders, Payment Collections, and PDF Invoices.
"""
from decimal import Decimal
from io import BytesIO
from typing import Iterable, Optional

from django.core.exceptions import ValidationError
from django.db import transaction
from django.utils import timezone
from reportlab.lib import colors
from reportlab.lib.pagesizes import A4
from reportlab.lib.units import mm
from reportlab.platypus import Paragraph, SimpleDocTemplate, Spacer, Table, TableStyle
from reportlab.lib.styles import getSampleStyleSheet, ParagraphStyle

from .models import (
    Customer,
    PaymentCollection,
    Product,
    SalesOrder,
    SalesOrderItem,
    User,
    Visit,
)


@transaction.atomic
def create_sales_order(
    *,
    rep: User,
    customer: Customer,
    items_data: Iterable[dict],
    visit: Optional[Visit] = None,
    discount: Decimal = Decimal("0.00"),
    notes: str = "",
    client_uuid: Optional[str] = None,
    created_at=None,
) -> SalesOrder:
    """
    Atomically validates and deducts product stock, creates SalesOrder + items,
    and increments customer.receivable_balance.
    Idempotent on client_uuid for offline mobile sync.
    """
    if client_uuid:
        existing = SalesOrder.objects.filter(client_uuid=client_uuid).first()
        if existing:
            return existing

    items_list = list(items_data)
    if not items_list:
        raise ValidationError("A sales order must contain at least one item.")

    discount = Decimal(str(discount or "0.00")).quantize(Decimal("0.01"))
    if discount < Decimal("0.00"):
        raise ValidationError("Discount cannot be negative.")

    product_ids = [int(i["product_id"]) for i in items_list]
    products_map = {
        p.id: p
        for p in Product.objects.select_for_update().filter(id__in=product_ids)
    }

    # Aggregate requested qty per product to validate stock accurately
    requested_qty: dict[int, int] = {}
    for entry in items_list:
        pid = int(entry["product_id"])
        qty = int(entry["quantity"])
        if qty <= 0:
            raise ValidationError("Item quantity must be at least 1.")
        if pid not in products_map:
            raise ValidationError(f"Product ID {pid} does not exist.")
        requested_qty[pid] = requested_qty.get(pid, 0) + qty

    for pid, total_qty in requested_qty.items():
        product = products_map[pid]
        if product.stock_qty < total_qty:
            raise ValidationError(
                f"Insufficient stock for '{product.name}' (available: {product.stock_qty}, requested: {total_qty})."
            )

    # Lock customer row before mutating receivable balance
    customer = Customer.objects.select_for_update().get(pk=customer.pk)

    subtotal = Decimal("0.00")
    prepared_items = []
    for entry in items_list:
        pid = int(entry["product_id"])
        product = products_map[pid]
        qty = int(entry["quantity"])
        unit_price = Decimal(
            str(entry.get("unit_price") if entry.get("unit_price") is not None else product.retail_price)
        ).quantize(Decimal("0.01"))
        line_total = (Decimal(qty) * unit_price).quantize(Decimal("0.01"))
        subtotal += line_total
        prepared_items.append((product, qty, unit_price, line_total))

    if discount > subtotal:
        raise ValidationError("Discount cannot exceed order subtotal.")

    total = (subtotal - discount).quantize(Decimal("0.01"))

    order = SalesOrder.objects.create(
        rep=rep,
        customer=customer,
        visit=visit,
        subtotal=subtotal,
        discount=discount,
        total=total,
        paid_amount=Decimal("0.00"),
        status=SalesOrder.Status.CONFIRMED,
        notes=notes or "",
        client_uuid=client_uuid,
        created_at=created_at or timezone.now(),
    )

    for product, qty, unit_price, line_total in prepared_items:
        SalesOrderItem.objects.create(
            order=order,
            product=product,
            quantity=qty,
            unit_price=unit_price,
            line_total=line_total,
        )
        product.stock_qty -= qty
        product.save(update_fields=["stock_qty", "updated_at"])

    customer.receivable_balance = (customer.receivable_balance + total).quantize(Decimal("0.01"))
    customer.save(update_fields=["receivable_balance", "updated_at"])

    return order


@transaction.atomic
def cancel_sales_order(order: SalesOrder) -> SalesOrder:
    """Atomically cancels a confirmed order, restores stock, and reverses unpaid receivables."""
    order = SalesOrder.objects.select_for_update().get(pk=order.pk)
    if order.status == SalesOrder.Status.CANCELLED:
        return order

    for item in order.items.select_related("product").all():
        product = Product.objects.select_for_update().get(pk=item.product_id)
        product.stock_qty += item.quantity
        product.save(update_fields=["stock_qty", "updated_at"])

    customer = Customer.objects.select_for_update().get(pk=order.customer_id)
    unpaid = order.remaining_amount
    customer.receivable_balance = max(
        Decimal("0.00"),
        (customer.receivable_balance - unpaid).quantize(Decimal("0.01")),
    )
    customer.save(update_fields=["receivable_balance", "updated_at"])

    order.status = SalesOrder.Status.CANCELLED
    order.save(update_fields=["status", "updated_at"])
    return order


@transaction.atomic
def create_payment_collection(
    *,
    rep: User,
    customer: Customer,
    amount: Decimal,
    payment_method: str = PaymentCollection.PaymentMethod.CASH,
    sales_order: Optional[SalesOrder] = None,
    notes: str = "",
    client_uuid: Optional[str] = None,
    collected_at=None,
) -> PaymentCollection:
    """
    Atomically records a PaymentCollection and deducts from customer.receivable_balance
    (and updates sales_order.paid_amount if linked to an order).
    Idempotent on client_uuid.
    """
    if client_uuid:
        existing = PaymentCollection.objects.filter(client_uuid=client_uuid).first()
        if existing:
            return existing

    amount = Decimal(str(amount)).quantize(Decimal("0.01"))
    if amount <= Decimal("0.00"):
        raise ValidationError("Payment amount must be greater than zero.")

    customer = Customer.objects.select_for_update().get(pk=customer.pk)

    if sales_order is not None:
        sales_order = SalesOrder.objects.select_for_update().get(pk=sales_order.pk)
        if sales_order.customer_id != customer.id:
            raise ValidationError("Sales order does not belong to the specified customer.")
        if sales_order.status == SalesOrder.Status.CANCELLED:
            raise ValidationError("Cannot record payment against a cancelled order.")
        if amount > sales_order.remaining_amount:
            raise ValidationError(
                f"Payment amount ({amount}) exceeds remaining order balance ({sales_order.remaining_amount})."
            )
        sales_order.paid_amount = (sales_order.paid_amount + amount).quantize(Decimal("0.01"))
        sales_order.save(update_fields=["paid_amount", "updated_at"])

    payment = PaymentCollection.objects.create(
        rep=rep,
        customer=customer,
        sales_order=sales_order,
        amount=amount,
        payment_method=payment_method or PaymentCollection.PaymentMethod.CASH,
        notes=notes or "",
        client_uuid=client_uuid,
        collected_at=collected_at or timezone.now(),
    )

    customer.receivable_balance = max(
        Decimal("0.00"),
        (customer.receivable_balance - amount).quantize(Decimal("0.01")),
    )
    customer.save(update_fields=["receivable_balance", "updated_at"])

    return payment


def generate_order_invoice_pdf(order: SalesOrder) -> bytes:
    """Generates a clean, branded WEA Pharma PDF invoice using ReportLab."""
    buffer = BytesIO()
    doc = SimpleDocTemplate(
        buffer,
        pagesize=A4,
        rightMargin=18 * mm,
        leftMargin=18 * mm,
        topMargin=16 * mm,
        bottomMargin=16 * mm,
    )

    brand_teal = colors.HexColor("#27BEBE")
    brand_dark = colors.HexColor("#1A8B8B")
    slate_900 = colors.HexColor("#0F172A")
    slate_600 = colors.HexColor("#475569")
    slate_100 = colors.HexColor("#F1F5F9")
    slate_200 = colors.HexColor("#E2E8F0")

    styles = getSampleStyleSheet()
    title_style = ParagraphStyle(
        "WeaTitle",
        parent=styles["Heading1"],
        fontSize=18,
        textColor=colors.white,
        spaceAfter=2,
    )
    subtitle_style = ParagraphStyle(
        "WeaSubtitle",
        parent=styles["Normal"],
        fontSize=9,
        textColor=colors.HexColor("#CCFBFB"),
    )
    meta_label = ParagraphStyle(
        "MetaLabel",
        parent=styles["Normal"],
        fontSize=9,
        textColor=slate_600,
    )
    meta_val = ParagraphStyle(
        "MetaVal",
        parent=styles["Normal"],
        fontSize=10,
        textColor=slate_900,
    )

    elements = []

    # Branded Header Banner
    header_data = [
        [
            Paragraph("<b>WEA PHARMA — SALES INVOICE</b>", title_style),
            Paragraph(
                f"<b>{order.order_number}</b><br/>Status: {order.status.upper()}",
                ParagraphStyle(
                    "InvNum",
                    parent=styles["Normal"],
                    fontSize=10,
                    textColor=colors.white,
                    alignment=2,
                ),
            ),
        ],
        [
            Paragraph("Field Sales Rep Management System • Cairo, Egypt", subtitle_style),
            Paragraph(
                timezone.localtime(order.created_at).strftime("%Y-%m-%d %H:%M"),
                ParagraphStyle(
                    "InvDate",
                    parent=styles["Normal"],
                    fontSize=9,
                    textColor=colors.HexColor("#CCFBFB"),
                    alignment=2,
                ),
            ),
        ],
    ]
    header_table = Table(header_data, colWidths=[110 * mm, 64 * mm])
    header_table.setStyle(
        TableStyle(
            [
                ("BACKGROUND", (0, 0), (-1, -1), brand_teal),
                ("TOPPADDING", (0, 0), (-1, 0), 10),
                ("BOTTOMPADDING", (0, 1), (-1, 1), 10),
                ("LEFTPADDING", (0, 0), (0, -1), 12),
                ("RIGHTPADDING", (1, 0), (1, -1), 12),
                ("VALIGN", (0, 0), (-1, -1), "MIDDLE"),
            ]
        )
    )
    elements.append(header_table)
    elements.append(Spacer(1, 8 * mm))

    # Customer & Rep Info Table
    info_data = [
        [
            Paragraph("<b>BILL TO (CUSTOMER)</b>", meta_label),
            Paragraph("<b>FIELD SALES REP</b>", meta_label),
        ],
        [
            Paragraph(
                f"<b>{order.customer.name}</b> ({order.customer.code})<br/>"
                f"Phone: {order.customer.phone or '-'}<br/>"
                f"Address: {order.customer.address or '-'}",
                meta_val,
            ),
            Paragraph(
                f"<b>{order.rep.display_name}</b> (@{order.rep.username})<br/>"
                f"Territory: {order.rep.territory or 'Cairo'}<br/>"
                f"Phone: {order.rep.phone or '-'}",
                meta_val,
            ),
        ],
    ]
    info_table = Table(info_data, colWidths=[87 * mm, 87 * mm])
    info_table.setStyle(
        TableStyle(
            [
                ("BACKGROUND", (0, 0), (-1, -1), slate_100),
                ("BOX", (0, 0), (-1, -1), 0.75, slate_200),
                ("TOPPADDING", (0, 0), (-1, -1), 6),
                ("BOTTOMPADDING", (0, 0), (-1, -1), 6),
                ("LEFTPADDING", (0, 0), (-1, -1), 10),
                ("RIGHTPADDING", (0, 0), (-1, -1), 10),
                ("VALIGN", (0, 0), (-1, -1), "TOP"),
            ]
        )
    )
    elements.append(info_table)
    elements.append(Spacer(1, 8 * mm))

    # Line Items Table
    table_rows = [["#", "SKU", "Product", "Qty", "Unit Price (EGP)", "Line Total (EGP)"]]
    for idx, item in enumerate(order.items.select_related("product").all(), start=1):
        table_rows.append(
            [
                str(idx),
                item.product.sku,
                item.product.name,
                str(item.quantity),
                f"{item.unit_price:,.2f}",
                f"{item.line_total:,.2f}",
            ]
        )

    items_table = Table(
        table_rows,
        colWidths=[10 * mm, 26 * mm, 66 * mm, 16 * mm, 28 * mm, 28 * mm],
    )
    items_table.setStyle(
        TableStyle(
            [
                ("BACKGROUND", (0, 0), (-1, 0), brand_dark),
                ("TEXTCOLOR", (0, 0), (-1, 0), colors.white),
                ("FONTNAME", (0, 0), (-1, 0), "Helvetica-Bold"),
                ("FONTSIZE", (0, 0), (-1, 0), 9),
                ("FONTSIZE", (0, 1), (-1, -1), 9),
                ("ALIGN", (0, 0), (0, -1), "CENTER"),
                ("ALIGN", (3, 0), (-1, -1), "RIGHT"),
                ("ROWBACKGROUNDS", (0, 1), (-1, -1), [colors.white, slate_100]),
                ("GRID", (0, 0), (-1, -1), 0.5, slate_200),
                ("TOPPADDING", (0, 0), (-1, -1), 6),
                ("BOTTOMPADDING", (0, 0), (-1, -1), 6),
            ]
        )
    )
    elements.append(items_table)
    elements.append(Spacer(1, 6 * mm))

    # Totals Summary Box
    summary_rows = [
        ["Subtotal:", f"{order.subtotal:,.2f} EGP"],
        ["Discount:", f"-{order.discount:,.2f} EGP"],
        ["Grand Total:", f"{order.total:,.2f} EGP"],
        ["Paid Amount:", f"{order.paid_amount:,.2f} EGP"],
        ["Remaining Balance:", f"{order.remaining_amount:,.2f} EGP"],
    ]
    summary_table = Table(summary_rows, colWidths=[124 * mm, 50 * mm])
    summary_table.setStyle(
        TableStyle(
            [
                ("ALIGN", (0, 0), (0, -1), "RIGHT"),
                ("ALIGN", (1, 0), (1, -1), "RIGHT"),
                ("FONTSIZE", (0, 0), (-1, -1), 10),
                ("FONTNAME", (0, 2), (-1, 2), "Helvetica-Bold"),
                ("TEXTCOLOR", (0, 2), (-1, 2), brand_dark),
                ("LINEABOVE", (0, 2), (-1, 2), 1, brand_teal),
                ("BACKGROUND", (0, 4), (-1, 4), slate_100),
                ("FONTNAME", (0, 4), (-1, 4), "Helvetica-Bold"),
                ("TOPPADDING", (0, 0), (-1, -1), 4),
                ("BOTTOMPADDING", (0, 0), (-1, -1), 4),
            ]
        )
    )
    elements.append(summary_table)

    if order.notes:
        elements.append(Spacer(1, 6 * mm))
        elements.append(Paragraph(f"<b>Notes:</b> {order.notes}", meta_label))

    elements.append(Spacer(1, 12 * mm))
    elements.append(
        Paragraph(
            "Thank you for your business — Generated by WEA Field Sales Rep Management System.",
            ParagraphStyle(
                "Footer",
                parent=styles["Normal"],
                fontSize=8,
                textColor=slate_600,
                alignment=1,
            ),
        )
    )

    doc.build(elements)
    pdf_bytes = buffer.getvalue()
    buffer.close()
    return pdf_bytes
