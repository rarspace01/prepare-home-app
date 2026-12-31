import 'dart:convert';

import 'package:core_calc/core_calc.dart';
import 'package:http/http.dart' as http;

import '../data/database.dart';
import '../data/repository.dart';

class ProductSuggestion {
  const ProductSuggestion({required this.name, this.packSize, this.unit});

  final String name;
  final double? packSize;
  final PackUnit? unit;
}

enum LookupFailure { notFound, offline }

class LookupException implements Exception {
  const LookupException(this.reason);

  final LookupFailure reason;
}

/// Product lookup: local cache first, network only when [allowNetwork] is set.
/// The request carries nothing but the barcode.
class OpenFoodFacts {
  OpenFoodFacts(this._repo, {http.Client? client})
    : _client = client ?? http.Client();

  final Repository _repo;
  final http.Client _client;

  static bool isValidBarcode(String code) =>
      RegExp(r'^\d{8,14}$').hasMatch(code);

  Future<ProductSuggestion?> cached(String ean) async {
    final hit = await _repo.cachedBarcode(ean);
    return hit == null
        ? null
        : ProductSuggestion(
            name: hit.name,
            packSize: hit.packSize,
            unit: hit.unit,
          );
  }

  Future<ProductSuggestion> fetch(String ean) async {
    if (!isValidBarcode(ean)) {
      throw const LookupException(LookupFailure.notFound);
    }
    final http.Response response;
    try {
      response = await _client
          .get(
            Uri.https('world.openfoodfacts.org', '/api/v2/product/$ean.json', {
              'fields':
                  'product_name,product_name_de,brands,quantity,'
                  'product_quantity,product_quantity_unit',
            }),
            headers: const {'User-Agent': 'Vorratswacht/0.1 (Flutter)'},
          )
          .timeout(const Duration(seconds: 10));
    } catch (_) {
      throw const LookupException(LookupFailure.offline);
    }
    if (response.statusCode == 404) {
      throw const LookupException(LookupFailure.notFound);
    }
    if (response.statusCode != 200) {
      throw const LookupException(LookupFailure.offline);
    }
    final ProductSuggestion? result;
    try {
      result = parseProduct(
        jsonDecode(utf8.decode(response.bodyBytes)) as Map<String, dynamic>,
      );
    } catch (_) {
      throw const LookupException(LookupFailure.notFound);
    }
    if (result == null) throw const LookupException(LookupFailure.notFound);
    await _repo.cacheBarcode(
      CachedBarcode(
        ean: ean,
        name: result.name,
        packSize: result.packSize,
        unit: result.unit,
        fetchedAt: _repo.now(),
      ),
    );
    return result;
  }

  static ProductSuggestion? parseProduct(Map<String, dynamic> json) {
    final product = json['product'];
    if (product is! Map<String, dynamic>) return null;
    String text(String key) => (product[key]?.toString() ?? '').trim();
    var name = text('product_name_de');
    if (name.isEmpty) name = text('product_name');
    if (name.isEmpty) return null;
    final brand = text('brands').split(',').first.trim();
    if (brand.isNotEmpty && !name.toLowerCase().contains(brand.toLowerCase())) {
      name = '$name ($brand)';
    }
    final pack =
        parseQuantity(text('quantity')) ??
        parseQuantity(
          '${text('product_quantity')} ${text('product_quantity_unit')}',
        );
    return ProductSuggestion(name: name, packSize: pack?.$1, unit: pack?.$2);
  }

  /// Reads `500 g`, `1,5 l`, `6 x 1.5 L` or `75 cl`.
  static (double, PackUnit)? parseQuantity(String text) {
    final m = RegExp(
      r'(?:(\d+)\s*[x×*]\s*)?(\d+(?:[.,]\d+)?)\s*(kg|g|ml|cl|dl|l)\b',
      caseSensitive: false,
    ).firstMatch(text);
    if (m == null) return null;
    final count = int.parse(m[1] ?? '1');
    final value = double.parse(m[2]!.replaceAll(',', '.')) * count;
    if (value <= 0) return null;
    return switch (m[3]!.toLowerCase()) {
      'kg' => (value, PackUnit.kg),
      'g' => (value, PackUnit.g),
      'ml' => (value, PackUnit.ml),
      'cl' => (value * 10, PackUnit.ml),
      'dl' => (value * 100, PackUnit.ml),
      _ => (value, PackUnit.l),
    };
  }
}
