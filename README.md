# ezcon_geo

SDK Flutter của **EZCON Geo**: bản đồ, tìm kiếm, đổi toạ độ ra địa chỉ, chỉ đường xe máy / ô tô và ma trận khoảng cách cho Việt Nam.

- Client cho API công khai v1 (`api/openapi/v1.yaml`): gợi ý khi gõ, chi tiết địa điểm, reverse, route, matrix.
- Widget bản đồ `EzconMap` bọc [`maplibre_gl`](https://pub.dev/packages/maplibre_gl), luôn hiện ghi công.
- Tự quản phiên gợi ý, thử lại có giãn cách, timeout, ánh xạ lỗi thống nhất với các SDK khác.
- Tiện ích: giải mã polyline, khung bao tuyến, định dạng khoảng cách / thời gian tiếng Việt.

> Mã nguồn: https://github.com/ezcon-dev/ezcon-geo-flutter (MIT).

## Yêu cầu

| | Tối thiểu |
|---|---|
| Flutter / Dart | 3.44 / 3.12 |
| Android | `minSdk 24`, quyền `INTERNET` trong `AndroidManifest.xml` |
| iOS | 15.5 (do `maplibre_gl` 0.28 yêu cầu) |
| `maplibre_gl` | `^0.28.1` |

## Cài đặt

```sh
flutter pub add ezcon_geo
```

hoặc khai báo trong `pubspec.yaml`:

```yaml
dependencies:
  ezcon_geo: ^1.0.0
```

## Khoá API: lấy từ server, không viết cứng

App chỉ dùng **khoá công khai** `ezg_pk_…`. SDK **từ chối khoá bí mật** `ezg_sk_…` ngay khi khởi tạo (lỗi `invalid_key`, không gửi gì lên mạng), để khoá bí mật không bao giờ nằm trong app.

Không build khoá vào app. App hỏi **server của chính bạn** lúc khởi động, nhận khoá như một giá trị cấu hình, rồi mới khởi tạo SDK:

```dart
Future<void> bootstrap() async {
  final config = await myBackend.fetchAppConfig(); // server của bạn trả {"maps_key": "ezg_pk_live_…"}
  await EzconGeo.initialize(
    apiKey: config.mapsKey,
    // 401 invalid_key / 403 key_inactive: khoá bị thu hồi hoặc đã xoay.
    onKeyRejected: (error) async {
      final fresh = await myBackend.fetchAppConfig();
      EzconGeo.setApiKey(fresh.mapsKey);
    },
  );
}
```

- Lưu cấu hình cuối cùng trên máy để lần mở sau dùng ngay; nhận được khoá mới thì dùng cho lần mở bản đồ kế tiếp.
- `setApiKey` đổi khoá cho các yêu cầu sau và các bản đồ mở sau. **Bản đồ đang mở giữ khoá cũ.**
- Đổi khoá chỉ cần đổi trên server; app bản cũ cũng nhận khoá mới ở lần khởi động sau.
- Trong console, ràng buộc khoá theo package Android / bundle ID iOS của app.

App ví dụ (`example/`) làm đúng mẫu này: `lib/app_config.dart` gọi server, `lib/mock_backend.dart` giả lập server (xoá file này trong app thật).

## Sử dụng

```dart
import 'package:ezcon_geo/ezcon_geo.dart';

await EzconGeo.initialize(apiKey: appConfig.mapsKey);

// Gợi ý khi gõ (không có toạ độ) → chi tiết địa điểm → chỉ đường.
final hits = await EzconGeo.search.autocomplete('chợ sa đéc', focus: here);
final place = await EzconGeo.search.place(hits.first.placeId);
final route = await EzconGeo.routing.route(
  [origin, place.location],
  mode: TravelMode.motorcycle,
);
print('${formatDistance(route.distanceM)} · ${formatDuration(route.durationS)}');
// "1,2 km · 3 phút"

// Toạ độ → địa chỉ (nhiều ứng viên, gần nhất trước) + xã / tỉnh.
final reverse = await EzconGeo.reverse(here, limit: 3);

// Ma trận tối đa 25 × 25.
final matrix = await EzconGeo.routing.matrix(sources, destinations, mode: TravelMode.car);
final cell = matrix.element(0, 1); // cell.status, cell.durationS, cell.distanceM
```

Toạ độ dùng `LatLng`, `LatLngBounds`, `CameraPosition` của `maplibre_gl` (SDK export lại), nên cùng một biến dùng được cho cả API lẫn bản đồ.

### Bản đồ

```dart
EzconMap(
  style: EzconStyle.streets,
  initialCamera: CameraPosition(target: here, zoom: 14),
  onMapCreated: (controller) => controller.showRoute(route),
)
```

`EzconMapController`:

| Hàm | Việc |
|---|---|
| `showRoute(route, {color, width, fitBounds = true, padding})` | Vẽ tuyến từ polyline (thay tuyến cũ), đưa camera vừa khung tuyến |
| `clearRoute()` | Xoá tuyến |
| `addMarker(latLng, {color, radius, …})`, `removeMarker`, `clearMarkers` | Điểm đánh dấu (vòng tròn MapLibre, không cần icon) |
| `fitBounds(bounds)`, `moveTo(latLng, zoom: …)` | Camera |
| `mapLibreController` | `MapLibreMapController` gốc, cho mọi thứ khác |

Các hàm vẽ tự chờ style nạp xong, nên gọi được ngay trong `onMapCreated`. Sau khi bản đồ đóng thì không làm gì (riêng `addMarker` báo `StateError`).

Nhiều khoá cùng lúc, hoặc test: dùng thẳng `EzconGeoClient` và truyền `client:` cho `EzconMap`.

Tham số khác của `EzconMap`, chuyển thẳng xuống `MapLibreMap`:

| Tham số | Việc |
|---|---|
| `onCameraMoveStarted(reason)` | Camera bắt đầu chạy; `reason` là `CameraMoveReason.gesture` (ngón tay người dùng) hay `programmatic` |
| `onCameraMove(position)` | Camera đang chạy; chỉ gọi khi `trackCameraPosition: true` |
| `onCameraIdle()` | Camera dừng |
| `onMapIdle()` | Đã vẽ xong mọi ô trong khung nhìn; dùng làm tín hiệu "khung hình đầy đủ đầu tiên" (vd gỡ lớp che) |
| `attributionButtonMargins`, `compassViewPosition`, `compassViewMargins` | Đặt nút (i) và la bàn tránh thanh trên, tấm dưới. Nút (i) không ẩn được |
| `foregroundLoadColor` | Màu nền lúc chưa có ô (mặc định trong suốt) |

**Ảnh biểu tượng tự vẽ** (`mapLibreController.addImage`): luôn truyền `pixelRatio`, vd `addImage(name, png, false, MediaQuery.devicePixelRatioOf(context))`. Không truyền thì Android và iOS coi mỗi điểm ảnh là một điểm ảnh thiết bị, nên ảnh 96 px chỉ còn 32 điểm trên máy 3x.

### Tải trước vùng bản đồ (Android, iOS)

```dart
await EzconOffline.download(
  bounds: LatLngBounds(southwest: sw, northeast: ne),
  minZoom: 12, // tối đa z15: ô nền tới z14, địa điểm và khối nhà chỉ có z15
  metadata: {'name': 'cao-lanh', 'at': DateTime.now().toIso8601String()},
  onProgress: (percent) {},
  onDone: () {},
  onError: (e) {}, // e.code, vd TILE_COUNT_LIMIT_EXCEEDED
);
final regions = await EzconOffline.list();
await EzconOffline.delete(regions.first.id);
```

- Mỗi ô tải về tính là một lượt `maps`, như ô xem trên màn.
- Khoá nằm trong URL ô; MapLibre lưu đệm theo URL. **Đổi khoá thì vùng đã tải theo khoá cũ không dùng được nữa**: tải lại sau khi đổi khoá.
- Định nghĩa vùng chứa URL style kèm khoá: không ghi log `OfflineRegion`.
- Không cần tự đặt `Cache-Control` cho ô: `gateway` trả ô có phiên bản với `max-age` 1 năm, font 30 ngày, style 5 phút.

### Phiên gợi ý

SDK tự quản: lần `autocomplete` đầu mở phiên (mã ngẫu nhiên 22 ký tự URL-safe từ `Random.secure()`), các lần gõ tiếp dùng lại; `place()` gửi kèm rồi đóng phiên; phiên quá 3 phút thì mở phiên mới. Phiên chỉ để đếm lượng dùng. `search.endSession()` đóng phiên khi người dùng bỏ tìm kiếm. Truyền `session:` nếu muốn tự quản.

### Lỗi

Mọi lỗi là `EzconGeoException` với `code`, `statusCode`, `message`, `requestId`, `retryAfter`, `retryable`, `isKeyRejected`.

| `code` | Khi nào | SDK tự thử lại? |
|---|---|---|
| `invalid_argument` | Tham số sai; SDK kiểm trước khi gửi (chuỗi 2–200 ký tự, `limit` 1–10, 2–8 điểm, ma trận ≤ 25 × 25) | Không |
| `missing_key`, `invalid_key`, `key_inactive` | Khoá thiếu / sai / bị khoá. Hai mã sau gọi `onKeyRejected` | Không |
| `scope_denied`, `key_restricted` | Khoá thiếu phạm vi; sai nền tảng | Không |
| `not_found`, `route_unsnappable_point`, `route_out_of_bounds` | Không có địa điểm; điểm xa đường; ngoài vùng dữ liệu | Không |
| `rate_limited` | Quá tốc độ (kèm `Retry-After`) | Có (GET) |
| `quota_exceeded` | Hết hạn mức tháng | Không |
| `unavailable` | 502 / 503 / 504 | Có (GET) |
| `internal` | Lỗi máy chủ, hoặc response không đúng đặc tả | Không |
| `network` | Không kết nối được, hết thời gian chờ | Có (GET) |

- **Timeout** mặc định 10 s mỗi lần gửi (`timeout:`).
- **Thử lại** chỉ với GET, tối đa `maxRetries` (mặc định 2) lần, giãn cách luỹ thừa có jitter (300 ms × 2ⁿ, nhân ngẫu nhiên 0,5–1), không sớm hơn `Retry-After`, tối đa 10 s; `Retry-After` > 10 s thì trả lỗi ngay. **Không bao giờ thử lại POST** (`route`, `matrix`).

### Tiện ích

- `decodePolyline(encoded, precision)`; `route.points` đã giải mã sẵn theo `polyline_precision`.
- `computeBounds(points)`, `route.bounds`.
- `formatDistance(m)`: `850 m`, `1,2 km`, `15 km`. `formatDuration(s)`: `dưới 1 phút`, `2 phút`, `1 giờ 2 phút`.

## Ghi công (bắt buộc)

Khối nhà © Microsoft, Google, Overture Maps Foundation (ODbL); địa điểm © Overture Maps Foundation (Overture Places: CDLA-Permissive-2.0, một phần Apache-2.0). `EzconMap` **luôn** hiện dòng "EZCON Geo"; chỉ đổi được góc (`attributionAlignment`), **không có tuỳ chọn tắt**. Nút (i) của MapLibre luôn có, mở ghi công của các nguồn khác (Microsoft, Google, Overture Maps Foundation) lấy từ style. Điều khoản dịch vụ cấm che hay ẩn ghi công.

## Riêng tư

SDK không gửi telemetry, không thu thập gì ngoài nội dung của chính yêu cầu. Header gửi kèm: `Authorization`, `Accept`, `X-Ezg-Sdk: flutter/1.0.0`, và trên Android / iOS `X-Ezg-Platform` + `X-Ezg-App-Id` (package / bundle ID, đọc một lần lúc `initialize` qua `package_info_plus`).

## Giới hạn của bản 1.0.0

- **Chưa có phần native riêng.** Chưa gửi SHA-256 chứng chỉ ký của app Android; chỉ gửi package name. Ràng buộc Android "package + SHA-256" ở `docs/KEYS.md` cần `gateway` chấp nhận thiếu SHA-256 cho tới bản 1.x có phần native.
- **Chưa có `MapViewPool`** (giữ lại MapView đã nạp style để mở bản đồ nhanh hơn trên Android): để bản 1.x.
- **Ô bản đồ, font, style** mang khoá và danh tính app qua query `?key=…&app=android:<package>` (hoặc `ios:<bundle id>`), không qua header. `maplibre_gl` 0.28 có `setHttpHeaders` / `setCustomHeaders` nhưng chúng áp cho **mọi** bản đồ trong app (không giữ được khoá riêng cho bản đồ đang mở) và không chạy trên web, nên bản 1.0.0 không dùng.
- Web và desktop: không có danh tính app (không gửi `X-Ezg-Platform`, không có `app=`); khoá web ràng buộc theo `Origin`.
- Header nền tảng giả mạo được; lớp bảo vệ chính là phạm vi hẹp, hạn mức và thu hồi nhanh (`docs/KEYS.md` mục 8).
- Chưa có token ngắn hạn (`tokenProvider`), geocode chuỗi địa chỉ, đổi địa chỉ cũ → mới.
- Đổi `style` của một `EzconMap` đang mở sẽ nạp lại style; tuyến và điểm đã vẽ có thể mất, cần vẽ lại.

## Phát triển

```sh
flutter pub get
dart format --set-exit-if-changed .
flutter analyze
flutter test --concurrency=2   # gồm các ca chung ở test/conformance/*.json (chép từ repo ezcon-geo-js)
```

App ví dụ:

```sh
cd example
flutter run --dart-define=EZG_DEMO_KEY=ezg_pk_test_…
```

Khoá thử phải được ràng buộc cho package `vn.ezcon.ezcon_geo_example` (Android) / bundle ID `vn.ezcon.ezconGeoExample` (iOS).

## Giấy phép

Mã nguồn SDK theo giấy phép MIT, xem [LICENSE](LICENSE). Dữ liệu bản đồ và API không thuộc giấy phép này: cần khoá EZCON Geo và theo [Điều khoản dịch vụ](https://console-geo.ezcon.vn/terms).

Dữ liệu qua API: khối nhà © Microsoft, Google, Overture Maps Foundation (ODbL 1.0); địa điểm © Overture Maps Foundation (CDLA-Permissive-2.0, một phần Apache-2.0). Bản đồ phải luôn hiện ghi công; `EzconMap` tự làm việc này.

Các gói bên thứ ba SDK dùng giữ giấy phép riêng: `maplibre_gl`, `http`, `meta`, `package_info_plus` (BSD-3-Clause); `clock` (Apache-2.0).
