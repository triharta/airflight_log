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
  const FlightsData({
    required this.flights,
    this.updatedAt,
    this.isAdmin = false,
    this.today,
  });

  final List<Flight> flights;
  final DateTime? updatedAt;
  final bool isAdmin;
  final String? today;
}

class FlightHourEntry {
  const FlightHourEntry({
    this.id,
    required this.date,
    required this.registration,
    required this.pic,
    this.sic = '',
    this.route = '',
    this.blockOff = '',
    this.blockOn = '',
    required this.durationHours,
    this.remarks = '',
  });

  factory FlightHourEntry.fromJson(Map<String, dynamic> json) =>
      FlightHourEntry(
        id: json['id'] as int?,
        date: json['date'] as String? ?? '',
        registration: json['registration'] as String? ?? '',
        pic: json['pic'] as String? ?? '',
        sic: json['sic'] as String? ?? '',
        route: json['route'] as String? ?? '',
        blockOff: json['blockOff'] as String? ?? '',
        blockOn: json['blockOn'] as String? ?? '',
        durationHours: (json['durationHours'] as num?)?.toDouble() ?? 0,
        remarks: json['remarks'] as String? ?? '',
      );

  final int? id;
  final String date;
  final String registration;
  final String pic;
  final String sic;
  final String route;
  final String blockOff;
  final String blockOn;
  final double durationHours;
  final String remarks;

  Map<String, dynamic> toJson() => {
    'date': date,
    'registration': registration,
    'pic': pic,
    'sic': sic,
    'route': route,
    'blockOff': blockOff,
    'blockOn': blockOn,
    'durationHours': durationHours,
    'remarks': remarks,
  };
}

class ServiceLogEntry {
  const ServiceLogEntry({
    this.id,
    required this.date,
    required this.registration,
    required this.serviceType,
    this.aircraftHours = 0,
    this.nextDueHours,
    this.technician = '',
    this.status = 'selesai',
    this.notes = '',
  });

  factory ServiceLogEntry.fromJson(Map<String, dynamic> json) =>
      ServiceLogEntry(
        id: json['id'] as int?,
        date: json['date'] as String? ?? '',
        registration: json['registration'] as String? ?? '',
        serviceType: json['serviceType'] as String? ?? '',
        aircraftHours: (json['aircraftHours'] as num?)?.toDouble() ?? 0,
        nextDueHours: (json['nextDueHours'] as num?)?.toDouble(),
        technician: json['technician'] as String? ?? '',
        status: json['status'] as String? ?? 'selesai',
        notes: json['notes'] as String? ?? '',
      );

  final int? id;
  final String date;
  final String registration;
  final String serviceType;
  final double aircraftHours;
  final double? nextDueHours;
  final String technician;
  final String status;
  final String notes;

  Map<String, dynamic> toJson() => {
    'date': date,
    'registration': registration,
    'serviceType': serviceType,
    'aircraftHours': aircraftHours,
    if (nextDueHours != null) 'nextDueHours': nextDueHours,
    'technician': technician,
    'status': status,
    'notes': notes,
  };
}

class FlightsApi {
  FlightsApi({
    required String baseUrl,
    required String apiKey,
    http.Client? client,
  }) : _baseUrl = baseUrl.replaceAll(RegExp(r'/+$'), ''),
       _authToken = apiKey,
       _client = client ?? http.Client();

  final String _baseUrl;
  String _authToken;
  final http.Client _client;

  void setAuthToken(String token) {
    _authToken = token;
  }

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
    final isAdmin = body['isAdmin'] == true;
    final today = body['today'] as String?;
    return FlightsData(
      flights: flights,
      updatedAt: updatedAt,
      isAdmin: isAdmin,
      today: today,
    );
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

  Future<List<FlightHourEntry>> fetchFlightHours() async {
    final response = await _send('GET', '/api/flight-hours');
    if (response.statusCode != 200) throw _failure(response);
    final body = jsonDecode(response.body) as Map<String, dynamic>;
    final entries = body['entries'] as List<dynamic>? ?? const [];
    return entries
        .map((e) => FlightHourEntry.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  Future<FlightHourEntry> createFlightHour(FlightHourEntry entry) async {
    final response = await _send('POST', '/api/flight-hours', entry.toJson());
    if (response.statusCode != 201) throw _failure(response);
    return FlightHourEntry.fromJson(
      jsonDecode(response.body) as Map<String, dynamic>,
    );
  }

  Future<void> deleteFlightHour(int id) async {
    final response = await _send('DELETE', '/api/flight-hours/$id');
    if (response.statusCode != 200) throw _failure(response);
  }

  Future<List<ServiceLogEntry>> fetchServiceLogs() async {
    final response = await _send('GET', '/api/service-logs');
    if (response.statusCode != 200) throw _failure(response);
    final body = jsonDecode(response.body) as Map<String, dynamic>;
    final entries = body['entries'] as List<dynamic>? ?? const [];
    return entries
        .map((e) => ServiceLogEntry.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  Future<ServiceLogEntry> createServiceLog(ServiceLogEntry entry) async {
    final response = await _send('POST', '/api/service-logs', entry.toJson());
    if (response.statusCode != 201) throw _failure(response);
    return ServiceLogEntry.fromJson(
      jsonDecode(response.body) as Map<String, dynamic>,
    );
  }

  Future<void> deleteServiceLog(int id) async {
    final response = await _send('DELETE', '/api/service-logs/$id');
    if (response.statusCode != 200) throw _failure(response);
  }

  Future<http.Response> _send(
    String method,
    String path, [
    Object? body,
  ]) async {
    final request = http.Request(method, Uri.parse('$_baseUrl$path'))
      ..headers['Authorization'] = 'Bearer $_authToken'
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
