import 'package:flutter/services.dart';

final class ReportFonts {
  const ReportFonts(this.regular, this.bold);
  final ByteData regular, bold;
}

abstract interface class ReportFontLoader {
  Future<ReportFonts> load();
}

final class AssetReportFontLoader implements ReportFontLoader {
  const AssetReportFontLoader();
  @override
  Future<ReportFonts> load() async {
    // AssetBundle implementations may return SynchronousFuture. Await each
    // byte buffer directly; Future.wait can lose synchronous completions.
    final regular = await rootBundle.load('assets/fonts/NotoSans-Regular.ttf');
    final bold = await rootBundle.load('assets/fonts/NotoSans-Bold.ttf');
    return ReportFonts(regular, bold);
  }
}
