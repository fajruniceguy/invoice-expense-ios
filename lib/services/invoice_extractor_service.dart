import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import '../models/extraction_result.dart';
import 'api_settings_storage.dart';

enum ExtractionStage {
  uploading('Uploading receipt...'),
  reading('Reading document & line items...'),
  validating('Validating arithmetic & grounding...');

  const ExtractionStage(this.label);
  final String label;
}

class HealthCheckResult {
  const HealthCheckResult({
    required this.status,
    required this.model,
    required this.endpoint,
    this.spentUsd,
    this.limitUsd,
    this.budgetExceeded = false,
    this.calls = 0,
  });

  final String status;
  final String model;
  final String endpoint;
  final String? spentUsd;
  final String? limitUsd;
  final bool budgetExceeded;
  final int calls;

  factory HealthCheckResult.fromJson(Map<String, dynamic> json) {
    final budget = json['budget'] as Map<String, dynamic>?;
    return HealthCheckResult(
      status: (json['status'] as String?) ?? 'unknown',
      model: (json['model'] as String?) ?? 'unknown',
      endpoint: (json['endpoint'] as String?) ?? '',
      spentUsd: budget?['spent_usd']?.toString(),
      limitUsd: budget?['limit_usd']?.toString(),
      budgetExceeded: (budget?['exceeded'] as bool?) ?? false,
      calls: (json['calls'] as num?)?.toInt() ?? 0,
    );
  }
}

class InvoiceExtractionException implements Exception {
  const InvoiceExtractionException(
    this.message, {
    this.statusCode,
    this.code,
    this.isCancelled = false,
  });

  final String message;
  final int? statusCode;
  final String? code;
  final bool isCancelled;

  @override
  String toString() => message;
}

class InvoiceExtractorService {
  InvoiceExtractorService({http.Client? client}) : _injectedClient = client;

  static const Duration extractTimeout = Duration(seconds: 120);
  static const Duration healthTimeout = Duration(seconds: 12);

  final http.Client? _injectedClient;

  Map<String, String> _authHeaders(ApiSettings settings) {
    if (!settings.hasBearerToken) return const <String, String>{};
    return <String, String>{
      'Authorization': 'Bearer ${settings.bearerToken.trim()}',
    };
  }

  Uri _buildUri(ApiSettings settings, String path) {
    final base = settings.normalizedBaseUrl;
    final parsed = Uri.tryParse('$base$path');
    if (parsed == null || !parsed.hasScheme || parsed.host.isEmpty) {
      throw const InvoiceExtractionException(
        'Invalid backend URL. Enter a valid http:// or https:// address.',
      );
    }
    return parsed;
  }

  Future<HealthCheckResult> checkHealth(ApiSettings settings) async {
    final uri = _buildUri(settings, '/health');
    final client = _injectedClient ?? http.Client();
    final shouldClose = _injectedClient == null;

    try {
      final response = await client
          .get(uri, headers: _authHeaders(settings))
          .timeout(healthTimeout);

      if (response.statusCode != 200) {
        throw _mapHttpError(response.statusCode, response.body);
      }

      final decoded = jsonDecode(response.body);
      if (decoded is! Map<String, dynamic>) {
        throw const InvoiceExtractionException(
          'Unexpected /health response format from server.',
        );
      }
      return HealthCheckResult.fromJson(decoded);
    } on TimeoutException {
      throw const InvoiceExtractionException(
        'Health check timed out after 12 seconds. Verify the server is running.',
      );
    } on FormatException {
      throw const InvoiceExtractionException(
        'Received malformed JSON from /health endpoint.',
      );
    } on http.ClientException catch (e) {
      throw InvoiceExtractionException(_connectionErrorMessage(settings, e));
    } finally {
      if (shouldClose) {
        client.close();
      }
    }
  }

