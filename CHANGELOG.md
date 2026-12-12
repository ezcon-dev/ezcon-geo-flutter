# Changelog

Theo [SemVer](https://semver.org/lang/vi/). SDK `1.x` ứng với API `v1`.

## 1.0.0 — 13/12/2026

Bản đầu tiên.

- `EzconGeo` (facade) và `EzconGeoClient`: `initialize`, `setApiKey`, `onKeyRejected`; từ chối khoá bí mật `ezg_sk_…`.
- `search.autocomplete`, `search.place` với phiên gợi ý tự quản (đóng khi gọi `place`, hết hạn sau 3 phút).
- `geocoding.reverse` / `EzconGeo.reverse`, `routing.route` (2–8 điểm, `motorcycle` / `car`), `routing.matrix` (tối đa 25 × 25).
- Kiểm tham số phía client, timeout 10 s, thử lại GET có giãn cách và jitter theo `Retry-After`; không thử lại POST.
- `EzconGeoException` với mã lỗi thống nhất theo `sdk/conformance/errors.json`.
- Header `X-Ezg-Sdk`, `X-Ezg-Platform`, `X-Ezg-App-Id`; `styleUrl` có `?key=` và `&app=`.
- `EzconMap` (bọc `maplibre_gl` ^0.28.1) luôn hiện dòng ghi công "EZCON Geo" và nút (i) của MapLibre (ghi công Microsoft, Google, Overture Maps Foundation); `EzconMapController.showRoute`, `clearRoute`, `addMarker`, `fitBounds`.
- `EzconMap` chuyển thêm xuống MapLibre: `onCameraMoveStarted` (kèm lý do: cử chỉ hay lệnh), `onCameraMove`, `onMapIdle`, `attributionButtonMargins`, `compassViewPosition`, `compassViewMargins`, `foregroundLoadColor`. Xuất lại `CameraMoveReason`, `CompassViewPosition`, `OfflineRegion` và các kiểu callback.
- `EzconOffline.download` / `list` / `delete`: tải trước vùng bản đồ bằng URL style kèm khoá, giới hạn z15, báo tiến độ (0–100), xong, lỗi.
- Tiện ích `decodePolyline`, `computeBounds`, `formatDistance`, `formatDuration`.
- App ví dụ lấy khoá từ server.

### Tương thích

| ezcon_geo | API | Flutter | Dart | maplibre_gl | Android | iOS |
|---|---|---|---|---|---|---|
| 1.0.0 | v1 | ≥ 3.44 | ≥ 3.12 | ^0.28.1 | minSdk 24 | 15.5 |
