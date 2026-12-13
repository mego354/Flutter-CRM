"""
Admin Web Dashboard views:
- /dashboard/ renders the responsive Arabic/English WEA Field Sales Dashboard
  with Leaflet.js live GPS map and Chart.js sales analytics.
- /api/dashboard/metrics/ provides JSON metrics & map markers for the dashboard.
"""
from datetime import timedelta
from decimal import Decimal

from django.db.models import Count, Sum
from django.db.models.functions import TruncDate
from django.http import JsonResponse
from django.shortcuts import render
from django.utils import timezone

from .models import (
    Customer,
    PaymentCollection,
    Product,
    RepLocationLog,
    SalesOrder,
    SalesOrderItem,
    User,
    Visit,
)


def _build_dashboard_payload():
    today = timezone.localdate()
    seven_days_ago = today - timedelta(days=13)

    confirmed_orders = SalesOrder.objects.filter(status=SalesOrder.Status.CONFIRMED)
    total_sales = confirmed_orders.aggregate(v=Sum("total"))["v"] or Decimal("0.00")
    total_collections = PaymentCollection.objects.aggregate(v=Sum("amount"))["v"] or Decimal("0.00")
    total_receivables = Customer.objects.aggregate(v=Sum("receivable_balance"))["v"] or Decimal("0.00")

    today_visits = Visit.objects.filter(scheduled_date=today)
    visits_total = today_visits.count()
    visits_completed = today_visits.filter(
        status__in=[Visit.Status.CHECKED_IN, Visit.Status.COMPLETED]
    ).count()

    low_stock_count = sum(1 for p in Product.objects.filter(is_active=True) if p.is_low_stock)
    active_reps_count = User.objects.filter(role=User.Role.REP, is_active=True).count()

    # Daily sales trend (last 14 days)
    trend_qs = (
        confirmed_orders.filter(created_at__date__gte=seven_days_ago)
        .annotate(day=TruncDate("created_at"))
        .values("day")
        .annotate(total=Sum("total"))
        .order_by("day")
    )
    trend_map = {row["day"]: float(row["total"] or 0) for row in trend_qs}
    sales_trend_labels = []
    sales_trend_values = []
    for i in range(14):
        d = seven_days_ago + timedelta(days=i)
        sales_trend_labels.append(d.strftime("%m/%d"))
        sales_trend_values.append(trend_map.get(d, 0.0))

    # Top reps by confirmed sales
    top_reps_qs = (
        confirmed_orders.values("rep__username", "rep__first_name", "rep__last_name")
        .annotate(total=Sum("total"), order_count=Count("id"))
        .order_by("-total")[:6]
    )
    top_reps = [
        {
            "name": (f"{r['rep__first_name']} {r['rep__last_name']}".strip() or r["rep__username"]),
            "total": float(r["total"] or 0),
            "orders": r["order_count"],
        }
        for r in top_reps_qs
    ]

    # Top products by sales revenue
    top_products_qs = (
        SalesOrderItem.objects.filter(order__status=SalesOrder.Status.CONFIRMED)
        .values("product__name", "product__sku")
        .annotate(revenue=Sum("line_total"), qty=Sum("quantity"))
        .order_by("-revenue")[:6]
    )
    top_products = [
        {
            "name": r["product__name"],
            "sku": r["product__sku"],
            "revenue": float(r["revenue"] or 0),
            "qty": r["qty"],
        }
        for r in top_products_qs
    ]

    # Latest GPS location per rep
    rep_markers = []
    for rep in User.objects.filter(role=User.Role.REP, is_active=True):
        last_log = RepLocationLog.objects.filter(rep=rep).order_by("-timestamp").first()
        if last_log:
            rep_markers.append(
                {
                    "rep_id": rep.id,
                    "name": rep.display_name,
                    "username": rep.username,
                    "territory": rep.territory or "Cairo",
                    "lat": float(last_log.latitude),
                    "lng": float(last_log.longitude),
                    "timestamp": timezone.localtime(last_log.timestamp).strftime("%Y-%m-%d %H:%M"),
                }
            )

    # Customer pins
    customer_markers = [
        {
            "id": c.id,
            "name": c.name,
            "code": c.code,
            "address": c.address,
            "receivable_balance": float(c.receivable_balance),
            "lat": float(c.latitude),
            "lng": float(c.longitude),
        }
        for c in Customer.objects.filter(latitude__isnull=False, longitude__isnull=False)[:50]
    ]

    # Recent check-ins
    checkin_markers = [
        {
            "id": v.id,
            "rep_name": v.rep.display_name,
            "customer_name": v.customer.name,
            "status": v.status,
            "lat": float(v.check_in_lat),
            "lng": float(v.check_in_lng),
            "time": timezone.localtime(v.check_in_time).strftime("%Y-%m-%d %H:%M")
            if v.check_in_time
            else "",
        }
        for v in Visit.objects.select_related("rep", "customer")
        .filter(check_in_lat__isnull=False, check_in_lng__isnull=False)
        .order_by("-check_in_time")[:20]
    ]

    recent_orders = [
        {
            "id": o.id,
            "order_number": o.order_number,
            "customer_name": o.customer.name,
            "rep_name": o.rep.display_name,
            "total": float(o.total),
            "paid_amount": float(o.paid_amount),
            "status": o.status,
            "created_at": timezone.localtime(o.created_at).strftime("%Y-%m-%d %H:%M"),
        }
        for o in SalesOrder.objects.select_related("rep", "customer")[:8]
    ]

    return {
        "kpis": {
            "total_sales": float(total_sales),
            "total_collections": float(total_collections),
            "total_receivables": float(total_receivables),
            "orders_count": confirmed_orders.count(),
            "visits_total": visits_total,
            "visits_completed": visits_completed,
            "low_stock_count": low_stock_count,
            "active_reps_count": active_reps_count,
        },
        "charts": {
            "sales_trend": {
                "labels": sales_trend_labels,
                "values": sales_trend_values,
            },
            "collections_vs_receivables": {
                "collections": float(total_collections),
                "receivables": float(total_receivables),
            },
            "top_reps": top_reps,
            "top_products": top_products,
        },
        "map": {
            "reps": rep_markers,
            "customers": customer_markers,
            "checkins": checkin_markers,
        },
        "recent_orders": recent_orders,
    }


def dashboard_view(request):
    return render(request, "dashboard/index.html", {"metrics": _build_dashboard_payload()})


def dashboard_metrics_api(request):
    return JsonResponse(_build_dashboard_payload())
