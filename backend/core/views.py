from decimal import Decimal
from django.core.exceptions import ValidationError as DjangoValidationError
from django.http import HttpResponse
from django.utils import timezone
from django.utils.dateparse import parse_datetime
from rest_framework import status, viewsets
from rest_framework.decorators import action
from rest_framework.exceptions import ValidationError as DRFValidationError
from rest_framework.permissions import IsAuthenticated
from rest_framework.response import Response
from rest_framework.views import APIView
from rest_framework_simplejwt.views import TokenObtainPairView

from .models import (
    Customer,
    PaymentCollection,
    Product,
    RepLocationLog,
    SalesOrder,
    Visit,
)
from .permissions import IsAdminOrReadOnly
from .serializers import (
    CustomTokenObtainPairSerializer,
    CustomerSerializer,
    PaymentCollectionSerializer,
    ProductSerializer,
    RepLocationLogSerializer,
    SalesOrderCreateSerializer,
    SalesOrderSerializer,
    UserProfileSerializer,
    VisitCheckInSerializer,
    VisitSerializer,
)
from .services import (
    cancel_sales_order,
    create_payment_collection,
    create_sales_order,
    generate_order_invoice_pdf,
)


class CustomLoginView(TokenObtainPairView):
    serializer_class = CustomTokenObtainPairSerializer


class MeView(APIView):
    permission_classes = [IsAuthenticated]

    def get(self, request):
        return Response(UserProfileSerializer(request.user).data)


class ProductViewSet(viewsets.ModelViewSet):
    queryset = Product.objects.all()
    serializer_class = ProductSerializer
    permission_classes = [IsAdminOrReadOnly]
    filterset_fields = ["category", "is_active"]
    search_fields = ["sku", "name", "category"]
    ordering_fields = ["name", "retail_price", "stock_qty", "updated_at"]


class CustomerViewSet(viewsets.ModelViewSet):
    queryset = Customer.objects.select_related("assigned_rep").all()
    serializer_class = CustomerSerializer
    permission_classes = [IsAuthenticated]
    filterset_fields = ["assigned_rep", "is_active"]
    search_fields = ["code", "name", "phone", "address"]
    ordering_fields = ["name", "receivable_balance", "updated_at"]

    def get_queryset(self):
        qs = super().get_queryset()
        user = self.request.user
        if not user.is_admin_role:
            return qs.filter(assigned_rep=user) | qs.filter(assigned_rep__isnull=True)
        return qs

    def perform_create(self, serializer):
        user = self.request.user
        if not user.is_admin_role and not serializer.validated_data.get("assigned_rep"):
            serializer.save(assigned_rep=user)
        else:
            serializer.save()


class VisitViewSet(viewsets.ModelViewSet):
    queryset = Visit.objects.select_related("rep", "customer").all()
    serializer_class = VisitSerializer
    permission_classes = [IsAuthenticated]
    filterset_fields = ["rep", "customer", "scheduled_date", "status"]
    search_fields = ["customer__name", "notes"]
    ordering_fields = ["scheduled_date", "status", "check_in_time"]

    def get_queryset(self):
        qs = super().get_queryset()
        user = self.request.user
        if not user.is_admin_role:
            qs = qs.filter(rep=user)
        today_only = self.request.query_params.get("today")
        if today_only in ("1", "true", "yes"):
            qs = qs.filter(scheduled_date=timezone.localdate())
        return qs

    def perform_create(self, serializer):
        rep = serializer.validated_data.get("rep") or self.request.user
        serializer.save(rep=rep)

    @action(detail=True, methods=["post"], url_path="check-in")
    def check_in(self, request, pk=None):
        visit = self.get_object()
        ser = VisitCheckInSerializer(data=request.data)
        ser.is_valid(raise_exception=True)

        lat = ser.validated_data["latitude"]
        lng = ser.validated_data["longitude"]
        notes = ser.validated_data.get("notes", "")

        visit.check_in_lat = lat
        visit.check_in_lng = lng
        visit.check_in_time = timezone.now()
        visit.status = Visit.Status.CHECKED_IN
        if notes:
            visit.notes = notes
        visit.save(
            update_fields=[
                "check_in_lat",
                "check_in_lng",
                "check_in_time",
                "status",
                "notes",
                "updated_at",
            ]
        )

        # Also log GPS ping for live map tracking
        RepLocationLog.objects.create(
            rep=request.user,
            latitude=lat,
            longitude=lng,
            timestamp=visit.check_in_time,
        )

        return Response(VisitSerializer(visit).data, status=status.HTTP_200_OK)

    @action(detail=True, methods=["post"], url_path="complete")
    def complete(self, request, pk=None):
        visit = self.get_object()
        notes = request.data.get("notes", "")
        visit.status = Visit.Status.COMPLETED
        visit.completed_at = timezone.now()
        if notes:
            visit.notes = notes
        visit.save(update_fields=["status", "completed_at", "notes", "updated_at"])
        return Response(VisitSerializer(visit).data, status=status.HTTP_200_OK)


