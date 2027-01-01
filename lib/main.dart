import 'dart:convert';

import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'api.dart';
import 'bluetooth_manager.dart';
import 'format.dart';
import 'logbooks_page.dart';
import 'theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await dotenv.load(fileName: 'config.env', isOptional: true);
  runApp(const AirFlightApp());
}

class AirFlightApp extends StatelessWidget {
  const AirFlightApp({super.key});
  @override
  Widget build(BuildContext context) {
    final baseUrl = dotenv.maybeGet(
      'API_BASE_URL',
      fallback: 'http://localhost:3000',
    )!;
    final apiKey = dotenv.maybeGet('API_KEY', fallback: '')!;
    return MaterialApp(
      title: 'Air Flight Log',
      debugShowCheckedModeBanner: false,
      theme: buildFlightLogTheme(),
      locale: const Locale('id', 'ID'),
      supportedLocales: const [Locale('id', 'ID'), Locale('en', 'US')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      home: FlightLogPage(
        api: FlightsApi(baseUrl: baseUrl, apiKey: apiKey),
        bluetooth: BluetoothManager(),
      ),
    );
  }
}

class FlightLogPage extends StatefulWidget {
  const FlightLogPage({super.key, required this.api, required this.bluetooth});
  final FlightsApi api;
  final BluetoothManager bluetooth;
  @override
  State<FlightLogPage> createState() => _FlightLogPageState();
}

class _FlightLogPageState extends State<FlightLogPage> {
  List<Flight> _flights = [];
  DateTime? _updatedAt;
  String? _error;
  bool _loading = true;
  String _query = '';
  String _dateFilter = 'all';
  String _sourceFilter = 'all';
  int _displayDurationSeconds = 3;
  List<String> _espFlightOrderKeys = [];
  late final GoogleSignIn _googleSignIn = GoogleSignIn(
    scopes: const ['email', 'profile'],
    serverClientId: dotenv.maybeGet('GOOGLE_CLIENT_ID'),
  );
  GoogleSignInAccount? _googleUser;
  bool _isAdmin = false;
  int _navIndex = 0;

  @override
  void initState() {
    super.initState();
    widget.bluetooth.addListener(_bluetoothChanged);
    widget.bluetooth.initialize();
    WidgetsBinding.instance.addPostFrameCallback((_) => _initAsync());
  }

  Future<void> _initAsync() async {
    await _restoreGoogleSignIn();
    if (mounted) await _load();
  }

  Future<void> _restoreGoogleSignIn() async {
    try {
      final account = await _googleSignIn.signInSilently();
      if (account == null) return;
      final auth = await account.authentication;
      if (auth.idToken != null && auth.idToken!.isNotEmpty) {
        widget.api.setAuthToken(auth.idToken!);
      }
      if (mounted) {
        setState(() => _googleUser = account);
      }
    } catch (_) {
      // Tetap gunakan API_KEY fallback jika silent sign-in tidak tersedia.
    }
  }

