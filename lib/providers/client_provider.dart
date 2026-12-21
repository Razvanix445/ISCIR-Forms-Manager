import 'package:flutter/foundation.dart';
import '../models/client.dart';
import '../models/client_search.dart';
import '../services/sync_service.dart';

class ClientProvider with ChangeNotifier {
  static const pageSize = 15;

  /// Every client of the user, the most recently changed first.
  List<Client> _clients = [];
  String _query = '';
  int _page = 0;
  bool _isLoading = false;
  String? _error;

  String get query => _query;
  bool get isLoading => _isLoading;
  String? get error => _error;

  /// Clients matching the search (all of them without one).
  List<Client> get matches =>
      _query.isEmpty ? _clients : _clients.where((c) => clientMatches(c, _query)).toList();

  int get pageCount => matches.isEmpty ? 1 : (matches.length + pageSize - 1) ~/ pageSize;

  /// Zero based, always inside the existing pages.
  int get page => _page.clamp(0, pageCount - 1);

  List<Client> get pageClients => matches.skip(page * pageSize).take(pageSize).toList();

  Future<void> loadClients() async {
    // The list stays on screen while it is refreshed.
    _isLoading = _clients.isEmpty;
    _error = null;
    notifyListeners();

    try {
      _clients = await SyncService.instance.loadClients();
    } catch (e) {
      _error = 'Clienții nu au putut fi încărcați: $e';
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  /// A new search starts at the first page.
  void search(String query) {
    if (query.trim() == _query) return;
    _query = query.trim();
    _page = 0;
    notifyListeners();
  }

  /// Forgets the list, the search and the page (another account may log in).
  void reset() {
    _clients = [];
    _query = '';
    _page = 0;
    _error = null;
  }

  void goToPage(int page) {
    _page = page.clamp(0, pageCount - 1);
    notifyListeners();
  }

  Future<bool> addClient(Client client) async {
    try {
      await SyncService.instance.createClient(client);
      _page = 0; // the new client is the newest one
      await loadClients();
      return true;
    } catch (e) {
      _error = 'Clientul nu a putut fi adăugat: $e';
      notifyListeners();
      return false;
    }
  }

  Future<bool> updateClient(Client client) async {
    try {
      await SyncService.instance.updateClient(client);
      await loadClients();
      return true;
    } catch (e) {
      _error = 'Clientul nu a putut fi modificat: $e';
      notifyListeners();
      return false;
    }
  }

  Future<bool> deleteClient(String id) async {
    try {
      await SyncService.instance.deleteClient(id);
      _clients = _clients.where((c) => c.id != id).toList();
      notifyListeners();
      return true;
    } catch (e) {
      _error = 'Clientul nu a putut fi șters: $e';
      notifyListeners();
      return false;
    }
  }

  Client? getClientById(String id) {
    for (final client in _clients) {
      if (client.id == id) return client;
    }
    return null;
  }

  void clearError() {
    _error = null;
    notifyListeners();
  }
}
