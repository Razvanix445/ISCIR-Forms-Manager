import 'package:flutter_test/flutter_test.dart';
import 'package:iscir_forms_app/models/client.dart';
import 'package:iscir_forms_app/models/form.dart';
import 'package:iscir_forms_app/services/database_service.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

final _t0 = DateTime(2026, 1, 1);

ISCIRForm _form(int clientId, String number, FormType type) => ISCIRForm(
      clientId: '$clientId',
      formType: type,
      reportNumber: number,
      reportDate: _t0,
      createdAt: _t0,
      updatedAt: _t0,
    );

void main() {
  late Database db;
  final svc = DatabaseService.instance;
  late int clientId;

  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  setUp(() async {
    DatabaseService.debugUserId = 'userA';
    db = await DatabaseService.debugOpenInMemory();
    clientId = await svc.createClient(Client(
      firstName: 'A', lastName: 'B', email: '', address: '', street: '', phone: '',
      installationLocation: '', holder: '', createdAt: _t0, updatedAt: _t0,
    ));
  });

  tearDown(() async {
    await db.close();
    DatabaseService.debugUseDatabase(null);
    DatabaseService.debugUserId = null;
  });

  group('FormType.fromCode', () {
    test('known codes', () {
      expect(FormType.fromCode('Anexa 3'), FormType.raportIscir);
      expect(FormType.fromCode('Service'), FormType.service);
      expect(FormType.fromCode('PV Constatare'), FormType.pvConstatare);
    });

    test('null, empty and unknown codes are VTP (old data)', () {
      expect(FormType.fromCode(null), FormType.raportIscir);
      expect(FormType.fromCode(''), FormType.raportIscir);
      expect(FormType.fromCode('altceva'), FormType.raportIscir);
    });

    test('every type round-trips through its code', () {
      for (final t in FormType.values) {
        expect(FormType.fromCode(t.code), t);
      }
    });

    test('codes are unique', () {
      expect(FormType.values.map((t) => t.code).toSet().length, FormType.values.length);
    });

    test('VTP keeps the code used by older app versions', () {
      expect(FormType.raportIscir.code, 'Anexa 3');
    });
  });

  group('ISCIRForm type persistence', () {
    test('toMap/fromMap keep the type', () {
      for (final t in FormType.values) {
        final back = ISCIRForm.fromMap({..._form(1, '1', t).toMap(), 'id': 1});
        expect(back.formType, t);
      }
    });

    test('a Firestore document of an old app (no type field) is VTP', () {
      final m = _form(1, '1', FormType.raportIscir).toFirestoreMap()..remove('formType');
      expect(ISCIRForm.fromMap(m).formType, FormType.raportIscir);
    });

    test('Firestore map uses the same codes', () {
      final back = ISCIRForm.fromMap(_form(1, '4', FormType.pvConstatare).toFirestoreMap());
      expect(back.formType, FormType.pvConstatare);
    });

    test('the type is stored in and read back from SQLite', () async {
      final id = await svc.createForm(_form(clientId, '1', FormType.service));
      expect((await svc.getForm(id))!.formType, FormType.service);
      expect((await svc.getFormsByClientId(clientId)).single.formType, FormType.service);
    });
  });

  group('separate counters per type', () {
    Future<void> add(String number, FormType type) => svc.createForm(_form(clientId, number, type));

    test('empty database: all counters are 0', () async {
      for (final t in FormType.values) {
        expect(await svc.getHighestReportNumber(t), 0);
      }
    });

    test('each type counts only its own forms', () async {
      await add('12', FormType.raportIscir);
      await add('3', FormType.service);
      await add('40', FormType.pvConstatare);

      expect(await svc.getHighestReportNumber(FormType.raportIscir), 12);
      expect(await svc.getHighestReportNumber(FormType.service), 3);
      expect(await svc.getHighestReportNumber(FormType.pvConstatare), 40);
    });

    test('default is the VTP counter', () async {
      await add('7', FormType.raportIscir);
      await add('99', FormType.service);
      expect(await svc.getHighestReportNumber(), 7);
    });

    test('numeric ordering within a type (10 beats 9)', () async {
      await add('9', FormType.service);
      await add('10', FormType.service);
      expect(await svc.getHighestReportNumber(FormType.service), 10);
    });

    test('forms of old versions without a type still count as VTP', () async {
      final id = await svc.createForm(_form(clientId, '25', FormType.raportIscir));
      await db.update('forms', {'form_type': null}, where: 'id = ?', whereArgs: [id]);
      final id2 = await svc.createForm(_form(clientId, '30', FormType.raportIscir));
      await db.update('forms', {'form_type': 'Anexa 3'}, where: 'id = ?', whereArgs: [id2]);

      expect(await svc.getHighestReportNumber(FormType.raportIscir), 30);
      expect(await svc.getHighestReportNumber(FormType.service), 0);
    });

    test('a number typed by hand continues from there', () async {
      await add('1', FormType.pvConstatare);
      await add('250', FormType.pvConstatare);
      expect(await svc.getHighestReportNumber(FormType.pvConstatare), 250);
    });

    test('other users do not influence the counter', () async {
      await add('5', FormType.service);
      DatabaseService.debugUserId = 'userB';
      final other = await svc.createClient(Client(
        firstName: 'X', lastName: 'Y', email: '', address: '', street: '', phone: '',
        installationLocation: '', holder: '', createdAt: _t0, updatedAt: _t0,
      ));
      await svc.createForm(_form(other, '80', FormType.service));

      expect(await svc.getHighestReportNumber(FormType.service), 80);
      DatabaseService.debugUserId = 'userA';
      expect(await svc.getHighestReportNumber(FormType.service), 5);
    });

    test('non-numeric numbers are ignored', () async {
      await add('abc', FormType.service);
      await add('', FormType.service);
      await add('4', FormType.service);
      expect(await svc.getHighestReportNumber(FormType.service), 4);
    });
  });
}