  Future<void> _handleGoogleAuth() async {
    if (_googleUser != null) {
      final logout = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Akun Google'),
          content: Text(
            'Masuk sebagai ${_googleUser!.displayName ?? _googleUser!.email}\n'
            '(${_googleUser!.email})\n\n'
            'Akses: ${_isAdmin ? 'Admin (Semua Rekapan Database)' : 'Pengguna (Jadwal Hari Ini)'}',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Tutup'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Keluar'),
            ),
          ],
        ),
      );
      if (logout == true) {
        await _googleSignIn.signOut();
        final fallbackKey = dotenv.maybeGet('API_KEY', fallback: '')!;
        widget.api.setAuthToken(fallbackKey);
        if (mounted) {
          setState(() => _googleUser = null);
          _message('Keluar dari akun Google.');
          await _load();
        }
      }
      return;
    }

    try {
      final account = await _googleSignIn.signIn();
      if (account == null) return;
      final auth = await account.authentication;
      if (auth.idToken != null && auth.idToken!.isNotEmpty) {
        widget.api.setAuthToken(auth.idToken!);
      }
      if (!mounted) return;
      setState(() => _googleUser = account);
      _message('Masuk sebagai ${account.email}');
      await _load();
    } catch (e) {
      if (!mounted) return;
      _message('Login Google gagal: $e', error: true);
    }
  }

  void _bluetoothChanged() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    widget.bluetooth.removeListener(_bluetoothChanged);
    widget.bluetooth.dispose();
    super.dispose();
  }

  static const _cacheFlightsKey = 'cached_flights_json';
  static const _cacheUpdatedAtKey = 'cached_flights_updated_at';

  Future<void> _saveLocalCache(List<Flight> flights, DateTime? updatedAt) async {
    final prefs = await SharedPreferences.getInstance();
    final encoded = jsonEncode(
      flights
          .map(
            (f) => {
              ...f.toJson(),
              if (f.id != null) 'id': f.id,
              if (f.origin != null) 'origin': f.origin,
            },
          )
          .toList(),
    );
    await prefs.setString(_cacheFlightsKey, encoded);
    if (updatedAt != null) {
      await prefs.setString(_cacheUpdatedAtKey, updatedAt.toIso8601String());
    }
  }

  Future<FlightsData?> _loadLocalCache() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_cacheFlightsKey);
    if (raw == null || raw.isEmpty) return null;
    try {
      final decoded = jsonDecode(raw) as List<dynamic>;
      final flights = decoded
          .map((item) => Flight.fromJson(item as Map<String, dynamic>))
          .toList();
      final updatedRaw = prefs.getString(_cacheUpdatedAtKey);
      final updatedAt = updatedRaw != null ? DateTime.tryParse(updatedRaw) : null;
      return FlightsData(flights: flights, updatedAt: updatedAt);
    } catch (_) {
      return null;
    }
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final result = await widget.api.fetchFlights();
      await _saveLocalCache(result.flights, result.updatedAt);
      if (!mounted) return;
      setState(() {
        _flights = result.flights;
        _isAdmin = result.isAdmin;
        if (_dateFilter != 'all' &&
            !_flights.any((f) => f.date == _dateFilter)) {
          _dateFilter = 'all';
        }
        _espFlightOrderKeys = _flights.map(_flightKey).toList();
        _updatedAt = result.updatedAt;
        _loading = false;
        _syncToEsp();
      });
    } on ApiException catch (error) {
      final cached = await _loadLocalCache();
      if (!mounted) return;
      if (cached != null && cached.flights.isNotEmpty) {
        setState(() {
          _flights = cached.flights;
          _espFlightOrderKeys = _flights.map(_flightKey).toList();
          _updatedAt = cached.updatedAt;
          _loading = false;
        });
        _syncToEsp();
        _message(
          'Mode offline: menggunakan data lokal (${cached.flights.length} penerbangan).',
        );
      } else {
        setState(() {
          _error = error.message;
          _loading = false;
        });
      }
    }
  }

  List<Flight> get _visibleFlights {
    final query = _query.trim().toLowerCase();
    return _flights.where((flight) {
      final dateMatches = _dateFilter == 'all' || flight.date == _dateFilter;
      final sourceMatches =
          _sourceFilter == 'all' ||
          (_sourceFilter == 'manual' && flight.isManual) ||
          (_sourceFilter == 'scrape' && !flight.isManual);
      final text =
          '${flight.registration} ${flight.pic} ${flight.sicPob} ${flight.route} ${flight.remark}'
              .toLowerCase();
      return dateMatches &&
          sourceMatches &&
          (query.isEmpty || text.contains(query));
    }).toList();
  }

  List<String> get _dates =>
      _flights.map((flight) => flight.date).toSet().toList()..sort();

  Future<void> _openEditor([Flight? flight]) async {
    final saved = await showDialog<Flight>(
      context: context,
      builder: (_) => FlightEditorDialog(flight: flight),
    );
    if (saved == null || !mounted) return;
    try {
      final result = flight == null
          ? await widget.api.createFlight(saved)
          : await widget.api.updateFlight(saved);
      if (!mounted) return;
      setState(() {
        _flights = [..._flights.where((item) => item.id != result.id), result]
          ..sort(_flightSort);
      });
      await _syncToEsp();
      _message(
        flight == null ? 'Penerbangan ditambahkan.' : 'Penerbangan diperbarui.',
      );
    } on ApiException catch (error) {
      _message(error.message, error: true);
    }
  }

  Future<void> _delete(Flight flight) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Hapus penerbangan?'),
        content: Text(
          'Data ${flight.registration.isEmpty ? flight.route : 'REG ${flight.registration}'} akan dihapus dari database.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Batal'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Hapus'),
          ),
        ],
      ),
    );
    if (confirmed != true || flight.id == null || !mounted) return;
    try {
      await widget.api.deleteFlight(flight.id!);
      if (!mounted) return;
      setState(() => _flights.removeWhere((item) => item.id == flight.id));
      await _syncToEsp();
      _message('Penerbangan dihapus.');
    } on ApiException catch (error) {
      _message(error.message, error: true);
    }
  }

  List<Flight> get _espFlights {
    final byKey = {for (final flight in _flights) _flightKey(flight): flight};
    final ordered = _espFlightOrderKeys
        .map((key) => byKey[key])
        .whereType<Flight>()
        .toList();
    ordered.addAll(
      _flights.where(
        (flight) => !ordered.any((item) => _flightKey(item) == _flightKey(flight)),
      ),
    );
    return ordered;
  }

  Future<void> _syncToEsp() => widget.bluetooth.syncFlights(
    _espFlights,
    displayDurationSeconds: _displayDurationSeconds,
  );

  Future<void> _openEspSettings() async {
    final durationController = TextEditingController(
      text: _displayDurationSeconds.toString(),
    );
    final order = List<String>.of(_espFlightOrderKeys);
    final saved = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: const Text('Pengaturan tampilan ESP32'),
          content: SingleChildScrollView(
            child: SizedBox(
              width: 420,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(
                    controller: durationController,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                      labelText: 'Durasi per penerbangan (detik)',
                    ),
                  ),
                  const SizedBox(height: 16),
                  const Align(
                    alignment: Alignment.centerLeft,
                    child: Text('Urutan penerbangan (tahan lalu geser)'),
                  ),
                  const SizedBox(height: 8),
                  SizedBox(
                    height: 220,
                    child: ReorderableListView(
                      onReorderItem: (oldIndex, newIndex) {
                        setDialogState(() {
                          final item = order.removeAt(oldIndex);
                          order.insert(newIndex, item);
                        });
                      },
                      children: [
                        for (final key in order)
                          ListTile(
                            key: ValueKey(key),
                            leading: const Icon(Icons.drag_handle),
                            title: Text(_flightLabel(key)),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('Batal'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              child: const Text('Simpan & kirim'),
            ),
          ],
        ),
      ),
    );
    final seconds = int.tryParse(durationController.text.trim());
    Future<void>.delayed(
      const Duration(milliseconds: 300),
      durationController.dispose,
    );
    if (saved != true || seconds == null || seconds < 1 || !mounted) return;
    setState(() {
      _displayDurationSeconds = seconds.clamp(1, 3600);
      _espFlightOrderKeys = order;
    });
    await _syncToEsp();
  }

  String _flightKey(Flight flight) =>
      '${flight.date}|${flight.registration}|${flight.pic}|${flight.sicPob}|${flight.route}|${flight.remark}';

  String _flightLabel(String key) {
    final flight = _flights.firstWhere((item) => _flightKey(item) == key);
    return '${flight.date} · ${flight.registration.isEmpty ? flight.route : flight.registration}';
  }

  static int _flightSort(Flight a, Flight b) {
    final date = a.date.compareTo(b.date);
    return date == 0 ? (a.id ?? 0).compareTo(b.id ?? 0) : date;
  }

  void _message(String text, {bool error = false}) {
    if (!mounted) return;
    ScaffoldMessenger.maybeOf(context)?.showSnackBar(
      SnackBar(content: Text(text), backgroundColor: error ? danger : ink),
    );
  }

  @override
  Widget build(BuildContext context) {
    final visible = _visibleFlights;
    return Scaffold(
      appBar: AppBar(
        title: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.flight_outlined, size: 22),
            const SizedBox(width: 8),
            Flexible(
              child: Text(
                _navIndex == 0
                    ? 'Air Flight Log'
                    : _navIndex == 1
                    ? 'Log Jam Terbang'
                    : 'Log Service Pesawat',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: _googleUser != null
                ? 'Akun: ${_googleUser!.email}'
                : 'Login dengan Google',
            onPressed: _handleGoogleAuth,
            icon: Icon(
              _googleUser != null
                  ? Icons.verified_user_outlined
                  : Icons.account_circle_outlined,
            ),
          ),
          IconButton(
            tooltip: 'Atur tampilan ESP32',
            onPressed: _openEspSettings,
            icon: const Icon(Icons.tune),
          ),
          _BluetoothStatus(manager: widget.bluetooth, flights: _espFlights),
          const SizedBox(width: 4),
        ],
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _navIndex,
        backgroundColor: surface,
        indicatorColor: const Color(0xFFE0F2FE),
        onDestinationSelected: (index) {
          if (index == _navIndex) return;
          setState(() => _navIndex = index);
        },
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.flight_takeoff_outlined),
            selectedIcon: Icon(Icons.flight_takeoff, color: primary),
            label: 'Jadwal',
          ),
          NavigationDestination(
            icon: Icon(Icons.schedule_outlined),
            selectedIcon: Icon(Icons.schedule, color: primary),
            label: 'Jam Terbang',
          ),
          NavigationDestination(
            icon: Icon(Icons.build_outlined),
            selectedIcon: Icon(Icons.build, color: primary),
            label: 'Service',
          ),
        ],
      ),
      floatingActionButton: _navIndex == 0
          ? FloatingActionButton.extended(
              onPressed: () => _openEditor(),
              icon: const Icon(Icons.add),
              label: const Text('Tambah penerbangan'),
              tooltip: 'Tambah penerbangan',
            )
          : null,
      body: _navIndex != 0
          ? LogbooksPage(
              api: widget.api,
              initialTab: _navIndex - 1,
              embedded: true,
            )
          : SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) {
            final wide = constraints.maxWidth >= 760;
            return RefreshIndicator(
              onRefresh: _load,
              color: signal,
              child: ListView(
                padding: EdgeInsets.fromLTRB(
                  wide ? 40 : 20,
                  28,
                  wide ? 40 : 20,
                  110,
                ),
                children: [
                  _Header(
                    total: _flights.length,
                    manual: _flights.where((item) => item.isManual).length,
                  ),
                  const SizedBox(height: 24),
                  _Filters(
                    dates: _dates,
                    selectedDate: _dateFilter,
                    selectedSource: _sourceFilter,
                    query: _query,
                    onDateChanged: (value) =>
                        setState(() => _dateFilter = value),
                    onSourceChanged: (value) =>
                        setState(() => _sourceFilter = value),
                    onQueryChanged: (value) => setState(() => _query = value),
                  ),
                  const SizedBox(height: 16),
                  if (_loading)
                    const _LoadingState()
                  else if (_error != null)
                    _ErrorState(message: _error!, onRetry: _load)
                  else if (_flights.isEmpty)
                    _EmptyState(onAdd: () => _openEditor())
                  else if (visible.isEmpty)
                    const _NoResultsState()
                  else
                    ...visible.map(
                      (flight) => Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: FlightCard(
                          flight: flight,
                          onEdit: () => _openEditor(flight),
                          onDelete: () => _delete(flight),
                        ),
                      ),
                    ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}

class _BluetoothStatus extends StatelessWidget {
  const _BluetoothStatus({required this.manager, required this.flights});
  final BluetoothManager manager;
  final List<Flight> flights;

  @override
  Widget build(BuildContext context) => IconButton(
    tooltip: manager.isConnected ? 'Kirim ulang ke ESP32' : 'Pilih ESP32',
    onPressed: () async {
      if (manager.isConnected) {
        await manager.syncFlights(flights);
      } else {
        await showDialog<void>(
          context: context,
          builder: (_) =>
              BluetoothDeviceDialog(manager: manager, flights: flights),
        );
      }
    },
    icon: Icon(
      manager.isConnected
          ? Icons.bluetooth_connected
          : Icons.bluetooth_disabled,
      color: manager.isConnected ? primary : inkMuted,
    ),
  );
}

class BluetoothDeviceDialog extends StatefulWidget {
  const BluetoothDeviceDialog({
    super.key,
    required this.manager,
    required this.flights,
  });
  final BluetoothManager manager;
  final List<Flight> flights;
  @override
  State<BluetoothDeviceDialog> createState() => _BluetoothDeviceDialogState();
}

class _BluetoothDeviceDialogState extends State<BluetoothDeviceDialog> {
  @override
  void initState() {
    super.initState();
    widget.manager.addListener(_update);
    widget.manager.refreshDevices();
  }

  void _update() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    widget.manager.removeListener(_update);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Hubungkan ESP32'),
    content: SizedBox(
      width: 360,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (widget.manager.message != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Text(
                widget.manager.message!,
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ),
          if (widget.manager.bondedDevices.isEmpty)
            const Text(
              'Tidak ada perangkat tersimpan. Pair ESP32 melalui pengaturan Bluetooth Android terlebih dahulu.',
            )
          else
            Flexible(
              child: ListView(
                shrinkWrap: true,
                children: widget.manager.bondedDevices
                    .map(
                      (device) => ListTile(
                        leading: const Icon(Icons.developer_board),
                        title: Text(device.name ?? 'Perangkat tanpa nama'),
                        subtitle: Text(device.address),
                        onTap: () async {
                          await widget.manager.connect(device);
                          if (context.mounted && widget.manager.isConnected) {
                            await widget.manager.syncFlights(widget.flights);
                            if (context.mounted) Navigator.pop(context);
                          }
                        },
                      ),
                    )
                    .toList(),
              ),
            ),
        ],
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Batal'),
      ),
    ],
  );
}

class _Header extends StatelessWidget {
  const _Header({required this.total, required this.manual});
  final int total, manual;
  @override
  Widget build(BuildContext context) => Row(
    crossAxisAlignment: CrossAxisAlignment.end,
    children: [
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Buku penerbangan',
              style: Theme.of(context).textTheme.headlineMedium
                  ?.copyWith(fontWeight: FontWeight.w800, color: ink),
            ),
            const SizedBox(height: 6),
            Text(
              'Catat, cari, dan perbarui data jadwal penerbangan.',
              style: Theme.of(context).textTheme.bodyLarge
                  ?.copyWith(color: inkMuted),
            ),
          ],
        ),
      ),
      Card(
        color: inputSurface,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                '$total',
                style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                  color: signal,
                  fontWeight: FontWeight.w800,
                  fontFamily: 'monospace',
                ),
              ),
              Text(
                manual == 0 ? 'data tersinkron' : '$manual input manual',
                style: Theme.of(context).textTheme.bodySmall
                    ?.copyWith(color: inkMuted),
              ),
            ],
          ),
        ),
      ),
    ],
  );
}

