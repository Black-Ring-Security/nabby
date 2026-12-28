/// Desktop design tokens: spacing, radii, and shell dimensions.
///
/// Colors and typography come from the existing Material 3 theme (built in
/// main.dart from the user's accent/theme settings), so light and dark
/// desktop modes follow the same tokens as the rest of the app.
abstract final class DesktopTokens {
  /// Expanded sidebar width.
  static const sidebarWidth = 248.0;

  /// Icon-only rail width when the sidebar is collapsed.
  static const sidebarRailWidth = 64.0;

  /// Below this window width the sidebar auto-collapses to the rail
  /// (unless the user explicitly expanded it).
  static const collapseBreakpoint = 900.0;

  static const spaceXs = 4.0;
  static const spaceSm = 8.0;
  static const spaceMd = 12.0;
  static const spaceLg = 16.0;
  static const spaceXl = 20.0;
  static const space2xl = 24.0;

  static const radiusSm = 8.0;
  static const radiusMd = 10.0;
  static const radiusLg = 12.0;

  /// Height of one sidebar navigation row.
  static const navRowHeight = 36.0;

  /// Widest centered content column for modal sheets on desktop.
  static const sheetMaxWidth = 720.0;
}
