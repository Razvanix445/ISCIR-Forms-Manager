import 'package:flutter_test/flutter_test.dart';
import 'package:iscir_forms_app/models/address.dart';
import 'package:iscir_forms_app/models/client.dart';
import 'package:iscir_forms_app/models/form.dart';
import 'package:iscir_forms_app/pdf/service_documents.dart';

Client _client({String street = '', String county = '', String number = '', String apparatus = ''}) => Client(
      firstName: 'Ana',
      lastName: 'Pop',
      email: '',
      address: 'Cluj',
      street: street,
      phone: '',
      installationLocation: 'CT',
      holder: '',
      county: county,
      streetNumber: number,
      apparatusModel: apparatus,
      createdAt: DateTime(2026),
      updatedAt: DateTime(2026),
    );

void main() {
  test('splits addresses typed on one line', () {
    expect(splitAddress('Str. Lungă nr. 5, bl. A2, ap. 13'), (street: 'Str. Lungă', number: '5', block: 'A2', apartment: '13'));
    expect(splitAddress('Str. Fabricii 10'), (street: 'Str. Fabricii', number: '10', block: '', apartment: ''));
    expect(splitAddress('Str. 1 Decembrie 1918'), (street: 'Str. 1 Decembrie 1918', number: '', block: '', apartment: ''));
    expect(splitAddress('Blajului'), (street: 'Blajului', number: '', block: '', apartment: ''));
  });

  final form = ISCIRForm(
    clientId: '1',
    formType: FormType.values.first,
    reportNumber: '3',
    reportDate: DateTime(2026, 12, 21),
    createdAt: DateTime(2026),
    updatedAt: DateTime(2026),
    formData: const {},
  );
  const old = {'judet': 'Cluj', 'buletin_seria': 'ZZ', 'nr': '99', 'aparat_reparat': 'vechi'};

  test('client data wins over what an old contract saved, which only fills gaps', () {
    final v = ServiceDocuments.contractValues(form, _client(street: 'Lungă', number: '5'), old);
    expect(v['nr'], '5');
    expect(v['judet'], 'Cluj');
    expect(v['buletin_seria'], 'ZZ');
    expect(v['beneficiar_nume'], 'Ana Pop');
  });

  test('the repaired apparatus comes from the client', () {
    expect(ServiceDocuments.apparatusRepaired(_client(apparatus: 'Eco 24'), old), contains('Eco 24'));
    expect(ServiceDocuments.apparatusRepaired(_client(), old), 'vechi');
  });
}
