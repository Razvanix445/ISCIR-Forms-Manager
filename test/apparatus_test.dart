import 'package:flutter_test/flutter_test.dart';
import 'package:iscir_forms_app/models/client.dart';
import 'package:iscir_forms_app/services/database_service.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

final _t0 = DateTime(2026, 1, 1);

Client _client({
  String manufacturer = '',
  String model = '',
  String serial = '',
  String type = '',
  String power = '',
  String fuel = '',
  String first = 'Ion',
}) =>
    Client(
      firstName: first,
      lastName: 'Test',
      email: '',
      address: 'Baia Mare',
      street: '',
      phone: '',
      installationLocation: '',
      holder: '',
      apparatusManufacturer: manufacturer,
      apparatusModel: model,
      apparatusSerial: serial,
      apparatusType: type,
      apparatusPower: power,
      apparatusFuel: fuel,
      createdAt: _t0,
      updatedAt: _t0,
    );

void main() {
  group('Client apparatus (model)', () {
    test('a client without apparatus has none and nothing to pre-fill', () {
      final c = _client();
      expect(c.hasApparatus, isFalse);
      expect(c.apparatusFormData, isEmpty);
    });

    test('pre-fill uses the VTP form field names', () {
      final c = _client(
        manufacturer: 'Vaillant',
        model: 'ecoTEC',
        serial: '1234/2019',
        type: 'C12',
        power: '24',
        fuel: 'gaz',
      );
      expect(c.apparatusFormData, {
        'producator': 'Vaillant',
        'model': 'ecoTEC',
        'serie_an_fabricatie': '1234/2019',
        'tip': 'C12',
        'putere': '24',
        'tip_combustibil': 'gaz',
      });
    });

    test('empty and blank values are left out (they must not wipe form defaults)', () {
      final c = _client(manufacturer: 'Bosch', model: '   ', type: '');
      expect(c.apparatusFormData, {'producator': 'Bosch'});
      expect(c.hasApparatus, isTrue);
    });

    test('values are trimmed', () {
      expect(_client(model: '  X1  ').apparatusFormData['model'], 'X1');
    });

    test('toMap/fromMap round trip keeps every apparatus field', () {
      final c = _client(manufacturer: 'A', model: 'B', serial: 'C', type: 'D', power: 'E', fuel: 'F');
      final back = Client.fromMap({...c.toMap(), 'id': 1});
      expect(back.apparatusManufacturer, 'A');
      expect(back.apparatusModel, 'B');
      expect(back.apparatusSerial, 'C');
      expect(back.apparatusType, 'D');
      expect(back.apparatusPower, 'E');
      expect(back.apparatusFuel, 'F');
    });

    test('old data without the apparatus keys loads with empty values', () {
      final back = Client.fromMap({
        'id': 1,
        'first_name': 'A',
        'last_name': 'B',
        'created_at': _t0.toIso8601String(),
        'updated_at': _t0.toIso8601String(),
      });
      expect(back.hasApparatus, isFalse);
      expect(back.apparatusManufacturer, '');
    });

    test('copyWith changes one field and keeps the rest', () {
      final c = _client(manufacturer: 'A', model: 'B').copyWith(apparatusModel: 'Z');
      expect(c.apparatusManufacturer, 'A');
      expect(c.apparatusModel, 'Z');
    });
  });

  group('Client apparatus (database)', () {
    late Database db;
    final svc = DatabaseService.instance;

    setUpAll(() {
      sqfliteFfiInit();
      databaseFactory = databaseFactoryFfi;
    });

    setUp(() async {
      DatabaseService.debugUserId = 'userA';
      db = await DatabaseService.debugOpenInMemory();
    });

    tearDown(() async {
      await db.close();
      DatabaseService.debugUseDatabase(null);
      DatabaseService.debugUserId = null;
    });

    test('is stored and read back', () async {
      final id = await svc.createClient(_client(manufacturer: 'Ariston', model: 'Clas', serial: 'S1', power: '24'));
      final c = (await svc.getClient(id))!;
      expect(c.apparatusManufacturer, 'Ariston');
      expect(c.apparatusModel, 'Clas');
      expect(c.apparatusSerial, 'S1');
      expect(c.apparatusPower, '24');
      expect(c.apparatusType, '');
    });

    test('can be added later to an existing client and flags it for sync', () async {
      final id = await svc.createClient(_client(), firestoreId: 'cloud-1');
      await svc.updateClient((await svc.getClient(id))!.copyWith(apparatusManufacturer: 'Baxi'));

      expect((await svc.getClient(id))!.apparatusManufacturer, 'Baxi');
      expect((await db.query('clients', where: 'id = ?', whereArgs: [id])).single['needs_sync'], 1);
    });

    test('can be cleared again', () async {
      final id = await svc.createClient(_client(manufacturer: 'Baxi', model: 'M'));
      await svc.updateClient((await svc.getClient(id))!.copyWith(apparatusManufacturer: '', apparatusModel: ''));
      expect((await svc.getClient(id))!.hasApparatus, isFalse);
    });

    test('search finds clients by manufacturer, model and serial', () async {
      await svc.createClient(_client(first: 'Ana', manufacturer: 'Vaillant', model: 'ecoTEC Plus', serial: 'SN-778'));
      await svc.createClient(_client(first: 'Dan', manufacturer: 'Bosch'));

      expect((await svc.searchClients('vaillant')).map((c) => c.firstName), ['Ana']);
      expect((await svc.searchClients('ecotec')).map((c) => c.firstName), ['Ana']);
      expect((await svc.searchClients('SN-778')).map((c) => c.firstName), ['Ana']);
      expect((await svc.searchClients('bosch')).map((c) => c.firstName), ['Dan']);
    });

    test('each client keeps its own apparatus', () async {
      final a = await svc.createClient(_client(first: 'A', manufacturer: 'X'));
      final b = await svc.createClient(_client(first: 'B', manufacturer: 'Y'));
      expect((await svc.getClient(a))!.apparatusManufacturer, 'X');
      expect((await svc.getClient(b))!.apparatusManufacturer, 'Y');
    });
  });
}
