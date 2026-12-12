# ezcon_geo_example

App ví dụ của SDK Flutter `ezcon_geo`: gõ tìm địa điểm → chọn gợi ý → lấy chi tiết → vẽ tuyến xe máy / ô tô từ trung tâm Sa Đéc trên bản đồ.

## Mẫu lấy khoá từ server

- `lib/app_config.dart`: phía app. Gọi `GET https://api.your-company.example/app-config` (server **của bạn**), nhận `{"maps_key": "ezg_pk_…"}`.
- `lib/main.dart`: `bootstrap()` lấy cấu hình → `EzconGeo.initialize(apiKey: config.mapsKey, onKeyRejected: …)`. Khoá bị từ chối thì hỏi lại server rồi `EzconGeo.setApiKey`.
- `lib/mock_backend.dart`: **giả lập server**, chỉ có trong ví dụ. App thật xoá file này và trỏ `configUrl` về backend thật.

Mã của app không chứa khoá. Để chạy ví dụ, đưa khoá cho "server giả" lúc build:

```sh
flutter run --dart-define=EZG_DEMO_KEY=ezg_pk_test_…
```

Khoá thử cần phạm vi `maps`, `search`, `route` và ràng buộc nền tảng khớp app ví dụ: package `vn.ezcon.ezcon_geo_example` (Android), bundle ID `vn.ezcon.ezconGeoExample` (iOS).
