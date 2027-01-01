import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_bluetooth_serial/flutter_bluetooth_serial.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'api.dart';

enum BluetoothLinkState { idle, connecting, connected, syncing, error }

class BluetoothManager extends ChangeNotifier {
  BluetoothConnection? _connection;
  StreamSubscription<Uint8List>? _inputSubscription;
  final StringBuffer _received = StringBuffer();
  Completer<void>? _syncCompleter;
  String? _pendingRequestId;
  BluetoothLinkState state = BluetoothLinkState.idle;
  String? message;
  BluetoothDevice? device;
  BluetoothDevice? _lastDevice;
  List<BluetoothDevice> bondedDevices = [];
  Timer? _reconnectTimer;
  List<Flight>? _latestFlights;
  bool _manualDisconnect = false;
  bool _connectInProgress = false;
  bool _reconnecting = false;
  int _displayDurationSeconds = 3;
  Future<void> _syncChain = Future.value();

  bool get isConnected => _connection?.isConnected == true;

  Future<void> initialize() async {
    await refreshDevices();
    final prefs = await SharedPreferences.getInstance();
    final address = prefs.getString('esp32_bluetooth_address');
    for (final item in bondedDevices) {
      if (item.address == address) {
        _lastDevice = item;
        await connect(item);
        break;
      }
    }
    notifyListeners();
  }

  Future<void> reconnectNow() async {
    final target = _lastDevice;
    if (target == null || _connectInProgress) return;
    _reconnectTimer?.cancel();
    _reconnecting = false;
    await connect(target);
  }

  Future<void> refreshDevices() async {
    bondedDevices = await FlutterBluetoothSerial.instance.getBondedDevices();
    notifyListeners();
  }

  Future<void> connect(BluetoothDevice target, {bool retry = false}) async {
    if (_connectInProgress) return;
    _connectInProgress = true;
    if (!retry) _reconnectTimer?.cancel();
    await _closeConnection();
    _manualDisconnect = false;
    _lastDevice = target;
    state = BluetoothLinkState.connecting;
    message = 'Menghubungkan ke ${target.name ?? target.address}';
    notifyListeners();
    try {
      final connection = await BluetoothConnection.toAddress(target.address)
          .timeout(const Duration(seconds: 12));
      _connection = connection;
      device = target;
      _received.clear();
      _inputSubscription = connection.input?.listen(
        _onData,
        onDone: () => _onDisconnected(connection),
      );
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('esp32_bluetooth_address', target.address);
      state = BluetoothLinkState.connected;
      message = 'Terhubung ke ${target.name ?? target.address}';
    } catch (_) {
      state = BluetoothLinkState.error;
      message = 'Gagal terhubung ke ${target.name ?? target.address}';
      await _closeConnection();
    } finally {
      _connectInProgress = false;
    }
    notifyListeners();
    final flights = _latestFlights;
    if (isConnected && flights != null) {
      await syncFlights(flights);
    }
  }

  Future<void> _closeConnection() async {
    final subscription = _inputSubscription;
    final connection = _connection;
    _inputSubscription = null;
    _connection = null;
    device = null;
    try {
      await subscription?.cancel();
    } catch (_) {}
    try {
      await connection?.close();
    } catch (_) {}
  }

  Future<void> disconnect({bool keepError = false, bool manual = true}) async {
    if (manual) _manualDisconnect = true;
    if (manual) _reconnectTimer?.cancel();
    await _closeConnection();
    if (!keepError) {
      state = BluetoothLinkState.idle;
      message = 'ESP32 belum terhubung';
    }
    notifyListeners();
  }

  Future<void> syncFlights(
    List<Flight> flights, {
    int? displayDurationSeconds,
  }) {
    if (displayDurationSeconds != null) {
      _displayDurationSeconds = displayDurationSeconds.clamp(1, 3600);
    }
    _latestFlights = List<Flight>.of(flights);
    _syncChain = _syncChain.then((_) => _sendSync(flights));
    return _syncChain;
  }

