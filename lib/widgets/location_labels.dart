import 'package:flutter/material.dart';
import 'package:mi_despensa_app/l10n/app_strings.dart';
import 'package:mi_despensa_app/models/data_models.dart';
import 'package:mi_despensa_app/services/pdf_service.dart';
import 'package:printing/printing.dart';

/// PDF con la etiqueta QR de cada ubicación.
Future<void> shareLocationLabels(
  BuildContext context,
  List<InventoryLocation> locations,
  String restaurantName,
) async {
  if (locations.isEmpty) return;
  final lang = context.langCodeRead;
  final messenger = ScaffoldMessenger.of(context);
  try {
    final bytes = await PdfService.generateQrLabelsPdf(
      [
        for (final location in locations)
          QrLabelSpec(
            code: 'LOC:${location.id}',
            title: location.name,
            subtitle: location.isColdStorage
                ? AppStrings.translate(lang, 'qr_cold_subtitle', {
                    'min': location.minTempCelsius ?? 0,
                    'max': location.maxTempCelsius ?? 4,
                  })
                : AppStrings.translate(lang, 'qr_loc_subtitle'),
          ),
      ],
      AppStrings.translate(lang, 'qr_locations_pdf_title'),
      restaurantName,
      lang: lang,
    );
    await Printing.sharePdf(bytes: bytes, filename: 'qr_ubicaciones.pdf');
  } catch (e) {
    messenger.showSnackBar(SnackBar(
      content: Text(AppStrings.translate(lang, 'pdf_error', {'error': e})),
    ));
  }
}
