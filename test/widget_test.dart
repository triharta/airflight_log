import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:air_flight/main.dart';
import 'package:air_flight/bluetooth_manager.dart';

import 'package:air_flight/api.dart';

class _FakeApi extends FlightsApi {
  _FakeApi() : super(baseUrl: 'http://localhost', apiKey: 'test');

  @override
  Future<FlightsData> fetchFlights() async => const FlightsData(flights: []);
}

void main() {
  testWidgets('shows the empty flight state and add action', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: FlightLogPage(api: _FakeApi(), bluetooth: BluetoothManager()),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Buku penerbangan'), findsOneWidget);
    expect(find.text('Belum ada penerbangan'), findsOneWidget);
    expect(find.text('Tambah data'), findsOneWidget);
  });
}