  Future<ExtractionResult> extractInvoice({
    required Uint8List bytes,
    required String filename,
    required ApiSettings settings,
    void Function(ExtractionStage stage)? onStageChanged,
    void Function(VoidCallback cancel)? onCancelCallbackReady,
  }) async {
    final uri = _buildUri(settings, '/extract?compact=true');
    final client = _injectedClient ?? http.Client();
    final shouldClose = _injectedClient == null;
    var cancelled = false;

    onCancelCallbackReady?.call(() {
      cancelled = true;
      if (shouldClose) {
        client.close();
      }
    });

    Timer? readingTimer;
    Timer? validatingTimer;

    try {
      onStageChanged?.call(ExtractionStage.uploading);

      final request = http.MultipartRequest('POST', uri)
        ..headers.addAll(_authHeaders(settings))
        ..files.add(
          http.MultipartFile.fromBytes(
            'files',
            bytes,
            filename: filename.isEmpty ? 'receipt.jpg' : filename,
          ),
        );

      readingTimer = Timer(const Duration(milliseconds: 900), () {
        if (!cancelled) {
          onStageChanged?.call(ExtractionStage.reading);
        }
      });

      validatingTimer = Timer(const Duration(seconds: 6), () {
        if (!cancelled) {
          onStageChanged?.call(ExtractionStage.validating);
        }
      });

      final streamedResponse = await client.send(request).timeout(extractTimeout);
      final response =
          await http.Response.fromStream(streamedResponse).timeout(extractTimeout);

      if (cancelled) {
        throw const InvoiceExtractionException(
          'Extraction cancelled.',
          isCancelled: true,
        );
      }

      if (response.statusCode != 200) {
        throw _mapHttpError(response.statusCode, response.body);
      }

      final decoded = jsonDecode(response.body);
      if (decoded is! Map<String, dynamic>) {
        throw const InvoiceExtractionException(
          'Unexpected JSON format returned by /extract.',
        );
      }

      final result = ExtractionResult.fromJson(decoded);
      if (result.status != 'ok') {
        throw InvoiceExtractionException(
          result.error ?? 'Extraction ended with status "${result.status}".',
          code: result.status,
        );
      }
      return result;
    } on TimeoutException {
      if (cancelled) {
        throw const InvoiceExtractionException(
          'Extraction cancelled.',
          isCancelled: true,
        );
      }
      throw const InvoiceExtractionException(
        'Extraction timed out after 120 seconds. Vision models can take longer on multi-page PDFs—please retry or try a smaller image.',
      );
    } on FormatException {
      throw const InvoiceExtractionException(
        'Malformed JSON returned from extraction server.',
      );
    } on http.ClientException catch (e) {
      if (cancelled) {
        throw const InvoiceExtractionException(
          'Extraction cancelled.',
          isCancelled: true,
        );
      }
      throw InvoiceExtractionException(_connectionErrorMessage(settings, e));
    } finally {
      readingTimer?.cancel();
      validatingTimer?.cancel();
      if (shouldClose) {
        client.close();
      }
    }
  }

  InvoiceExtractionException _mapHttpError(int statusCode, String body) {
    String? serverCode;
    String? serverMessage;

    try {
      final decoded = jsonDecode(body);
      if (decoded is Map<String, dynamic>) {
        final errorObj = decoded['error'];
        if (errorObj is Map<String, dynamic>) {
          serverCode = errorObj['code'] as String?;
          serverMessage = errorObj['message'] as String?;
        }
      }
    } catch (_) {
      // Ignore non-JSON error bodies and fall back to status defaults.
    }

    final detail = serverMessage ?? _defaultStatusMessage(statusCode);
    return InvoiceExtractionException(
      detail,
      statusCode: statusCode,
      code: serverCode,
    );
  }

  String _defaultStatusMessage(int statusCode) {
    switch (statusCode) {
      case 400:
        return 'The uploaded file could not be read. Try a clear JPG, PNG, or PDF.';
      case 401:
        return 'Unauthorized (401). Check your Bearer token in API Settings.';
      case 413:
        return 'File exceeds the server upload size limit (413).';
      case 422:
        return 'Document refused or too many pages (422).';
      case 502:
        return 'Upstream LLM provider error (502). Please retry shortly.';
      case 503:
        return 'Server cost cap reached (503).';
      default:
        return 'Server returned HTTP $statusCode.';
    }
  }

  String _connectionErrorMessage(
    ApiSettings settings,
    http.ClientException error,
  ) {
    final base = settings.normalizedBaseUrl;
    if (kIsWeb) {
      return 'Could not reach $base (${error.message}). Make sure the FastAPI server is running on localhost/127.0.0.1 so CORS allows browser requests, or use "Try Sample AI Receipt (Demo)".';
    }
    return 'Could not connect to $base (${error.message}). Check that the backend is running and reachable on your network.';
  }
}
