from decimal import Decimal
import uuid

from django.contrib.auth.models import AbstractUser
from django.core.validators import MinValueValidator
from django.db import models
from django.utils import timezone


class User(AbstractUser):
    """Extended User supporting Admin and Field Sales Rep roles."""

    class Role(models.TextChoices):
        ADMIN = "admin", "Admin"
        REP = "rep", "Field Sales Rep"

    role = models.CharField(max_length=16, choices=Role.choices, default=Role.REP)
    phone = models.CharField(max_length=32, blank=True, default="")
    territory = models.CharField(max_length=120, blank=True, default="")
    employee_code = models.CharField(max_length=32, blank=True, default="")

    @property
    def is_admin_role(self) -> bool:
        return self.role == self.Role.ADMIN or self.is_superuser or self.is_staff

    @property
    def display_name(self) -> str:
        full = self.get_full_name().strip()
        return full if full else self.username

    def __str__(self) -> str:
        return f"{self.display_name} ({self.get_role_display()})"


class Product(models.Model):
    sku = models.CharField(max_length=64, unique=True, db_index=True)
    name = models.CharField(max_length=200)
    category = models.CharField(max_length=100, blank=True, default="General")
    retail_price = models.DecimalField(
        max_digits=12, decimal_places=2, validators=[MinValueValidator(Decimal("0.00"))]
    )
    cost_price = models.DecimalField(
        max_digits=12, decimal_places=2, default=Decimal("0.00"),
        validators=[MinValueValidator(Decimal("0.00"))],
    )
    stock_qty = models.PositiveIntegerField(default=0)
    low_stock_threshold = models.PositiveIntegerField(default=10)
    is_active = models.BooleanField(default=True)
    created_at = models.DateTimeField(auto_now_add=True)
    updated_at = models.DateTimeField(auto_now=True)

    class Meta:
        ordering = ["name"]

    @property
    def is_low_stock(self) -> bool:
        return self.stock_qty <= self.low_stock_threshold

    def __str__(self) -> str:
        return f"[{self.sku}] {self.name}"


class Customer(models.Model):
    code = models.CharField(max_length=40, unique=True, blank=True)
    name = models.CharField(max_length=200)
    phone = models.CharField(max_length=32, blank=True, default="")
    address = models.CharField(max_length=300, blank=True, default="")
    latitude = models.DecimalField(max_digits=9, decimal_places=6, null=True, blank=True)
    longitude = models.DecimalField(max_digits=9, decimal_places=6, null=True, blank=True)
    credit_limit = models.DecimalField(
        max_digits=12, decimal_places=2, default=Decimal("25000.00"),
        validators=[MinValueValidator(Decimal("0.00"))],
    )
    receivable_balance = models.DecimalField(
        max_digits=12, decimal_places=2, default=Decimal("0.00")
    )
    assigned_rep = models.ForeignKey(
        User,
        on_delete=models.SET_NULL,
        null=True,
        blank=True,
        related_name="assigned_customers",
        limit_choices_to={"role": User.Role.REP},
    )
    is_active = models.BooleanField(default=True)
    created_at = models.DateTimeField(auto_now_add=True)
    updated_at = models.DateTimeField(auto_now=True)

    class Meta:
        ordering = ["name"]

    def save(self, *args, **kwargs):
        if not self.code:
            self.code = f"CUST-{uuid.uuid4().hex[:6].upper()}"
        super().save(*args, **kwargs)

    @property
    def over_credit_limit(self) -> bool:
        return self.credit_limit > 0 and self.receivable_balance > self.credit_limit

    def __str__(self) -> str:
        return f"{self.name} ({self.code})"


class Visit(models.Model):
    """Daily Route / Customer Visit with GPS check-in."""

    class Status(models.TextChoices):
        PENDING = "pending", "Pending"
        CHECKED_IN = "checked_in", "Checked In"
        COMPLETED = "completed", "Completed"
        MISSED = "missed", "Missed"

    rep = models.ForeignKey(
        User, on_delete=models.CASCADE, related_name="visits"
    )
    customer = models.ForeignKey(
        Customer, on_delete=models.CASCADE, related_name="visits"
    )
    scheduled_date = models.DateField(default=timezone.localdate, db_index=True)
    status = models.CharField(
        max_length=16, choices=Status.choices, default=Status.PENDING, db_index=True
    )
    check_in_lat = models.DecimalField(max_digits=9, decimal_places=6, null=True, blank=True)
    check_in_lng = models.DecimalField(max_digits=9, decimal_places=6, null=True, blank=True)
    check_in_time = models.DateTimeField(null=True, blank=True)
    completed_at = models.DateTimeField(null=True, blank=True)
    notes = models.TextField(blank=True, default="")
    client_uuid = models.CharField(max_length=64, blank=True, null=True, unique=True)
    created_at = models.DateTimeField(auto_now_add=True)
    updated_at = models.DateTimeField(auto_now=True)

    class Meta:
        ordering = ["-scheduled_date", "id"]

    def __str__(self) -> str:
        return f"{self.scheduled_date} | {self.rep.username} -> {self.customer.name} ({self.status})"