  Future<void> _sendSync(List<Flight> flights) async {
    if (!isConnected) return;
    state = BluetoothLinkState.syncing;
    message = 'Mengirim ${flights.length} penerbangan ke ESP32';
    notifyListeners();
    final requestId = DateTime.now().millisecondsSinceEpoch.toString();
    _pendingRequestId = requestId;
    final completer = Completer<void>();
    _syncCompleter = completer;
    final payload = jsonEncode({
      'type': 'flight_sync',
      'requestId': requestId,
      'displayDurationSeconds': _displayDurationSeconds,
      'flights': flights.map((flight) => flight.toJson()).toList(),
    });
    final frame = 'AIRFLIGHT/1\n$payload\nEND\n';
    try {
      await _writePaced(Uint8List.fromList(utf8.encode(frame)));
      await completer.future.timeout(const Duration(seconds: 12));
      state = BluetoothLinkState.connected;
      message = 'ESP32 diperbarui, ${flights.length} penerbangan';
    } on TimeoutException {
      state = isConnected ? BluetoothLinkState.connected : BluetoothLinkState.error;
      message = 'ESP32 tidak mengirim konfirmasi';
    } catch (_) {
      state = BluetoothLinkState.error;
      message = 'Gagal mengirim data ke ESP32';
      if (!isConnected) _scheduleReconnect();
    } finally {
      if (identical(_syncCompleter, completer)) _syncCompleter = null;
      _pendingRequestId = null;
      notifyListeners();
    }
  }

  Future<void> _writePaced(Uint8List bytes) async {
    // ESP32 BluetoothSerial only buffers 512 bytes in its RX queue. Sending
    // smaller chunks with slightly more pacing avoids RX overflow / BT drops.
    const chunkSize = 64;
    for (var offset = 0; offset < bytes.length; offset += chunkSize) {
      final end = offset + chunkSize < bytes.length
          ? offset + chunkSize
          : bytes.length;
      final connection = _connection;
      if (connection == null) throw StateError('Not connected');
      connection.output.add(Uint8List.fromList(bytes.sublist(offset, end)));
      await connection.output.allSent.timeout(const Duration(seconds: 3));
      await Future<void>.delayed(const Duration(milliseconds: 30));
    }
  }

  void _onData(Uint8List data) {
    _received.write(utf8.decode(data, allowMalformed: true));
    final text = _received.toString();
    final lines = text.split('\n');
    _received
      ..clear()
      ..write(lines.removeLast());
    for (final line in lines) {
      if (!line.startsWith('{')) continue;
      try {
        final body = jsonDecode(line) as Map<String, dynamic>;
        final requestId = body['requestId'] as String?;
        if (_pendingRequestId != null && requestId != _pendingRequestId) {
          continue;
        }
        final completer = _syncCompleter;
        if (completer == null || completer.isCompleted) continue;
        if (body['type'] == 'sync_ack') {
          completer.complete();
        } else if (body['type'] == 'sync_error') {
          completer.completeError(
            ApiException(body['message'] as String? ?? 'ESP32 menolak data'),
          );
        }
      } catch (_) {
        // Ignore incomplete or diagnostic lines from the device.
      }
    }
  }

  void _onDisconnected(BluetoothConnection connection) {
    if (!identical(_connection, connection)) return;
    _connection = null;
    _inputSubscription = null;
    device = null;
    if (_manualDisconnect || _lastDevice == null || _reconnecting) return;

    state = BluetoothLinkState.idle;
    message = 'ESP32 terputus. Data cache di ESP32 tetap berjalan.';
    notifyListeners();
    _scheduleReconnect();
  }

  void _scheduleReconnect() {
    if (_reconnecting || _manualDisconnect || _lastDevice == null) return;
    _reconnecting = true;
    _reconnectTimer?.cancel();
    Future<void> attempt() async {
      final target = _lastDevice;
      if (target == null || _manualDisconnect || isConnected) {
        _reconnectTimer?.cancel();
        _reconnecting = false;
        return;
      }
      if (_connectInProgress) return;
      await connect(target, retry: true);
      if (isConnected) {
        _reconnectTimer?.cancel();
        _reconnecting = false;
      }
    }

    Future<void>.delayed(const Duration(seconds: 2), attempt);
    _reconnectTimer = Timer.periodic(
      const Duration(seconds: 5),
      (_) => attempt(),
    );
  }

  @override
  void dispose() {
    _manualDisconnect = true;
    _reconnectTimer?.cancel();
    _inputSubscription?.cancel();
    _connection?.dispose();
    _connectInProgress = false;
    _reconnecting = false;
    super.dispose();
  }
}
