// What travels to and from the cloud for the different report types: the
// Firestore maps, and the local copy created when a form is downloaded.
// On Windows: PATH="$PATH:/c/Python313/DLLs" flutter test test/sync_multi_report_test.dart
import 'package:flutter_test/flutter_test.dart';
import 'package:iscir_forms_app/models/client.dart';
import 'package:iscir_forms_app/models/form.dart';
import 'package:iscir_forms_app/services/database_service.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

final _t0 = DateTime(2026, 1, 1);

ISCIRForm _form(FormType type, {String clientId = '1', Map<String, dynamic> data = const {}}) => ISCIRForm(
      clientId: clientId,
      formType: type,
      reportNumber: '5',
      reportDate: _t0,
      createdAt: _t0,
      updatedAt: _t0,
      formData: data,
    );

Client _fullClient() => Client(
      firstName: 'Ion',
      lastName: 'Test',
      email: '',
      address: 'Baia Mare',
      street: 'Str 1',
      phone: '0722',
      installationLocation: '',
      holder: 'SRL',
      cif: 'RO1',
      representative: 'Vasile',
      apparatusManufacturer: 'Vaillant',
      apparatusModel: 'ecoTEC',
      apparatusSerial: 'SN1',
      apparatusType: 'C12',
      apparatusPower: '24',
      apparatusFuel: 'gaz',
      createdAt: _t0,
      updatedAt: _t0,
    );

void main() {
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

  group('Firestore form documents', () {
    test('keep the report type for every type', () {
      for (final type in FormType.values) {
        final doc = _form(type).toFirestoreMap();
        expect(doc['formType'], type.code);
        expect(ISCIRForm.fromMap({...doc, 'id': 'abc'}).formType, type);
      }
    });

    test('documents uploaded before types existed are VTP reports', () {
      final doc = _form(FormType.raportIscir).toFirestoreMap()..remove('formType');
      expect(ISCIRForm.fromMap({...doc, 'id': 'abc'}).formType, FormType.raportIscir);
    });

    test('form data comes back unchanged', () {
      final data = {'report_no': '5', 'a1_km': '40', 'semnatura_beneficiar': 'QUJD', 'a1_rep_near': 'true'};
      final doc = _form(FormType.service, data: data).toFirestoreMap();
      expect(ISCIRForm.fromMap({...doc, 'id': 'abc'}).formData, data);
    });
  });

  group('Firestore client documents', () {
    test('keep CIF, representative and the apparatus', () {
      final back = Client.fromMap({..._fullClient().toMap(), 'id': 'abc'});
      expect(back.cif, 'RO1');
      expect(back.representative, 'Vasile');
      expect(back.apparatusManufacturer, 'Vaillant');
      expect(back.apparatusModel, 'ecoTEC');
      expect(back.apparatusSerial, 'SN1');
      expect(back.apparatusType, 'C12');
      expect(back.apparatusPower, '24');
      expect(back.apparatusFuel, 'gaz');
    });

    test('old documents without the new fields load with empty values', () {
      final old = _fullClient().toMap()
        ..removeWhere((k, _) => k == 'cif' || k == 'representative' || k.startsWith('apparatus_'));
      final back = Client.fromMap({...old, 'id': 'abc'});
      expect(back.cif, '');
      expect(back.representative, '');
      expect(back.hasApparatus, isFalse);
    });
  });

  group('downloaded forms are stored locally with their type', () {
    test('service and PV forms keep type, number and data', () async {
      final clientId = await svc.createClient(_fullClient(), firestoreId: 'cloudClient');

      final serviceId = await svc.createForm(
        _form(FormType.service, clientId: '$clientId'),
        firestoreId: 'cloudService',
      );
      final pvId = await svc.createForm(
        _form(FormType.pvConstatare, clientId: '$clientId'),
        firestoreId: 'cloudPv',
      );
      await svc.saveFormData(serviceId, {'a1_km': '40'}, markNeedsSync: false);

      final service = (await svc.getForm(serviceId))!;
      final pv = (await svc.getForm(pvId))!;
      expect(service.formType, FormType.service);
      expect(pv.formType, FormType.pvConstatare);
      expect(service.formData['a1_km'], '40');

      final row = (await db.query('forms', where: 'id = ?', whereArgs: [serviceId])).single;
      expect(row['needs_sync'], 0, reason: 'a downloaded form is already in the cloud');
      expect(row['firestore_id'], 'cloudService');
    });

    test('numbers of each type are counted separately after a download', () async {
      final clientId = await svc.createClient(_fullClient());
      await svc.createForm(_form(FormType.service, clientId: '$clientId').copyWith(reportNumber: '12'), firestoreId: 'a');
      await svc.createForm(_form(FormType.pvConstatare, clientId: '$clientId').copyWith(reportNumber: '3'), firestoreId: 'b');

      expect(await svc.getHighestReportNumber(FormType.service), 12);
      expect(await svc.getHighestReportNumber(FormType.pvConstatare), 3);
      expect(await svc.getHighestReportNumber(FormType.raportIscir), 0);
    });
  });
}
