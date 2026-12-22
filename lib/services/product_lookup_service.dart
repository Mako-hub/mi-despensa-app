import 'dart:convert';
import 'package:mi_despensa_app/l10n/app_strings.dart';
import 'package:http/http.dart' as http;
import 'package:flutter/foundation.dart';

class ExternalProduct {
  final String name;
  final String? brand;
  final String? imageUrl;
  final String? category;
  final String? quantity;
  final List<String> allergens;

  ExternalProduct({
    required this.name,
    this.brand,
    this.imageUrl,
    this.category,
    this.quantity,
    this.allergens = const [],
  });

  static String? _firstNonEmpty(List<dynamic> candidates) {
    for (final c in candidates) {
      if (c is String && c.trim().isNotEmpty) {
        return c.trim();
      }
    }
    return null;
  }

  factory ExternalProduct.fromJson(Map<String, dynamic> json) {
    final product = (json['product'] as Map<String, dynamic>?) ?? {};

    final name = _firstNonEmpty([
          product['product_name_es'],
          product['product_name'],
          product['generic_name_es'],
          product['generic_name'],
        ]) ??
        AppStrings.translate(
            AppStrings.currentLocaleCode, 'unknown_product_fallback');

    final rawBrands = _firstNonEmpty([product['brands']]);
    final brand = rawBrands?.split(',').first.trim();

    final imageUrl = _firstNonEmpty([
      product['image_front_url'],
      product['image_url'],
    ]);

    String? category;
    final tags = product['categories_tags'];
    if (tags is List && tags.isNotEmpty) {
      final raw = tags.first.toString();
      final cleaned = raw.contains(':') ? raw.split(':').last : raw;
      category = cleaned.replaceAll('-', ' ').trim();
    } else {
      final rawCat = _firstNonEmpty([product['categories']]);
      category = rawCat?.split(',').first.trim();
    }

    final quantity = _firstNonEmpty([product['quantity']]);

    final rawAllergens = product['allergens_tags'];
    final allergens = <String>[];
    if (rawAllergens is List) {
      for (final a in rawAllergens) {
        final raw = a.toString();
        final cleaned = (raw.contains(':') ? raw.split(':').last : raw)
            .replaceAll('-', ' ')
            .trim();
        if (cleaned.isNotEmpty) allergens.add(cleaned);
      }
    }

    return ExternalProduct(
      name: name,
      brand: (brand != null && brand.isNotEmpty) ? brand : null,
      imageUrl: imageUrl,
      category: (category != null && category.isNotEmpty) ? category : null,
      quantity: quantity,
      allergens: allergens,
    );
  }
}

class ProductLookupService {
  static const String _baseUrl =
      'https://world.openfoodfacts.org/api/v2/product';

  final http.Client _client;

  ProductLookupService({http.Client? client})
      : _client = client ?? http.Client();

  Future<ExternalProduct?> lookupByBarcode(String barcode) async {
    final trimmed = barcode.trim();
    if (trimmed.isEmpty) return null;

    try {
      final response = await _client.get(
        Uri.parse('$_baseUrl/$trimmed.json'),
        // Los navegadores no permiten enviar User-Agent manualmente.
        headers: {
          if (!kIsWeb)
            'User-Agent': 'MiDespensaApp/1.0 (Flutter Restaurant Inventory)',
        },
      ).timeout(const Duration(seconds: 10));

      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        if (data is Map<String, dynamic> && data['status'] == 1) {
          return ExternalProduct.fromJson(data);
        }
      }
      return null;
    } catch (e) {
      debugPrint('Error looking up product: $e');
      return null;
    }
  }
}