class SalesOrderViewSet(viewsets.ModelViewSet):
    queryset = SalesOrder.objects.select_related("rep", "customer", "visit").prefetch_related(
        "items__product"
    )
    serializer_class = SalesOrderSerializer
    permission_classes = [IsAuthenticated]
    filterset_fields = ["rep", "customer", "status", "visit"]
    search_fields = ["order_number", "customer__name", "notes"]
    ordering_fields = ["created_at", "total", "status"]

    def get_queryset(self):
        qs = super().get_queryset()
        if not self.request.user.is_admin_role:
            return qs.filter(rep=self.request.user)
        return qs

    def get_serializer_class(self):
        if self.action == "create":
            return SalesOrderCreateSerializer
        return SalesOrderSerializer

    def create(self, request, *args, **kwargs):
        ser = SalesOrderCreateSerializer(data=request.data)
        ser.is_valid(raise_exception=True)
        v = ser.validated_data
        try:
            order = create_sales_order(
                rep=request.user,
                customer=v["customer"],
                visit=v.get("visit"),
                discount=v.get("discount", Decimal("0.00")),
                notes=v.get("notes", ""),
                client_uuid=v.get("client_uuid") or None,
                items_data=v["items"],
            )
        except DjangoValidationError as exc:
            raise DRFValidationError({"detail": exc.messages[0] if exc.messages else str(exc)})
        return Response(SalesOrderSerializer(order).data, status=status.HTTP_201_CREATED)

    @action(detail=True, methods=["post"], url_path="cancel")
    def cancel(self, request, pk=None):
        order = self.get_object()
        order = cancel_sales_order(order)
        return Response(SalesOrderSerializer(order).data, status=status.HTTP_200_OK)


class OrderInvoicePdfView(APIView):
    permission_classes = [IsAuthenticated]

    def get(self, request, pk: int):
        qs = SalesOrder.objects.select_related("rep", "customer").prefetch_related("items__product")
        if not request.user.is_admin_role:
            qs = qs.filter(rep=request.user)
        order = qs.filter(pk=pk).first()
        if not order:
            return Response({"detail": "Sales order not found."}, status=status.HTTP_404_NOT_FOUND)
        pdf_bytes = generate_order_invoice_pdf(order)
        response = HttpResponse(pdf_bytes, content_type="application/pdf")
        response["Content-Disposition"] = f'attachment; filename="invoice-{order.order_number}.pdf"'
        return response


class PaymentCollectionViewSet(viewsets.ModelViewSet):
    queryset = PaymentCollection.objects.select_related("rep", "customer", "sales_order").all()
    serializer_class = PaymentCollectionSerializer
    permission_classes = [IsAuthenticated]
    filterset_fields = ["rep", "customer", "sales_order", "payment_method"]
    search_fields = ["receipt_number", "customer__name", "notes"]
    ordering_fields = ["collected_at", "amount"]

    def get_queryset(self):
        qs = super().get_queryset()
        if not self.request.user.is_admin_role:
            return qs.filter(rep=self.request.user)
        return qs

    def create(self, request, *args, **kwargs):
        ser = PaymentCollectionSerializer(data=request.data)
        ser.is_valid(raise_exception=True)
        v = ser.validated_data
        try:
            payment = create_payment_collection(
                rep=request.user,
                customer=v["customer"],
                sales_order=v.get("sales_order"),
                amount=v["amount"],
                payment_method=v.get("payment_method", PaymentCollection.PaymentMethod.CASH),
                notes=v.get("notes", ""),
                client_uuid=v.get("client_uuid") or None,
                collected_at=v.get("collected_at"),
            )
        except DjangoValidationError as exc:
            raise DRFValidationError({"detail": exc.messages[0] if exc.messages else str(exc)})
        return Response(PaymentCollectionSerializer(payment).data, status=status.HTTP_201_CREATED)


