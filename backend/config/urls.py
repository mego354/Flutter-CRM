from django.contrib import admin
from django.shortcuts import redirect
from django.urls import include, path
from drf_spectacular.views import (
    SpectacularAPIView,
    SpectacularRedocView,
    SpectacularSwaggerView,
)

from core.dashboard_views import dashboard_metrics_api, dashboard_view

admin.site.site_header = "WEA Pharma — Field Sales Admin"
admin.site.site_title = "WEA Field Sales Admin"
admin.site.index_title = "إدارة نظام مناديب المبيعات الميدانية"

urlpatterns = [
    path("", lambda request: redirect("dashboard"), name="root"),
    path("dashboard/", dashboard_view, name="dashboard"),
    path("admin/", admin.site.urls),
    # API & OpenAPI Docs
    path("api/schema/", SpectacularAPIView.as_view(), name="schema"),
    path("api/docs/", SpectacularSwaggerView.as_view(url_name="schema"), name="swagger-ui"),
    path("api/redoc/", SpectacularRedocView.as_view(url_name="schema"), name="redoc"),
    path("api/dashboard/metrics/", dashboard_metrics_api, name="dashboard-metrics"),
    path("api/", include("core.urls")),
]