class _Filters extends StatelessWidget {
  const _Filters({
    required this.dates,
    required this.selectedDate,
    required this.selectedSource,
    required this.query,
    required this.onDateChanged,
    required this.onSourceChanged,
    required this.onQueryChanged,
  });
  final List<String> dates;
  final String selectedDate, selectedSource, query;
  final ValueChanged<String> onDateChanged, onSourceChanged, onQueryChanged;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      TextField(
        onChanged: onQueryChanged,
        decoration: const InputDecoration(
          labelText: 'Cari penerbangan',
          hintText: 'Cari registrasi, PIC, atau rute',
          prefixIcon: Icon(Icons.search),
        ),
      ),
      const SizedBox(height: 10),
      Row(
        children: [
          Expanded(
            child: DropdownButtonFormField<String>(
              initialValue: selectedDate,
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'Tanggal'),
              items: [
                const DropdownMenuItem(
                  value: 'all',
                  child: Text('Semua tanggal'),
                ),
                ...dates.map(
                  (date) => DropdownMenuItem(
                    value: date,
                    child: Text(formatLongDate(date)),
                  ),
                ),
              ],
              onChanged: (value) {
                if (value != null) onDateChanged(value);
              },
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: DropdownButtonFormField<String>(
              initialValue: selectedSource,
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'Sumber'),
              items: const [
                DropdownMenuItem(value: 'all', child: Text('Semua sumber')),
                DropdownMenuItem(value: 'scrape', child: Text('Spreadsheet')),
                DropdownMenuItem(value: 'manual', child: Text('Input manual')),
              ],
              onChanged: (value) {
                if (value != null) onSourceChanged(value);
              },
            ),
          ),
        ],
      ),
    ],
  );
}

