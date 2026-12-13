from decimal import Decimal
from rest_framework import serializers
from rest_framework_simplejwt.serializers import TokenObtainPairSerializer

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


class UserProfileSerializer(serializers.ModelSerializer):
    full_name = serializers.SerializerMethodField()

    class Meta:
        model = User
        fields = [
            "id",
            "username",
            "email",
            "first_name",
            "last_name",
            "full_name",
            "role",
            "phone",
            "territory",
            "employee_code",
            "is_staff",
        ]
        read_only_fields = fields

    def get_full_name(self, obj: User) -> str:
        return obj.display_name


class CustomTokenObtainPairSerializer(TokenObtainPairSerializer):
    @classmethod
    def get_token(cls, user):
        token = super().get_token(user)
        token["role"] = user.role
        token["username"] = user.username
        return token

    def validate(self, attrs):
        data = super().validate(attrs)
        data["user"] = UserProfileSerializer(self.user).data
        return data


class ProductSerializer(serializers.ModelSerializer):
    is_low_stock = serializers.BooleanField(read_only=True)

    class Meta:
        model = Product
        fields = [
            "id",
            "sku",
            "name",
            "category",
            "retail_price",
            "cost_price",
            "stock_qty",
            "low_stock_threshold",
            "is_low_stock",
            "is_active",
            "updated_at",
        ]
        read_only_fields = ["id", "is_low_stock", "updated_at"]


class CustomerSerializer(serializers.ModelSerializer):
    assigned_rep_name = serializers.CharField(
        source="assigned_rep.display_name", read_only=True, default=""
    )
    over_credit_limit = serializers.BooleanField(read_only=True)

    class Meta:
        model = Customer
        fields = [
            "id",
            "code",
            "name",
            "phone",
            "address",
            "latitude",
            "longitude",
            "credit_limit",
            "receivable_balance",
            "over_credit_limit",
            "assigned_rep",
            "assigned_rep_name",
            "is_active",
            "updated_at",
        ]
        read_only_fields = ["id", "over_credit_limit", "assigned_rep_name", "updated_at"]


class VisitSerializer(serializers.ModelSerializer):
    rep_name = serializers.CharField(source="rep.display_name", read_only=True)
    customer_name = serializers.CharField(source="customer.name", read_only=True)
    customer_phone = serializers.CharField(source="customer.phone", read_only=True)
    customer_address = serializers.CharField(source="customer.address", read_only=True)
    customer_lat = serializers.DecimalField(
        source="customer.latitude", max_digits=9, decimal_places=6, read_only=True
    )
    customer_lng = serializers.DecimalField(
        source="customer.longitude", max_digits=9, decimal_places=6, read_only=True
    )

    class Meta:
        model = Visit
        fields = [
            "id",
            "rep",
            "rep_name",
            "customer",
            "customer_name",
            "customer_phone",
            "customer_address",
            "customer_lat",
            "customer_lng",
            "scheduled_date",
            "status",
            "check_in_lat",
            "check_in_lng",
            "check_in_time",
            "completed_at",
            "notes",
            "client_uuid",
            "updated_at",
        ]
        read_only_fields = [
            "id",
            "rep_name",
            "customer_name",
            "customer_phone",
            "customer_address",
            "customer_lat",
            "customer_lng",
            "updated_at",
        ]
        extra_kwargs = {"rep": {"required": False}}


class VisitCheckInSerializer(serializers.Serializer):
    latitude = serializers.DecimalField(max_digits=9, decimal_places=6)
    longitude = serializers.DecimalField(max_digits=9, decimal_places=6)
    notes = serializers.CharField(required=False, allow_blank=True, default="")


class SalesOrderItemReadSerializer(serializers.ModelSerializer):
    product_sku = serializers.CharField(source="product.sku", read_only=True)
    product_name = serializers.CharField(source="product.name", read_only=True)

    class Meta:
        model = SalesOrderItem
        fields = [
            "id",
            "product",
            "product_sku",
            "product_name",
            "quantity",
            "unit_price",
            "line_total",
        ]


class SalesOrderItemWriteSerializer(serializers.Serializer):
    product_id = serializers.IntegerField()
    quantity = serializers.IntegerField(min_value=1)
    unit_price = serializers.DecimalField(
        max_digits=12, decimal_places=2, required=False, allow_null=True
    )


class SalesOrderSerializer(serializers.ModelSerializer):
    rep_name = serializers.CharField(source="rep.display_name", read_only=True)
    customer_name = serializers.CharField(source="customer.name", read_only=True)
    remaining_amount = serializers.DecimalField(
        max_digits=12, decimal_places=2, read_only=True
    )
    items = SalesOrderItemReadSerializer(many=True, read_only=True)

    class Meta:
        model = SalesOrder
        fields = [
            "id",
            "order_number",
            "rep",
            "rep_name",
            "customer",
            "customer_name",
            "visit",
            "subtotal",
            "discount",
            "total",
            "paid_amount",
            "remaining_amount",
            "status",
            "notes",
            "client_uuid",
            "items",
            "created_at",
            "updated_at",
        ]
        read_only_fields = fields


class SalesOrderCreateSerializer(serializers.Serializer):
    customer = serializers.PrimaryKeyRelatedField(queryset=Customer.objects.all())
    visit = serializers.PrimaryKeyRelatedField(
        queryset=Visit.objects.all(), required=False, allow_null=True
    )
    discount = serializers.DecimalField(
        max_digits=12, decimal_places=2, required=False, default=Decimal("0.00")
    )
    notes = serializers.CharField(required=False, allow_blank=True, default="")
    client_uuid = serializers.CharField(required=False, allow_blank=True, allow_null=True)
    items = SalesOrderItemWriteSerializer(many=True)


class PaymentCollectionSerializer(serializers.ModelSerializer):
    rep_name = serializers.CharField(source="rep.display_name", read_only=True)
    customer_name = serializers.CharField(source="customer.name", read_only=True)
    order_number = serializers.CharField(
        source="sales_order.order_number", read_only=True, default=""
    )

    class Meta:
        model = PaymentCollection
        fields = [
            "id",
            "receipt_number",
            "rep",
            "rep_name",
            "customer",
            "customer_name",
            "sales_order",
            "order_number",
            "amount",
            "payment_method",
            "notes",
            "client_uuid",
            "collected_at",
        ]
        read_only_fields = [
            "id",
            "receipt_number",
            "rep",
            "rep_name",
            "customer_name",
            "order_number",
        ]


class RepLocationLogSerializer(serializers.ModelSerializer):
    rep_name = serializers.CharField(source="rep.display_name", read_only=True)

    class Meta:
        model = RepLocationLog
        fields = ["id", "rep", "rep_name", "latitude", "longitude", "accuracy", "timestamp"]
        read_only_fields = ["id", "rep", "rep_name"]
