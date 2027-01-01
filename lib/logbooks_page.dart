import 'package:material_ui/material_ui.dart';

import 'api.dart';
import 'theme.dart';

class LogbooksPage extends StatefulWidget {
  const LogbooksPage({
    super.key,
    required this.api,
    this.initialTab = 0,
    this.embedded = false,
  });

  final FlightsApi api;
  final int initialTab;
  final bool embedded;

  @override
  State<LogbooksPage> createState() => _LogbooksPageState();
}

class _LogbooksPageState extends State<LogbooksPage>
    with SingleTickerProviderStateMixin {
  late final TabController _tabs;
  List<FlightHourEntry> _hours = [];
  List<ServiceLogEntry> _services = [];
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _tabs = TabController(
      length: 2,
      vsync: this,
      initialIndex: widget.initialTab.clamp(0, 1),
    );
    _load();
  }

  @override
  void didUpdateWidget(covariant LogbooksPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    final nextIndex = widget.initialTab.clamp(0, 1);
    if (oldWidget.initialTab != widget.initialTab && _tabs.index != nextIndex) {
      _tabs.index = nextIndex;
    }
  }

  @override
  void dispose() {
    _tabs.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final results = await Future.wait([
        widget.api.fetchFlightHours(),
        widget.api.fetchServiceLogs(),
      ]);
      if (!mounted) return;
      setState(() {
        _hours = results[0] as List<FlightHourEntry>;
        _services = results[1] as List<ServiceLogEntry>;
        _loading = false;
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.message;
        _loading = false;
      });
    }
  }

  Future<void> _addHour() async {
    final today = DateTime.now().toIso8601String().substring(0, 10);
    final dateCtrl = TextEditingController(text: today);
    final reg = TextEditingController();
    final pic = TextEditingController();
    final route = TextEditingController();
    final dur = TextEditingController(text: '1.0');
    final remarks = TextEditingController();

    final saved = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Catat Jam Terbang'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: dateCtrl,
                      decoration: const InputDecoration(labelText: 'Tanggal'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: TextField(
                      controller: reg,
                      decoration: const InputDecoration(
                        labelText: 'Registrasi',
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: pic,
                      decoration: const InputDecoration(labelText: 'PIC'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: TextField(
                      controller: dur,
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      decoration: const InputDecoration(
                        labelText: 'Durasi (Jam)',
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              TextField(
                controller: route,
                decoration: const InputDecoration(labelText: 'Rute'),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: remarks,
                decoration: const InputDecoration(labelText: 'Catatan'),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Batal'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Simpan'),
          ),
        ],
      ),
    );
    if (saved != true || !mounted) return;
    try {
      await widget.api.createFlightHour(
        FlightHourEntry(
          date: dateCtrl.text.trim(),
          registration: reg.text.trim(),
          pic: pic.text.trim(),
          route: route.text.trim(),
          durationHours: double.tryParse(dur.text.trim()) ?? 1.0,
          remarks: remarks.text.trim(),
        ),
      );
      await _load();
    } on ApiException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.message)),
      );
    }
  }

  Future<void> _addService() async {
    final today = DateTime.now().toIso8601String().substring(0, 10);
    final dateCtrl = TextEditingController(text: today);
    final reg = TextEditingController();
    final type = TextEditingController();
    final hours = TextEditingController(text: '0');
    final nextHours = TextEditingController();
    final tech = TextEditingController();
    final notes = TextEditingController();
    var status = 'selesai';

    final saved = await showDialog<bool>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: const Text('Catat Service Pesawat'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: dateCtrl,
                        decoration: const InputDecoration(labelText: 'Tanggal'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: TextField(
                        controller: reg,
                        decoration: const InputDecoration(
                          labelText: 'Registrasi',
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: type,
                  decoration: const InputDecoration(labelText: 'Jenis Service'),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: hours,
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        decoration: const InputDecoration(
                          labelText: 'Jam Pesawat',
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: TextField(
                        controller: nextHours,
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        decoration: const InputDecoration(
                          labelText: 'Next Service',
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  initialValue: status,
                  decoration: const InputDecoration(labelText: 'Status'),
                  items: const [
                    DropdownMenuItem(
                      value: 'terjadwal',
                      child: Text('Terjadwal'),
                    ),
                    DropdownMenuItem(value: 'proses', child: Text('Proses')),
                    DropdownMenuItem(value: 'selesai', child: Text('Selesai')),
                  ],
                  onChanged: (v) {
                    if (v != null) setDialogState(() => status = v);
                  },
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: tech,
                  decoration: const InputDecoration(labelText: 'Teknisi'),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: notes,
                  maxLines: 2,
                  decoration: const InputDecoration(labelText: 'Catatan'),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Batal'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Simpan'),
            ),
          ],
        ),
      ),
    );
    if (saved != true || !mounted) return;
    try {
      await widget.api.createServiceLog(
        ServiceLogEntry(
          date: dateCtrl.text.trim(),
          registration: reg.text.trim(),
          serviceType: type.text.trim(),
          aircraftHours: double.tryParse(hours.text.trim()) ?? 0,
          nextDueHours: nextHours.text.trim().isEmpty
              ? null
              : double.tryParse(nextHours.text.trim()),
          technician: tech.text.trim(),
          status: status,
          notes: notes.text.trim(),
        ),
      );
      await _load();
    } on ApiException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.message)),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final totalHours = _hours.fold<double>(
      0,
      (sum, h) => sum + h.durationHours,
    );
    return Scaffold(
      appBar: widget.embedded
          ? null
          : AppBar(
              title: const Text('Log Book Pesawat'),
              bottom: TabBar(
                controller: _tabs,
                labelColor: primary,
                unselectedLabelColor: inkMuted,
                indicatorColor: primary,
                tabs: const [
                  Tab(text: 'Jam Terbang'),
                  Tab(text: 'Service Pesawat'),
                ],
              ),
              actions: [
                IconButton(icon: const Icon(Icons.refresh), onPressed: _load),
              ],
            ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Text(_error!, textAlign: TextAlign.center),
              ),
            )
          : widget.embedded
          ? (widget.initialTab == 0
                ? _buildHoursList(totalHours)
                : _buildServiceList())
          : TabBarView(
              controller: _tabs,
              children: [
                _buildHoursList(totalHours),
                _buildServiceList(),
              ],
            ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () {
          final tab = widget.embedded ? widget.initialTab : _tabs.index;
          if (tab == 0) {
            _addHour();
          } else {
            _addService();
          }
        },
        icon: const Icon(Icons.add),
        label: Text(
          (widget.embedded ? widget.initialTab : _tabs.index) == 0
              ? 'Catat jam terbang'
              : 'Catat service',
        ),
      ),
    );
  }

  Widget _buildHoursList(double totalHours) {
    if (_hours.isEmpty) {
      return const Center(
        child: Text(
          'Belum ada catatan jam terbang.\nKetuk + Tambah untuk mencatat.',
          textAlign: TextAlign.center,
          style: TextStyle(color: inkMuted),
        ),
      );
    }
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            margin: const EdgeInsets.only(bottom: 14),
            decoration: BoxDecoration(
              color: surface,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: outlineSoft),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  '${_hours.length} catatan terbang',
                  style: const TextStyle(color: inkMuted, fontSize: 13),
                ),
                Text(
                  'Total ${totalHours.toStringAsFixed(1)} jam',
                  style: const TextStyle(
                    color: primary,
                    fontWeight: FontWeight.w700,
                    fontSize: 15,
                  ),
                ),
              ],
            ),
          ),
          for (final h in _hours)
            Card(
              margin: const EdgeInsets.only(bottom: 10),
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            '${h.registration} • ${h.durationHours} jam',
                            style: const TextStyle(
                              fontWeight: FontWeight.w700,
                              fontSize: 15,
                              color: ink,
                            ),
                          ),
                        ),
                        Text(
                          h.date,
                          style: const TextStyle(color: inkMuted, fontSize: 12),
                        ),
                        IconButton(
                          icon: const Icon(
                            Icons.delete_outline,
                            color: danger,
                            size: 20,
                          ),
                          visualDensity: VisualDensity.compact,
                          onPressed: h.id == null
                              ? null
                              : () async {
                                  await widget.api.deleteFlightHour(h.id!);
                                  await _load();
                                },
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'PIC: ${h.pic}${h.route.isNotEmpty ? ' • ${h.route}' : ''}',
                      style: const TextStyle(color: inkMuted, fontSize: 13),
                    ),
                    if (h.remarks.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Text(
                        h.remarks,
                        style: const TextStyle(color: ink, fontSize: 13),
                      ),
                    ],
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildServiceList() {
    if (_services.isEmpty) {
      return const Center(
        child: Text(
          'Belum ada catatan service pesawat.\nKetuk + Tambah untuk mencatat.',
          textAlign: TextAlign.center,
          style: TextStyle(color: inkMuted),
        ),
      );
    }
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView.builder(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
        itemCount: _services.length,
        itemBuilder: (_, i) {
          final s = _services[i];
          return Card(
            margin: const EdgeInsets.only(bottom: 10),
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          '${s.registration} • ${s.serviceType}',
                          style: const TextStyle(
                            fontWeight: FontWeight.w700,
                            fontSize: 15,
                            color: ink,
                          ),
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: inputSurface,
                          borderRadius: BorderRadius.circular(4),
                        ),
                        child: Text(
                          s.status.toUpperCase(),
                          style: const TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: primary,
                          ),
                        ),
                      ),
                      IconButton(
                        icon: const Icon(
                          Icons.delete_outline,
                          color: danger,
                          size: 20,
                        ),
                        visualDensity: VisualDensity.compact,
                        onPressed: s.id == null
                            ? null
                            : () async {
                                await widget.api.deleteServiceLog(s.id!);
                                await _load();
                              },
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(
                    '${s.date} • ${s.aircraftHours} jam${s.nextDueHours != null ? ' → Next ${s.nextDueHours} jam' : ''}',
                    style: const TextStyle(color: inkMuted, fontSize: 13),
                  ),
                  if (s.technician.isNotEmpty || s.notes.isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Text(
                      [
                        if (s.technician.isNotEmpty) 'Teknisi: ${s.technician}',
                        if (s.notes.isNotEmpty) s.notes,
                      ].join(' • '),
                      style: const TextStyle(color: ink, fontSize: 13),
                    ),
                  ],
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}