class FlightCard extends StatelessWidget {
  const FlightCard({
    super.key,
    required this.flight,
    required this.onEdit,
    required this.onDelete,
  });
  final Flight flight;
  final VoidCallback onEdit, onDelete;
  @override
  Widget build(BuildContext context) => Card(
    child: Padding(
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(
                Icons.calendar_month_outlined,
                size: 18,
                color: primary,
              ),
              const SizedBox(width: 7),
              Expanded(
                child: Text(
                  formatLongDate(flight.date),
                  style: Theme.of(context).textTheme.titleMedium
                      ?.copyWith(fontWeight: FontWeight.w700),
                ),
              ),
              Chip(
                label: Text(flight.isManual ? 'Manual' : 'Spreadsheet'),
                backgroundColor: flight.isManual
                    ? const Color(0xFFF9DDD1)
                    : const Color(0xFFDCE4EC),
                side: BorderSide.none,
              ),
              const SizedBox(width: 4),
              IconButton(
                onPressed: onEdit,
                tooltip: 'Edit penerbangan',
                icon: const Icon(Icons.edit_outlined),
              ),
              IconButton(
                onPressed: onDelete,
                tooltip: 'Hapus penerbangan',
                icon: const Icon(Icons.delete_outline, color: danger),
              ),
            ],
          ),
          const Divider(height: 24),
          Row(
            children: [
              Expanded(
                child: _Field(
                  label: 'Registrasi',
                  value: flight.registration.isEmpty
                      ? 'Belum diisi'
                      : flight.registration,
                ),
              ),
              Expanded(
                child: _Field(
                  label: 'PIC',
                  value: flight.pic.isEmpty ? 'Belum diisi' : flight.pic,
                ),
              ),
              Expanded(
                child: _Field(
                  label: 'SIC / POB',
                  value: flight.sicPob.isEmpty ? 'Belum diisi' : flight.sicPob,
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Icon(Icons.route_outlined, size: 18, color: primary),
              const SizedBox(width: 7),
              Expanded(
                child: Text(
                  flight.route.isEmpty ? 'Rute belum diisi' : flight.route,
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                    color: primary,
                    fontFamily: 'monospace',
                  ),
                ),
              ),
            ],
          ),
          if (flight.remark.isNotEmpty) ...[
            const SizedBox(height: 5),
            Text(
              flight.remark,
              style: Theme.of(context).textTheme.bodyMedium
                  ?.copyWith(color: inkMuted),
            ),
          ],
        ],
      ),
    ),
  );
}

