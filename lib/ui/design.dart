import 'package:material_ui/material_ui.dart';

abstract final class ChagokColors {
  static const paper = Color(0xFFF6F7F9);
  static const ink = Color(0xFF111C2D);
  static const inkSecondary = Color(0xFF344054);
  static const muted = Color(0xFF667085);
  static const line = Color(0xFFE4E7EC);
  static const soft = Color(0xFFEEF0F4);
  static const surfaceWarm = Color(0xFFF8F9FB);
  static const accent = Color(0xFFF05A28);
  static const accentText = Color(0xFFB83B12);
  static const accentSoft = Color(0xFFFFF1EC);
  static const gold = accent;
  static const goldLight = accentSoft;
  static const green = Color(0xFF2E7D5B);
  static const greenLight = Color(0xFFECF7F1);
  static const red = Color(0xFFD9483B);
  static const redLight = Color(0xFFFEF2F2);
}

ThemeData chagokTheme() {
  final base = ThemeData(
    useMaterial3: true,
    fontFamily: 'NotoSansKR',
    scaffoldBackgroundColor: ChagokColors.paper,
    colorScheme: ColorScheme.fromSeed(
      seedColor: ChagokColors.ink,
      primary: ChagokColors.ink,
      surface: Colors.white,
      error: ChagokColors.red,
    ),
  );
  return base.copyWith(
    textTheme: base.textTheme.apply(
      bodyColor: ChagokColors.ink,
      displayColor: ChagokColors.ink,
    ),
    dividerColor: ChagokColors.line,
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: Colors.white,
      hintStyle: const TextStyle(color: ChagokColors.muted, fontSize: 12),
      contentPadding: const EdgeInsets.symmetric(horizontal: 15, vertical: 16),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(8),
        borderSide: const BorderSide(color: ChagokColors.line),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(8),
        borderSide: const BorderSide(color: ChagokColors.line),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(8),
        borderSide: const BorderSide(color: ChagokColors.gold),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size(double.infinity, 52),
        backgroundColor: ChagokColors.ink,
        foregroundColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        textStyle: const TextStyle(
          fontFamily: 'NotoSansKR',
          fontSize: 13,
          fontWeight: FontWeight.w600,
        ),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(double.infinity, 48),
        foregroundColor: ChagokColors.ink,
        side: const BorderSide(color: ChagokColors.line),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        textStyle: const TextStyle(fontFamily: 'NotoSansKR', fontSize: 12),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: ChagokColors.ink,
        textStyle: const TextStyle(fontFamily: 'NotoSansKR', fontSize: 11),
      ),
    ),
    snackBarTheme: SnackBarThemeData(
      backgroundColor: ChagokColors.ink,
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
    ),
  );
}

void showNotice(BuildContext context, String message) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(message)));
}

class PageHeader extends StatelessWidget {
  const PageHeader({
    super.key,
    required this.title,
    this.onBack,
    this.trailing,
  });

  final String title;
  final VoidCallback? onBack;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 48,
      child: Row(
        children: [
          if (onBack != null)
            IconButton(
              tooltip: '뒤로',
              onPressed: onBack,
              icon: const Icon(Icons.chevron_left, size: 21),
            )
          else
            const SizedBox(width: 22),
          Expanded(
            child: Text(
              title,
              style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
            ),
          ),
          ?trailing,
          const SizedBox(width: 12),
        ],
      ),
    );
  }
}

class FieldLabel extends StatelessWidget {
  const FieldLabel(this.text, {super.key});
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: Text(
      text,
      style: const TextStyle(fontSize: 11, color: ChagokColors.muted),
    ),
  );
}

class ChagokDialog extends StatelessWidget {
  const ChagokDialog({super.key, required this.title, required this.child});
  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) => Dialog(
    backgroundColor: Colors.white,
    elevation: 0,
    insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 360),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(22, 12, 22, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    title,
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                IconButton(
                  onPressed: () => Navigator.pop(context),
                  tooltip: '닫기',
                  icon: const Icon(
                    Icons.close,
                    size: 17,
                    color: ChagokColors.muted,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            child,
          ],
        ),
      ),
    ),
  );
}

Future<T?> openChagokDialog<T>(BuildContext context, Widget dialog) =>
    showDialog<T>(
      context: context,
      barrierColor: const Color(0xFF77806D).withValues(alpha: .48),
      builder: (_) => dialog,
    );