class RepLocationLogViewSet(viewsets.ReadOnlyModelViewSet):
    queryset = RepLocationLog.objects.select_related("rep").all()
    serializer_class = RepLocationLogSerializer
    permission_classes = [IsAuthenticated]
    filterset_fields = ["rep"]

    def get_queryset(self):
        qs = super().get_queryset()
        if not self.request.user.is_admin_role:
            return qs.filter(rep=self.request.user)
        return qs


class LocationPingView(APIView):
    permission_classes = [IsAuthenticated]

    def post(self, request):
        ser = RepLocationLogSerializer(data=request.data)
        ser.is_valid(raise_exception=True)
        log = RepLocationLog.objects.create(
            rep=request.user,
            latitude=ser.validated_data["latitude"],
            longitude=ser.validated_data["longitude"],
            accuracy=ser.validated_data.get("accuracy"),
            timestamp=ser.validated_data.get("timestamp") or timezone.now(),
        )
        return Response(RepLocationLogSerializer(log).data, status=status.HTTP_201_CREATED)


class SyncPullView(APIView):
    """Pulls fresh master data (Products, Customers, Visits, Orders, Payments) for mobile offline cache."""

    permission_classes = [IsAuthenticated]

    def get(self, request):
        user = request.user
        products = Product.objects.filter(is_active=True)
        if user.is_admin_role:
            customers = Customer.objects.filter(is_active=True)
            visits = Visit.objects.select_related("rep", "customer").all()[:100]
            orders = SalesOrder.objects.select_related("rep", "customer").prefetch_related("items__product")[:100]
            payments = PaymentCollection.objects.select_related("rep", "customer", "sales_order")[:100]
        else:
            customers = Customer.objects.filter(is_active=True).filter(
                assigned_rep=user
            ) | Customer.objects.filter(is_active=True, assigned_rep__isnull=True)
            visits = Visit.objects.select_related("rep", "customer").filter(rep=user)[:100]
            orders = SalesOrder.objects.select_related("rep", "customer").prefetch_related(
                "items__product"
            ).filter(rep=user)[:100]
            payments = PaymentCollection.objects.select_related(
                "rep", "customer", "sales_order"
            ).filter(rep=user)[:100]

        return Response(
            {
                "server_time": timezone.now().isoformat(),
                "products": ProductSerializer(products, many=True).data,
                "customers": CustomerSerializer(customers.distinct(), many=True).data,
                "visits": VisitSerializer(visits, many=True).data,
                "orders": SalesOrderSerializer(orders, many=True).data,
                "payments": PaymentCollectionSerializer(payments, many=True).data,
            }
        )