class _Field extends StatelessWidget {
  const _Field({required this.label, required this.value});
  final String label, value;
  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(
        label,
        style: Theme.of(context).textTheme.labelMedium
            ?.copyWith(color: inkMuted),
      ),
      const SizedBox(height: 4),
      Text(
        value,
        style: Theme.of(context).textTheme.titleMedium
            ?.copyWith(fontWeight: FontWeight.w700, fontFamily: 'monospace'),
      ),
    ],
  );
}

class _LoadingState extends StatelessWidget {
  const _LoadingState();
  @override
  Widget build(BuildContext context) => const Center(
    child: Padding(
      padding: EdgeInsets.all(56),
      child: Column(
        children: [
          CircularProgressIndicator(),
          SizedBox(height: 16),
          Text('Memuat data penerbangan...'),
        ],
      ),
    ),
  );
}

class _EmptyState extends StatelessWidget {
  const _EmptyState({required this.onAdd});
  final VoidCallback onAdd;
  @override
  Widget build(BuildContext context) => _StatePanel(
    icon: Icons.flight_outlined,
    title: 'Belum ada penerbangan',
    message: 'Database belum berisi data. Tambahkan penerbangan pertama untuk mulai mencatat.',
    action: FilledButton.icon(
      onPressed: onAdd,
      icon: const Icon(Icons.add),
      label: const Text('Tambah data'),
    ),
  );
}

