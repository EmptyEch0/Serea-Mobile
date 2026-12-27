import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:serea/core/theme/app_typography.dart';

void main() {
  testWidgets('every theme font weight is bundled, so none is downloaded',
      (tester) async {
    GoogleFonts.config.allowRuntimeFetching = false;
    await tester.runAsync(() async {
      AppTypography.textTheme;
      await GoogleFonts.pendingFonts(); // throws if a file is missing
    });
  });
}
