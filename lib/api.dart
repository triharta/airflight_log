import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

class ApiException implements Exception {
  const ApiException(this.message, [this.statusCode]);

  final String message;
  final int? statusCode;

  @override
  String toString() => message;
}

class Flight {
  const Flight({
    this.id,
    required this.date,
    this.registration = '',
    this.pic = '',
    this.sicPob = '',
    this.route = '',
    this.remark = '',
    this.submittedAt,
    this.origin,
  });

  factory Flight.fromJson(Map<String, dynamic> json) => Flight(
    id: json['id'] as int?,
    date: json['date'] as String? ?? '',
    registration: json['registration'] as String? ?? '',
    pic: json['pic'] as String? ?? '',
    sicPob: json['sicPob'] as String? ?? '',
    route: json['route'] as String? ?? '',
    remark: json['remark'] as String? ?? '',
    submittedAt: json['submittedAt'] as String?,
    origin: json['origin'] as String?,
  );

  final int? id;
  final String date;
  final String registration;
  final String pic;
  final String sicPob;
  final String route;
  final String remark;
  final String? submittedAt;
  final String? origin;

  bool get isManual => origin == 'manual';

  Map<String, dynamic> toJson() => {
    'date': date,
    'registration': registration,
    'pic': pic,
    'sicPob': sicPob,
    'route': route,
    'remark': remark,
    if (submittedAt != null && submittedAt!.isNotEmpty)
      'submittedAt': submittedAt,
  };
}

class FlightsData {
  const FlightsData({required this.flights, this.updatedAt});

  final List<Flight> flights;
  final DateTime? updatedAt;
}

class FlightsApi {
  FlightsApi({
    required String baseUrl,
    required this._apiKey,
    http.Client? client,
  }) : _baseUrl = baseUrl.replaceAll(RegExp(r'/+$'), ''),
       _client = client ?? http.Client();

  final String _baseUrl;
  final String _apiKey;
  final http.Client _client;

  Future<FlightsData> fetchFlights() async {
    final response = await _send('GET', '/api/flights');
    if (response.statusCode == 404) return const FlightsData(flights: []);
    if (response.statusCode != 200) throw _failure(response);

    final body = jsonDecode(response.body) as Map<String, dynamic>;
    final byDate = body['flightsByDate'] as Map<String, dynamic>? ?? const {};
    final flights =
        <Flight>[
          for (final group in byDate.values)
            for (final item in group as List<dynamic>)
              Flight.fromJson(item as Map<String, dynamic>),
        ]..sort((a, b) {
          final byDate = a.date.compareTo(b.date);
          return byDate != 0 ? byDate : (a.id ?? 0).compareTo(b.id ?? 0);
        });
    final updatedAt = body['updatedAt'] is String
        ? DateTime.tryParse(body['updatedAt'] as String)
        : null;
    return FlightsData(flights: flights, updatedAt: updatedAt);
  }

  Future<Flight> createFlight(Flight flight) async {
    final response = await _send('POST', '/api/flights', flight.toJson());
    if (response.statusCode != 201) throw _failure(response);
    return Flight.fromJson(jsonDecode(response.body) as Map<String, dynamic>);
  }

  Future<Flight> updateFlight(Flight flight) async {
    final response = await _send(
      'PUT',
      '/api/flights/${flight.id}',
      flight.toJson(),
    );
    if (response.statusCode != 200) throw _failure(response);
    return Flight.fromJson(jsonDecode(response.body) as Map<String, dynamic>);
  }

  Future<void> deleteFlight(int id) async {
    final response = await _send('DELETE', '/api/flights/$id');
    if (response.statusCode != 200) throw _failure(response);
  }

  Future<http.Response> _send(
    String method,
    String path, [
    Object? body,
  ]) async {
    final request = http.Request(method, Uri.parse('$_baseUrl$path'))
      ..headers['Authorization'] = 'Bearer $_apiKey'
      ..headers['Accept'] = 'application/json';
    if (body != null) {
      request.headers['Content-Type'] = 'application/json';
      request.body = jsonEncode(body);
    }
    try {
      final streamed = await _client
          .send(request)
          .timeout(const Duration(seconds: 15));
      return await http.Response.fromStream(streamed);
    } on TimeoutException {
      throw const ApiException(
        'Server tidak merespons dalam 15 detik. Coba lagi.',
      );
    } on http.ClientException {
      throw ApiException(
        'Tidak dapat terhubung ke $_baseUrl. Pastikan server API berjalan.',
      );
    }
  }

  ApiException _failure(http.Response response) {
    String? message;
    try {
      final decoded = jsonDecode(response.body);
      if (decoded is Map<String, dynamic> && decoded['error'] is String) {
        message = decoded['error'] as String;
      }
    } catch (_) {
      // Body bukan JSON, pakai pesan status di bawah.
    }
    return ApiException(
      message ?? 'Server mengembalikan status ${response.statusCode}.',
      response.statusCode,
    );
  }
}
