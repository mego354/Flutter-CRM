from datetime import timedelta
from decimal import Decimal

from django.core.management.base import BaseCommand
from django.utils import timezone

from core.models import (
    Customer,
    PaymentCollection,
    Product,
    RepLocationLog,
    SalesOrder,
    User,
    Visit,
)
from core.services import create_payment_collection, create_sales_order


class Command(BaseCommand):
    help = "Idempotently seeds demo data for the WEA Field Sales Rep Management System."

    def handle(self, *args, **options):
        # 1. Users (Admin + 2 Field Sales Reps)
        admin_user, created = User.objects.get_or_create(
            username="admin",
            defaults={
                "first_name": "WEA",
                "last_name": "Administrator",
                "email": "admin@weapharma.local",
                "role": User.Role.ADMIN,
                "is_staff": True,
                "is_superuser": True,
                "phone": "01000000000",
                "territory": "HQ - Cairo",
                "employee_code": "ADM-001",
            },
        )
        if created:
            admin_user.set_password("admin123")
            admin_user.save()

        rep1, created = User.objects.get_or_create(
            username="rep1",
            defaults={
                "first_name": "أحمد",
                "last_name": "منصور",
                "email": "rep1@weapharma.local",
                "role": User.Role.REP,
                "phone": "01012345678",
                "territory": "شرق القاهرة - مدينة نصر",
                "employee_code": "REP-101",
            },
        )
        if created:
            rep1.set_password("rep123")
            rep1.save()

        rep2, created = User.objects.get_or_create(
            username="rep2",
            defaults={
                "first_name": "سارة",
                "last_name": "خالد",
                "email": "rep2@weapharma.local",
                "role": User.Role.REP,
                "phone": "01198765432",
                "territory": "الجيزة - المهندسين والدقي",
                "employee_code": "REP-102",
            },
        )
        if created:
            rep2.set_password("rep123")
            rep2.save()

        # Skip rest if products already seeded
        if Product.objects.exists():
            self.stdout.write(self.style.SUCCESS("Demo data already present. Skipping re-seed."))
            return

        # 2. Pharma Products
        products_spec = [
            ("MED-001", "أوجمنتين 1 جم (14 قرص)", "مضادات حيوية", "118.00", "85.00", 180, 20),
            ("MED-002", "بانادول إكسترا (24 قرص)", "مسكنات", "52.00", "36.00", 320, 30),
            ("MED-003", "كونجستال أقراص (20 قرص)", "برد وإنفلونزا", "44.00", "30.00", 240, 25),
            ("MED-004", "أوميبرازول 20 مجم (14 كبسولة)", "جهاز هضمي", "68.00", "45.00", 150, 20),
            ("MED-005", "فيتامين سي 1000 فوار", "فيتامينات", "75.00", "50.00", 14, 20),
            ("MED-006", "كيتوفان 50 مجم (20 كبسولة)", "مسكنات", "38.00", "24.00", 210, 25),
            ("MED-007", "أنتينال 200 مجم (24 كبسولة)", "جهاز هضمي", "55.00", "38.00", 8, 15),
            ("MED-008", "أنسولين لانتوس قلم", "سكري", "245.00", "195.00", 65, 10),
        ]
        products = []
        for sku, name, cat, retail, cost, qty, thresh in products_spec:
            products.append(
                Product.objects.create(
                    sku=sku,
                    name=name,
                    category=cat,
                    retail_price=Decimal(retail),
                    cost_price=Decimal(cost),
                    stock_qty=qty,
                    low_stock_threshold=thresh,
                )
            )

        # 3. Customers with realistic Cairo / Giza GPS coordinates
        customers_spec = [
            ("CUST-001", "صيدلية الشفاء الحديثة", "01022334455", "شارع عباس العقاد، مدينة نصر", "30.056100", "31.330100", "30000.00", rep1),
            ("CUST-002", "صيدلية النور الكبرى", "01133445566", "شارع مكرم عبيد، مدينة نصر", "30.062500", "31.345200", "25000.00", rep1),
            ("CUST-003", "صيدلية الأمل - مصر الجديدة", "01244556677", "ميدان روكسي، مصر الجديدة", "30.091200", "31.318900", "20000.00", rep1),
            ("CUST-004", "مخزن السلام للأدوية", "01055667788", "التجمع الخامس، القاهرة الجديدة", "30.013100", "31.431000", "50000.00", rep1),
            ("CUST-005", "صيدلية الدقي المركزية", "01166778899", "شارع التحرير، الدقي، الجيزة", "30.038500", "31.211900", "25000.00", rep2),
            ("CUST-006", "صيدلية الحياة - المهندسين", "01277889900", "شارع جامعة الدول، المهندسين", "30.055800", "31.201500", "30000.00", rep2),
        ]
        customers = []
        for code, name, phone, addr, lat, lng, limit, rep in customers_spec:
            customers.append(
                Customer.objects.create(
                    code=code,
                    name=name,
                    phone=phone,
                    address=addr,
                    latitude=Decimal(lat),
                    longitude=Decimal(lng),
                    credit_limit=Decimal(limit),
                    assigned_rep=rep,
                )
            )

        # 4. Today's Daily Route Visits
        today = timezone.localdate()
        now = timezone.now()

        v1 = Visit.objects.create(
            rep=rep1,
            customer=customers[0],
            scheduled_date=today,
            status=Visit.Status.COMPLETED,
            check_in_lat=Decimal("30.056150"),
            check_in_lng=Decimal("31.330180"),
            check_in_time=now - timedelta(hours=3),
            completed_at=now - timedelta(hours=2, minutes=30),
            notes="تم تسليم الطلبية وتحصيل دفعة نقدية",
        )
        v2 = Visit.objects.create(
            rep=rep1,
            customer=customers[1],
            scheduled_date=today,
            status=Visit.Status.CHECKED_IN,
            check_in_lat=Decimal("30.062490"),
            check_in_lng=Decimal("31.345150"),
            check_in_time=now - timedelta(minutes=45),
            notes="جاري مراجعة نواقص الصيدلية",
        )
        Visit.objects.create(
            rep=rep1,
            customer=customers[2],
            scheduled_date=today,
            status=Visit.Status.PENDING,
            notes="زيارة متابعة وتحصيل",
        )
        Visit.objects.create(
            rep=rep1,
            customer=customers[3],
            scheduled_date=today,
            status=Visit.Status.PENDING,
            notes="عرض أصناف جديدة",
        )
        v5 = Visit.objects.create(
            rep=rep2,
            customer=customers[4],
            scheduled_date=today,
            status=Visit.Status.COMPLETED,
            check_in_lat=Decimal("30.038550"),
            check_in_lng=Decimal("31.211940"),
            check_in_time=now - timedelta(hours=2),
            completed_at=now - timedelta(hours=1, minutes=20),
            notes="تمت الزيارة بنجاح",
        )
        Visit.objects.create(
            rep=rep2,
            customer=customers[5],
            scheduled_date=today,
            status=Visit.Status.PENDING,
            notes="طلبية أسبوعية",
        )

        # 5. Sample Sales Orders across recent days (for Analytics Charts)
        order1 = create_sales_order(
            rep=rep1,
            customer=customers[0],
            visit=v1,
            discount=Decimal("50.00"),
            notes="طلبية صباحية - مدينة نصر",
            created_at=now - timedelta(hours=2, minutes=45),
            items_data=[
                {"product_id": products[0].id, "quantity": 15},
                {"product_id": products[1].id, "quantity": 25},
                {"product_id": products[3].id, "quantity": 10},
            ],
        )
        order2 = create_sales_order(
            rep=rep1,
            customer=customers[1],
            visit=v2,
            notes="طلبية نواقص",
            created_at=now - timedelta(days=2),
            items_data=[
                {"product_id": products[2].id, "quantity": 30},
                {"product_id": products[5].id, "quantity": 20},
            ],
        )
        order3 = create_sales_order(
            rep=rep2,
            customer=customers[4],
            visit=v5,
            discount=Decimal("100.00"),
            notes="طلبية الدقي المركزية",
            created_at=now - timedelta(hours=1, minutes=30),
            items_data=[
                {"product_id": products[7].id, "quantity": 12},
                {"product_id": products[0].id, "quantity": 10},
            ],
        )
        create_sales_order(
            rep=rep2,
            customer=customers[5],
            notes="طلبية الأسبوع الماضي",
            created_at=now - timedelta(days=5),
            items_data=[
                {"product_id": products[1].id, "quantity": 40},
                {"product_id": products[4].id, "quantity": 5},
            ],
        )

        # 6. Sample Payment Collections
        create_payment_collection(
            rep=rep1,
            customer=customers[0],
            sales_order=order1,
            amount=Decimal("2000.00"),
            payment_method=PaymentCollection.PaymentMethod.CASH,
            notes="دفعة نقدية وقت التسليم",
            collected_at=now - timedelta(hours=2, minutes=35),
        )
        create_payment_collection(
            rep=rep1,
            customer=customers[1],
            sales_order=order2,
            amount=Decimal("1500.00"),
            payment_method=PaymentCollection.PaymentMethod.BANK_TRANSFER,
            notes="تحويل بنكي",
            collected_at=now - timedelta(days=1),
        )
        create_payment_collection(
            rep=rep2,
            customer=customers[4],
            sales_order=order3,
            amount=Decimal("2500.00"),
            payment_method=PaymentCollection.PaymentMethod.CASH,
            notes="تحصيل نقدي",
            collected_at=now - timedelta(hours=1, minutes=20),
        )

        # 7. Rep GPS Location Pings (for Live Map)
        RepLocationLog.objects.create(
            rep=rep1,
            latitude=Decimal("30.062490"),
            longitude=Decimal("31.345150"),
            accuracy=12.5,
            timestamp=now - timedelta(minutes=10),
        )
        RepLocationLog.objects.create(
            rep=rep2,
            latitude=Decimal("30.044200"),
            longitude=Decimal("31.206800"),
            accuracy=15.0,
            timestamp=now - timedelta(minutes=6),
        )

        self.stdout.write(
            self.style.SUCCESS(
                "Successfully seeded WEA Field Sales demo data! "
                "(admin/admin123, rep1/rep123, rep2/rep123)"
            )
        )
