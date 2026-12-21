import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import '../models/client.dart';
import '../models/form.dart';

class FirestoreService {
  static final FirestoreService instance = FirestoreService._();
  FirestoreService._();

  final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  final FirebaseAuth _auth = FirebaseAuth.instance;

  String? get _userId => _auth.currentUser?.uid;

  CollectionReference<Map<String, dynamic>> get _clientsCollection {
    if (_userId == null) throw Exception('User not authenticated');
    return _firestore.collection('users').doc(_userId).collection('clients');
  }

  CollectionReference<Map<String, dynamic>> get _formsCollection {
    if (_userId == null) throw Exception('User not authenticated');
    return _firestore.collection('users').doc(_userId).collection('forms');
  }

  /// Firestore waits for the server without limit when the connection is
  /// poor; give up instead of leaving a spinner on screen forever.
  static const _limit = Duration(seconds: 30);

  Future<T> _wait<T>(Future<T> call) => call.timeout(_limit,
      onTimeout: () => throw Exception('Serverul nu răspunde. Verifică internetul și încearcă din nou.'));

  /// SYNC

  String newClientId() => _clientsCollection.doc().id;

  String newFormId() => _formsCollection.doc().id;

  /// Marks a cloud record as deleted. The document itself is kept, so nothing
  /// is lost in the cloud.
  Future<void> markDeleted(String kind, String firestoreId) async {
    final collection = kind == 'clients' ? _clientsCollection : _formsCollection;
    await _wait(collection.doc(firestoreId).set(
      {'deleted': true, 'deletedAt': DateTime.now().toIso8601String()},
      SetOptions(merge: true),
    ));
  }

  /// Reads a whole collection in pages of 50, each with its own time limit,
  /// so a large account is not cut off by one limit on the whole download.
  Future<List<QueryDocumentSnapshot<Map<String, dynamic>>>> _fetchAll(
      CollectionReference<Map<String, dynamic>> collection) async {
    final docs = <QueryDocumentSnapshot<Map<String, dynamic>>>[];
    QueryDocumentSnapshot<Map<String, dynamic>>? last;
    while (true) {
      var query = collection.orderBy(FieldPath.documentId).limit(50);
      if (last != null) query = query.startAfterDocument(last);
      final page = await _wait(query.get(const GetOptions(source: Source.server)));
      docs.addAll(page.docs);
      if (page.docs.length < 50) return docs;
      last = page.docs.last;
    }
  }

  /// All clients in the cloud, split into live ones and deleted ids.
  Future<({List<Client> live, Set<String> deleted})> fetchClients() async {
    final docs = await _fetchAll(_clientsCollection);
    final live = <Client>[];
    final deleted = <String>{};
    for (final doc in docs) {
      final data = doc.data();
      if (data['deleted'] == true) {
        deleted.add(doc.id);
        continue;
      }
      data['id'] = doc.id;
      live.add(Client.fromMap(data));
    }
    return (live: live, deleted: deleted);
  }

  Future<({List<ISCIRForm> live, Set<String> deleted})> fetchForms() async {
    final docs = await _fetchAll(_formsCollection);
    final live = <ISCIRForm>[];
    final deleted = <String>{};
    for (final doc in docs) {
      final data = doc.data();
      if (data['deleted'] == true) {
        deleted.add(doc.id);
        continue;
      }
      data['id'] = doc.id;
      live.add(ISCIRForm.fromMap(data));
    }
    return (live: live, deleted: deleted);
  }

  /// Highest report number of [type] among the live cloud forms.
  Future<int> highestReportNumber(FormType type) async {
    final forms = (await fetchForms()).live;
    return forms
        .where((f) => f.formType == type)
        .map((f) => int.tryParse(f.reportNumber) ?? 0)
        .fold<int>(0, (a, b) => b > a ? b : a);
  }

  /// CLIENT OPERATIONS

  Future<Client?> getClient(String clientId) async {
    final doc = await _clientsCollection.doc(clientId).get();
    if (!doc.exists) return null;

    final data = doc.data()!;
    data['id'] = doc.id;
    return Client.fromMap(data);
  }

  Future<void> updateClient(Client client) async {
    if (client.id == null) throw Exception('Client ID is required');
    // set+merge instead of update(): re-uploading must work even if the cloud
    // document was removed by hand, and it never drops fields it doesn't know.
    await _wait(_clientsCollection
        .doc(client.id.toString())
        .set({...client.toMap(), 'deleted': false}, SetOptions(merge: true)));
  }

  /// FORM OPERATIONS

  /// Writes [form] into the existing cloud document [firestoreId] (creating it
  /// if it is missing). Used when a form that was already uploaded is edited.
  Future<void> upsertForm(String firestoreId, ISCIRForm form) async {
    await _wait(_formsCollection
        .doc(firestoreId)
        .set({...form.toFirestoreMap(), 'deleted': false}, SetOptions(merge: true)));
  }

}