class _NoResultsState extends StatelessWidget {
  const _NoResultsState();
  @override
  Widget build(BuildContext context) => const _StatePanel(
    icon: Icons.search_off,
    title: 'Tidak ada hasil',
    message:
        'Tidak ada penerbangan yang cocok dengan pencarian atau tanggal ini.',
  );
}

class _ErrorState extends StatelessWidget {
  const _ErrorState({required this.message, required this.onRetry});
  final String message;
  final VoidCallback onRetry;
  @override
  Widget build(BuildContext context) => _StatePanel(
    icon: Icons.cloud_off_outlined,
    title: 'Data belum bisa dimuat',
    message: message,
    action: OutlinedButton.icon(
      onPressed: onRetry,
      icon: const Icon(Icons.refresh),
      label: const Text('Coba lagi'),
    ),
  );
}

class _StatePanel extends StatelessWidget {
  const _StatePanel({
    required this.icon,
    required this.title,
    required this.message,
    this.action,
  });
  final IconData icon;
  final String title;
  final String message;
  final Widget? action;

  @override
  Widget build(BuildContext context) => Card(
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 42),
      child: Column(
        children: [
          Icon(icon, size: 42, color: signal),
          const SizedBox(height: 14),
          Text(
            title,
            style: Theme.of(context).textTheme.titleLarge
                ?.copyWith(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 7),
          Text(
            message,
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.bodyLarge
                ?.copyWith(color: inkMuted),
          ),
          if (action != null) ...[const SizedBox(height: 20), action!],
        ],
      ),
    ),
  );
}

