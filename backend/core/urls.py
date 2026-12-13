from django.urls import include, path
from rest_framework.routers import DefaultRouter
from rest_framework_simplejwt.views import TokenRefreshView

from .views import (
    CustomLoginView,
    CustomerViewSet,
    LocationPingView,
    MeView,
    OrderInvoicePdfView,
    PaymentCollectionViewSet,
    ProductViewSet,
    RepLocationLogViewSet,
    SalesOrderViewSet,
    SyncPullView,
    SyncPushView,
    VisitViewSet,
)

router = DefaultRouter()
router.register(r"products", ProductViewSet, basename="product")
router.register(r"customers", CustomerViewSet, basename="customer")
router.register(r"visits", VisitViewSet, basename="visit")
router.register(r"orders", SalesOrderViewSet, basename="order")
router.register(r"payments", PaymentCollectionViewSet, basename="payment")
router.register(r"locations", RepLocationLogViewSet, basename="location")

urlpatterns = [
    # JWT Auth
    path("auth/login/", CustomLoginView.as_view(), name="auth-login"),
    path("auth/refresh/", TokenRefreshView.as_view(), name="auth-refresh"),
    path("auth/me/", MeView.as_view(), name="auth-me"),
    # GPS Ping
    path("locations/ping/", LocationPingView.as_view(), name="locations-ping"),
    # Offline Sync
    path("sync/push/", SyncPushView.as_view(), name="sync-push"),
    path("sync/pull/", SyncPullView.as_view(), name="sync-pull"),
    # PDF Invoice (no trailing slash)
    path("orders/<int:pk>/invoice.pdf", OrderInvoicePdfView.as_view(), name="order-invoice-pdf"),
    # ViewSets
    path("", include(router.urls)),
]