class SyncPushView(APIView):
    """
    Idempotent batch sync endpoint for offline mobile operations:
    accepts visits (check-ins/completions), sales orders, payment collections, and GPS location pings.
    """

    permission_classes = [IsAuthenticated]

    def post(self, request):
        user = request.user
        payload = request.data or {}
        synced_visits = []
        synced_orders = []
        synced_payments = []
        synced_locations = 0
        errors = []

        # 1. Sync Visits / Check-ins
        for entry in payload.get("visits", []):
            try:
                visit_id = entry.get("id")
                client_uuid = entry.get("client_uuid")
                visit = None
                if visit_id:
                    visit = Visit.objects.filter(id=visit_id).first()
                if visit is None and client_uuid:
                    visit = Visit.objects.filter(client_uuid=client_uuid).first()

                if visit is None:
                    customer = Customer.objects.get(pk=entry["customer"])
                    visit = Visit.objects.create(
                        rep=user,
                        customer=customer,
                        scheduled_date=entry.get("scheduled_date") or timezone.localdate(),
                        status=entry.get("status", Visit.Status.CHECKED_IN),
                        check_in_lat=entry.get("check_in_lat"),
                        check_in_lng=entry.get("check_in_lng"),
                        check_in_time=parse_datetime(entry["check_in_time"])
                        if entry.get("check_in_time")
                        else timezone.now(),
                        notes=entry.get("notes", ""),
                        client_uuid=client_uuid,
                    )
                else:
                    if entry.get("status"):
                        visit.status = entry["status"]
                    if entry.get("check_in_lat") is not None:
                        visit.check_in_lat = entry["check_in_lat"]
                    if entry.get("check_in_lng") is not None:
                        visit.check_in_lng = entry["check_in_lng"]
                    if entry.get("check_in_time"):
                        visit.check_in_time = parse_datetime(entry["check_in_time"]) or timezone.now()
                    if entry.get("completed_at"):
                        visit.completed_at = parse_datetime(entry["completed_at"]) or timezone.now()
                    if entry.get("notes"):
                        visit.notes = entry["notes"]
                    visit.save()

                if visit.check_in_lat is not None and visit.check_in_lng is not None:
                    RepLocationLog.objects.create(
                        rep=user,
                        latitude=visit.check_in_lat,
                        longitude=visit.check_in_lng,
                        timestamp=visit.check_in_time or timezone.now(),
                    )
                synced_visits.append({"id": visit.id, "client_uuid": client_uuid, "status": visit.status})
            except Exception as exc:
                errors.append({"entity": "visit", "client_uuid": entry.get("client_uuid"), "error": str(exc)})

        # 2. Sync Sales Orders
        for entry in payload.get("orders", []):
            try:
                customer = Customer.objects.get(pk=entry["customer"])
                visit = Visit.objects.filter(pk=entry.get("visit")).first() if entry.get("visit") else None
                created_at = parse_datetime(entry["created_at"]) if entry.get("created_at") else None
                order = create_sales_order(
                    rep=user,
                    customer=customer,
                    visit=visit,
                    discount=Decimal(str(entry.get("discount", "0.00"))),
                    notes=entry.get("notes", ""),
                    client_uuid=entry.get("client_uuid"),
                    items_data=entry.get("items", []),
                    created_at=created_at,
                )
                synced_orders.append(
                    {
                        "id": order.id,
                        "order_number": order.order_number,
                        "client_uuid": entry.get("client_uuid"),
                    }
                )
            except Exception as exc:
                errors.append({"entity": "order", "client_uuid": entry.get("client_uuid"), "error": str(exc)})

        # 3. Sync Payment Collections
        for entry in payload.get("payments", []):
            try:
                customer = Customer.objects.get(pk=entry["customer"])
                sales_order = None
                if entry.get("sales_order"):
                    sales_order = SalesOrder.objects.filter(pk=entry["sales_order"]).first()
                elif entry.get("order_client_uuid"):
                    sales_order = SalesOrder.objects.filter(
                        client_uuid=entry["order_client_uuid"]
                    ).first()
                collected_at = (
                    parse_datetime(entry["collected_at"]) if entry.get("collected_at") else None
                )
                payment = create_payment_collection(
                    rep=user,
                    customer=customer,
                    sales_order=sales_order,
                    amount=Decimal(str(entry["amount"])),
                    payment_method=entry.get("payment_method", PaymentCollection.PaymentMethod.CASH),
                    notes=entry.get("notes", ""),
                    client_uuid=entry.get("client_uuid"),
                    collected_at=collected_at,
                )
                synced_payments.append(
                    {
                        "id": payment.id,
                        "receipt_number": payment.receipt_number,
                        "client_uuid": entry.get("client_uuid"),
                    }
                )
            except Exception as exc:
                errors.append({"entity": "payment", "client_uuid": entry.get("client_uuid"), "error": str(exc)})

        # 4. Sync GPS Location Pings
        for entry in payload.get("locations", []):
            try:
                ts = parse_datetime(entry["timestamp"]) if entry.get("timestamp") else timezone.now()
                RepLocationLog.objects.create(
                    rep=user,
                    latitude=entry["latitude"],
                    longitude=entry["longitude"],
                    accuracy=entry.get("accuracy"),
                    timestamp=ts or timezone.now(),
                )
                synced_locations += 1
            except Exception as exc:
                errors.append({"entity": "location", "error": str(exc)})

        return Response(
            {
                "server_time": timezone.now().isoformat(),
                "synced": {
                    "visits": synced_visits,
                    "orders": synced_orders,
                    "payments": synced_payments,
                    "locations": synced_locations,
                },
                "errors": errors,
            },
            status=status.HTTP_200_OK,
        )
