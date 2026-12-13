from django.contrib import admin
from django.contrib.auth.admin import UserAdmin as BaseUserAdmin
from django.utils.html import format_html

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


@admin.register(User)
class UserAdmin(BaseUserAdmin):
    list_display = ("username", "display_name", "role", "territory", "phone", "is_active")
    list_filter = ("role", "is_active", "is_staff")
    search_fields = ("username", "first_name", "last_name", "phone", "territory", "employee_code")
    fieldsets = BaseUserAdmin.fieldsets + (
        (
            "Field Sales Profile",
            {"fields": ("role", "phone", "territory", "employee_code")},
        ),
    )


@admin.register(Product)
class ProductAdmin(admin.ModelAdmin):
    list_display = (
        "sku",
        "name",
        "category",
        "retail_price",
        "cost_price",
        "stock_qty",
        "low_stock_badge",
        "is_active",
    )
    list_filter = ("category", "is_active")
    search_fields = ("sku", "name", "category")
    ordering = ("name",)

    @admin.display(description="Stock Status")
    def low_stock_badge(self, obj: Product):
        if obj.stock_qty == 0:
            return format_html(
                '<span style="background:#FFF1F2;color:#BE123C;padding:2px 8px;border-radius:99px;font-weight:700;">Out</span>'
            )
        if obj.is_low_stock:
            return format_html(
                '<span style="background:#FFFBEB;color:#B45309;padding:2px 8px;border-radius:99px;font-weight:700;">Low</span>'
            )
        return format_html(
            '<span style="background:#ECFDF5;color:#047857;padding:2px 8px;border-radius:99px;font-weight:700;">OK</span>'
        )


@admin.register(Customer)
class CustomerAdmin(admin.ModelAdmin):
    list_display = (
        "code",
        "name",
        "phone",
        "assigned_rep",
        "receivable_balance",
        "credit_limit",
        "is_active",
    )
    list_filter = ("assigned_rep", "is_active")
    search_fields = ("code", "name", "phone", "address")


@admin.register(Visit)
class VisitAdmin(admin.ModelAdmin):
    list_display = (
        "scheduled_date",
        "rep",
        "customer",
        "status",
        "check_in_time",
        "check_in_lat",
        "check_in_lng",
    )
    list_filter = ("status", "scheduled_date", "rep")
    search_fields = ("customer__name", "rep__username", "notes")
    date_hierarchy = "scheduled_date"


class SalesOrderItemInline(admin.TabularInline):
    model = SalesOrderItem
    extra = 0
    readonly_fields = ("line_total",)


@admin.register(SalesOrder)
class SalesOrderAdmin(admin.ModelAdmin):
    list_display = (
        "order_number",
        "customer",
        "rep",
        "total",
        "paid_amount",
        "status",
        "created_at",
        "invoice_link",
    )
    list_filter = ("status", "rep", "created_at")
    search_fields = ("order_number", "customer__name", "rep__username")
    inlines = [SalesOrderItemInline]
    date_hierarchy = "created_at"

    @admin.display(description="PDF")
    def invoice_link(self, obj: SalesOrder):
        return format_html(
            '<a href="/api/orders/{}/invoice.pdf" target="_blank" style="color:#1A8B8B;font-weight:700;">Invoice PDF</a>',
            obj.id,
        )


@admin.register(PaymentCollection)
class PaymentCollectionAdmin(admin.ModelAdmin):
    list_display = (
        "receipt_number",
        "customer",
        "rep",
        "sales_order",
        "amount",
        "payment_method",
        "collected_at",
    )
    list_filter = ("payment_method", "rep", "collected_at")
    search_fields = ("receipt_number", "customer__name", "rep__username")
    date_hierarchy = "collected_at"


@admin.register(RepLocationLog)
class RepLocationLogAdmin(admin.ModelAdmin):
    list_display = ("rep", "latitude", "longitude", "accuracy", "timestamp")
    list_filter = ("rep", "timestamp")
    date_hierarchy = "timestamp"
