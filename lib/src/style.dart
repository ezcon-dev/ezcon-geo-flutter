/// Map styles served by EZCON Geo (`/v1/styles/{style}.json`).
enum EzconStyle {
  /// General-purpose street map with Vietnamese labels.
  streets('streets');

  const EzconStyle(this.id);

  /// Id used in the style URL.
  final String id;
}