class SalesOrder(models.Model):
    class Status(models.TextChoices):
        CONFIRMED = "confirmed", "Confirmed"
        CANCELLED = "cancelled", "Cancelled"

    order_number = models.CharField(max_length=40, unique=True, blank=True, db_index=True)
    rep = models.ForeignKey(
        User, on_delete=models.PROTECT, related_name="sales_orders"
    )
    customer = models.ForeignKey(
        Customer, on_delete=models.PROTECT, related_name="sales_orders"
    )
    visit = models.ForeignKey(
        Visit, on_delete=models.SET_NULL, null=True, blank=True, related_name="sales_orders"
    )
    subtotal = models.DecimalField(max_digits=12, decimal_places=2, default=Decimal("0.00"))
    discount = models.DecimalField(
        max_digits=12, decimal_places=2, default=Decimal("0.00"),
        validators=[MinValueValidator(Decimal("0.00"))],
    )
    total = models.DecimalField(max_digits=12, decimal_places=2, default=Decimal("0.00"))
    paid_amount = models.DecimalField(max_digits=12, decimal_places=2, default=Decimal("0.00"))
    status = models.CharField(
        max_length=16, choices=Status.choices, default=Status.CONFIRMED, db_index=True
    )
    notes = models.TextField(blank=True, default="")
    client_uuid = models.CharField(max_length=64, blank=True, null=True, unique=True)
    created_at = models.DateTimeField(default=timezone.now, db_index=True)
    updated_at = models.DateTimeField(auto_now=True)

    class Meta:
        ordering = ["-created_at", "-id"]

    def save(self, *args, **kwargs):
        if not self.order_number:
            stamp = timezone.localtime(self.created_at or timezone.now()).strftime("%Y%m%d")
            self.order_number = f"SO-{stamp}-{uuid.uuid4().hex[:5].upper()}"
        super().save(*args, **kwargs)

    @property
    def remaining_amount(self) -> Decimal:
        rem = self.total - self.paid_amount
        return rem if rem > Decimal("0.00") else Decimal("0.00")

    def __str__(self) -> str:
        return f"{self.order_number} - {self.customer.name} ({self.total} EGP)"


class SalesOrderItem(models.Model):
    order = models.ForeignKey(
        SalesOrder, on_delete=models.CASCADE, related_name="items"
    )
    product = models.ForeignKey(
        Product, on_delete=models.PROTECT, related_name="order_items"
    )
    quantity = models.PositiveIntegerField(validators=[MinValueValidator(1)])
    unit_price = models.DecimalField(
        max_digits=12, decimal_places=2, validators=[MinValueValidator(Decimal("0.00"))]
    )
    line_total = models.DecimalField(max_digits=12, decimal_places=2, default=Decimal("0.00"))

    def save(self, *args, **kwargs):
        self.line_total = (Decimal(self.quantity) * self.unit_price).quantize(Decimal("0.01"))
        super().save(*args, **kwargs)

    def __str__(self) -> str:
        return f"{self.product.name} x {self.quantity}"


class PaymentCollection(models.Model):
    class PaymentMethod(models.TextChoices):
        CASH = "cash", "Cash"
        BANK_TRANSFER = "bank_transfer", "Bank Transfer"
        CHECK = "check", "Check"

    receipt_number = models.CharField(max_length=40, unique=True, blank=True, db_index=True)
    rep = models.ForeignKey(
        User, on_delete=models.PROTECT, related_name="payment_collections"
    )
    customer = models.ForeignKey(
        Customer, on_delete=models.PROTECT, related_name="payment_collections"
    )
    sales_order = models.ForeignKey(
        SalesOrder,
        on_delete=models.SET_NULL,
        null=True,
        blank=True,
        related_name="payments",
    )
    amount = models.DecimalField(
        max_digits=12, decimal_places=2, validators=[MinValueValidator(Decimal("0.01"))]
    )
    payment_method = models.CharField(
        max_length=20, choices=PaymentMethod.choices, default=PaymentMethod.CASH
    )
    notes = models.TextField(blank=True, default="")
    client_uuid = models.CharField(max_length=64, blank=True, null=True, unique=True)
    collected_at = models.DateTimeField(default=timezone.now, db_index=True)

    class Meta:
        ordering = ["-collected_at", "-id"]

    def save(self, *args, **kwargs):
        if not self.receipt_number:
            stamp = timezone.localtime(self.collected_at or timezone.now()).strftime("%Y%m%d")
            self.receipt_number = f"PAY-{stamp}-{uuid.uuid4().hex[:5].upper()}"
        super().save(*args, **kwargs)

    def __str__(self) -> str:
        return f"{self.receipt_number} - {self.customer.name} ({self.amount} EGP)"


class RepLocationLog(models.Model):
    """GPS telemetry pings sent by Field Sales Reps."""

    rep = models.ForeignKey(
        User, on_delete=models.CASCADE, related_name="location_logs"
    )
    latitude = models.DecimalField(max_digits=9, decimal_places=6)
    longitude = models.DecimalField(max_digits=9, decimal_places=6)
    accuracy = models.FloatField(null=True, blank=True)
    timestamp = models.DateTimeField(default=timezone.now, db_index=True)

    class Meta:
        ordering = ["-timestamp", "-id"]

    def __str__(self) -> str:
        return f"{self.rep.username} @ ({self.latitude}, {self.longitude})"