class FlightEditorDialog extends StatefulWidget {
  const FlightEditorDialog({super.key, this.flight});
  final Flight? flight;
  @override
  State<FlightEditorDialog> createState() => _FlightEditorDialogState();
}

class _FlightEditorDialogState extends State<FlightEditorDialog> {
  final _formKey = GlobalKey<FormState>();
  late final _date = TextEditingController(
    text: widget.flight?.date ?? isoDate(DateTime.now()),
  );
  late final _registration = TextEditingController(
    text: widget.flight?.registration ?? '',
  );
  late final _pic = TextEditingController(text: widget.flight?.pic ?? '');
  late final _sic = TextEditingController(text: widget.flight?.sicPob ?? '');
  late final _route = TextEditingController(text: widget.flight?.route ?? '');
  late final _remark = TextEditingController(text: widget.flight?.remark ?? '');
  @override
  void dispose() {
    for (final controller in [
      _date,
      _registration,
      _pic,
      _sic,
      _route,
      _remark,
    ]) {
      controller.dispose();
    }
    super.dispose();
  }

  String? _required(String? value) =>
      value == null || value.trim().isEmpty ? 'Isi registrasi atau rute' : null;
  @override
  Widget build(BuildContext context) => AlertDialog(
    scrollable: true,
    title: Text(
      widget.flight == null ? 'Tambah penerbangan' : 'Edit penerbangan',
    ),
    content: Form(
      key: _formKey,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Expanded(
                child: TextFormField(
                  controller: _date,
                  decoration: const InputDecoration(
                    labelText: 'Tanggal',
                    hintText: 'YYYY-MM-DD',
                  ),
                  validator: (value) {
                    final text = value?.trim() ?? '';
                    final date = DateTime.tryParse(text);
                    return date == null ||
                            !RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(text)
                        ? 'Gunakan YYYY-MM-DD'
                        : null;
                  },
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: TextFormField(
                  controller: _registration,
                  decoration: const InputDecoration(labelText: 'Registrasi'),
                  validator: _required,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: TextFormField(
                  controller: _pic,
                  decoration: const InputDecoration(labelText: 'PIC'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: TextFormField(
                  controller: _sic,
                  decoration: const InputDecoration(labelText: 'SIC / POB'),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          TextFormField(
            controller: _route,
            decoration: const InputDecoration(labelText: 'Rute penerbangan'),
            validator: _required,
          ),
          const SizedBox(height: 12),
          TextFormField(
            controller: _remark,
            minLines: 3,
            maxLines: 3,
            decoration: const InputDecoration(
              labelText: 'Remark',
              alignLabelWithHint: true,
            ),
          ),
        ],
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Batal'),
      ),
      FilledButton(
        onPressed: () {
          if (!_formKey.currentState!.validate()) return;
          Navigator.pop(
            context,
            Flight(
              id: widget.flight?.id,
              date: _date.text.trim(),
              registration: _registration.text.trim(),
              pic: _pic.text.trim(),
              sicPob: _sic.text.trim(),
              route: _route.text.trim(),
              remark: _remark.text.trim(),
              origin: 'manual',
            ),
          );
        },
        child: const Text('Simpan penerbangan'),
      ),
    ],
  );
}
