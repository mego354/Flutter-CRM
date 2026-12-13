from decimal import Decimal
from django.test import TestCase
from django.urls import reverse
from django.utils import timezone
from rest_framework.test import APIClient

from .models import (
    Customer,
    PaymentCollection,
    Product,
    RepLocationLog,
    SalesOrder,
    User,
    Visit,
)


class FieldSalesBackendTestSuite(TestCase):
    def setUp(self):
        self.client = APIClient()
        self.admin = User.objects.create_superuser(
            username="admin_test",
            email="admin@test.local",
            password="password123",
            role=User.Role.ADMIN,
        )
        self.rep = User.objects.create_user(
            username="rep_test",
            email="rep@test.local",
            password="password123",
            first_name="Ahmed",
            last_name="Rep",
            role=User.Role.REP,
            territory="Nasr City",
        )
        self.product = Product.objects.create(
            sku="SKU-001",
            name="Augmentin 1g",
            retail_price=Decimal("100.00"),
            cost_price=Decimal("70.00"),
            stock_qty=50,
            low_stock_threshold=10,
        )
        self.customer = Customer.objects.create(
            code="CUST-T1",
            name="Al-Shifa Pharmacy",
            phone="01011112222",
            address="Nasr City, Cairo",
            latitude=Decimal("30.056100"),
            longitude=Decimal("31.330100"),
            credit_limit=Decimal("20000.00"),
            assigned_rep=self.rep,
        )
        self.visit = Visit.objects.create(
            rep=self.rep,
            customer=self.customer,
            scheduled_date=timezone.localdate(),
            status=Visit.Status.PENDING,
        )

    def _authenticate(self, username="rep_test", password="password123"):
        res = self.client.post(
            "/api/auth/login/",
            {"username": username, "password": password},
            format="json",
        )
        self.assertEqual(res.status_code, 200)
        token = res.data["access"]
        self.client.credentials(HTTP_AUTHORIZATION=f"Bearer {token}")
        return res.data

    def test_jwt_login_refresh_and_me(self):
        login_data = self._authenticate()
        self.assertIn("access", login_data)
        self.assertIn("refresh", login_data)
        self.assertEqual(login_data["user"]["username"], "rep_test")
        self.assertEqual(login_data["user"]["role"], "rep")

        me_res = self.client.get("/api/auth/me/")
        self.assertEqual(me_res.status_code, 200)
        self.assertEqual(me_res.data["territory"], "Nasr City")

        refresh_res = self.client.post(
            "/api/auth/refresh/",
            {"refresh": login_data["refresh"]},
            format="json",
        )
        self.assertEqual(refresh_res.status_code, 200)
        self.assertIn("access", refresh_res.data)

    def test_gps_visit_check_in_and_location_ping(self):
        self._authenticate()
        res = self.client.post(
            f"/api/visits/{self.visit.id}/check-in/",
            {"latitude": "30.056200", "longitude": "31.330250", "notes": "Arrived at pharmacy"},
            format="json",
        )
        self.assertEqual(res.status_code, 200)
        self.visit.refresh_from_db()
        self.assertEqual(self.visit.status, Visit.Status.CHECKED_IN)
        self.assertEqual(self.visit.check_in_lat, Decimal("30.056200"))
        self.assertIsNotNone(self.visit.check_in_time)
        self.assertEqual(RepLocationLog.objects.filter(rep=self.rep).count(), 1)

        ping_res = self.client.post(
            "/api/locations/ping/",
            {"latitude": "30.060000", "longitude": "31.340000", "accuracy": 8.5},
            format="json",
        )
        self.assertEqual(ping_res.status_code, 201)
        self.assertEqual(RepLocationLog.objects.filter(rep=self.rep).count(), 2)

    def test_atomic_sales_order_stock_deduction_and_payment_collection(self):
        self._authenticate()
        order_res = self.client.post(
            "/api/orders/",
            {
                "customer": self.customer.id,
                "visit": self.visit.id,
                "discount": "50.00",
                "items": [{"product_id": self.product.id, "quantity": 10}],
            },
            format="json",
        )
        self.assertEqual(order_res.status_code, 201)
        order_id = order_res.data["id"]

        self.product.refresh_from_db()
        self.customer.refresh_from_db()
        self.assertEqual(self.product.stock_qty, 40)
        self.assertEqual(self.customer.receivable_balance, Decimal("950.00"))

        # Insufficient stock must fail atomically without modifying stock/balance
        bad_res = self.client.post(
            "/api/orders/",
            {
                "customer": self.customer.id,
                "items": [{"product_id": self.product.id, "quantity": 999}],
            },
            format="json",
        )
        self.assertEqual(bad_res.status_code, 400)
        self.product.refresh_from_db()
        self.assertEqual(self.product.stock_qty, 40)

        # Payment collection atomically reduces receivable_balance & updates paid_amount
        pay_res = self.client.post(
            "/api/payments/",
            {
                "customer": self.customer.id,
                "sales_order": order_id,
                "amount": "450.00",
                "payment_method": "cash",
            },
            format="json",
        )
        self.assertEqual(pay_res.status_code, 201)
        self.customer.refresh_from_db()
        order = SalesOrder.objects.get(pk=order_id)
        self.assertEqual(self.customer.receivable_balance, Decimal("500.00"))
        self.assertEqual(order.paid_amount, Decimal("450.00"))

        # PDF Invoice generation
        pdf_res = self.client.get(f"/api/orders/{order_id}/invoice.pdf")
        self.assertEqual(pdf_res.status_code, 200)
        self.assertEqual(pdf_res["Content-Type"], "application/pdf")
        self.assertTrue(pdf_res.content.startswith(b"%PDF"))

    def test_offline_sync_push_is_idempotent_and_pull_returns_data(self):
        self._authenticate()
        batch = {
            "visits": [
                {
                    "id": self.visit.id,
                    "status": "checked_in",
                    "check_in_lat": "30.056111",
                    "check_in_lng": "31.330222",
                    "client_uuid": "visit-uuid-1",
                }
            ],
            "orders": [
                {
                    "customer": self.customer.id,
                    "visit": self.visit.id,
                    "client_uuid": "order-uuid-1",
                    "items": [{"product_id": self.product.id, "quantity": 5}],
                }
            ],
            "payments": [
                {
                    "customer": self.customer.id,
                    "order_client_uuid": "order-uuid-1",
                    "amount": "200.00",
                    "payment_method": "cash",
                    "client_uuid": "pay-uuid-1",
                }
            ],
            "locations": [
                {"latitude": "30.056111", "longitude": "31.330222", "accuracy": 10.0}
            ],
        }

        res1 = self.client.post("/api/sync/push/", batch, format="json")
        self.assertEqual(res1.status_code, 200)
        self.assertEqual(len(res1.data["errors"]), 0)
        self.assertEqual(len(res1.data["synced"]["orders"]), 1)
        self.assertEqual(len(res1.data["synced"]["payments"]), 1)

        # Push exact same batch a second time — must be idempotent!
        res2 = self.client.post("/api/sync/push/", batch, format="json")
        self.assertEqual(res2.status_code, 200)
        self.assertEqual(SalesOrder.objects.count(), 1)
        self.assertEqual(PaymentCollection.objects.count(), 1)
        self.product.refresh_from_db()
        self.assertEqual(self.product.stock_qty, 45)
        self.customer.refresh_from_db()
        self.assertEqual(self.customer.receivable_balance, Decimal("300.00"))

        # Sync pull
        pull_res = self.client.get("/api/sync/pull/")
        self.assertEqual(pull_res.status_code, 200)
        self.assertEqual(len(pull_res.data["products"]), 1)
        self.assertEqual(len(pull_res.data["customers"]), 1)
        self.assertEqual(len(pull_res.data["visits"]), 1)

    def test_dashboard_and_openapi_endpoints(self):
        dash_res = self.client.get("/dashboard/")
        self.assertEqual(dash_res.status_code, 200)
        metrics_res = self.client.get("/api/dashboard/metrics/")
        self.assertEqual(metrics_res.status_code, 200)
        self.assertIn("kpis", metrics_res.json())
        self.assertIn("map", metrics_res.json())
        docs_res = self.client.get("/api/docs/")
        self.assertEqual(docs_res.status_code, 200)
