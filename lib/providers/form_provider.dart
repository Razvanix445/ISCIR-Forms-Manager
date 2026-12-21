import 'package:flutter/foundation.dart';
import '../models/form.dart';
import '../services/sync_service.dart';
import '../services/database_service.dart';
import '../services/firestore_service.dart';
import '../services/generated_documents_service.dart';

class FormProvider with ChangeNotifier {
  List<ISCIRForm> _forms = [];
  bool _isLoading = false;
  String? _error;

  List<ISCIRForm> get forms => _forms;
  bool get isLoading => _isLoading;
  String? get error => _error;

  /// Load forms for a specific client (using local client ID)
  Future<void> loadFormsByClient(String clientId) async {
    print('DEBUG: loadFormsByClient called with clientId: $clientId');
    _isLoading = true;
    _error = null;
    notifyListeners();

    try {
      final localClientId = int.tryParse(clientId);

      if (localClientId == null) {
        print('ERROR: Invalid client ID: $clientId');
        _error = 'ID de client invalid';
        _forms = [];
        return;
      }

      _forms = await SyncService.instance.loadFormsByClient(localClientId);
      print('DEBUG: Loaded ${_forms.length} forms for client $localClientId');
    } catch (e) {
      print('ERROR: Failed to load forms: $e');
      _error = 'Formularele nu au putut fi încărcate: $e';
      _forms = [];
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  /// Create a new form
  Future<bool> createForm({
    required String clientId,
    required FormType formType,
    required String reportNumber,
    required DateTime reportDate,
  }) async {
    print('DEBUG: FormProvider.createForm called for client: $clientId');

    try {
      final localClientId = int.tryParse(clientId);
      if (localClientId == null) {
        print('ERROR: Invalid client ID: $clientId');
        _error = 'ID de client invalid';
        notifyListeners();
        return false;
      }

      final now = DateTime.now();

      var highestReportNumber = await DatabaseService.instance.getHighestReportNumber(formType);
      // Another device may have used numbers that are not here yet. Offline
      // the local counter is all there is.
      try {
        if (await SyncService.instance.isOnline()) {
          final cloud = await FirestoreService.instance
              .highestReportNumber(formType)
              .timeout(const Duration(seconds: 4));
          if (cloud > highestReportNumber) highestReportNumber = cloud;
        }
      } catch (e) {
        print('Cloud numbers not available: $e');
      }
      final autoReportNumber = (highestReportNumber + 1).toString();

      print('DEBUG: Generated report number: $autoReportNumber (highest was $highestReportNumber)');

      final form = ISCIRForm(
        clientId: clientId,
        formType: formType,
        reportNumber: autoReportNumber,
        reportDate: reportDate,
        createdAt: now,
        updatedAt: now,
      );

      final localFormIdStr = await SyncService.instance.createForm(form, localClientId);
      print('DEBUG: SyncService returned form ID: $localFormIdStr');

      final localFormId = int.tryParse(localFormIdStr);
      if (localFormId == null) {
        print('ERROR: Invalid form ID returned: $localFormIdStr');
        _error = 'Formularul nu a putut fi creat';
        notifyListeners();
        return false;
      }

      final autoData = {
        'report_no': autoReportNumber,
        'today_date': '${now.day.toString().padLeft(2, '0')}.${now.month.toString().padLeft(2, '0')}.${now.year}',
      };

      print('DEBUG: Saving form data for local form ID: $localFormId');
      await SyncService.instance.saveFormData(localFormId, autoData);
      print('DEBUG: Form data saved successfully');

      print('DEBUG: Reloading forms for client: $clientId');
      await loadFormsByClient(clientId);
      print('DEBUG: Forms reloaded. Total forms: ${_forms.length}');

      return true;
    } catch (e) {
      print('ERROR: Failed to create form: $e');
      _error = 'Formularul nu a putut fi creat: $e';
      notifyListeners();
      return false;
    }
  }

  /// Save form field data
  Future<bool> saveFormField(String formId, String fieldName, dynamic fieldValue) async {
    try {
      final formIdInt = int.tryParse(formId);
      if (formIdInt == null) {
        _error = 'ID de formular invalid';
        notifyListeners();
        return false;
      }

      await DatabaseService.instance.saveFormField(formIdInt, fieldName, fieldValue);

      final formData = await DatabaseService.instance.getFormData(formIdInt);
      await SyncService.instance.saveFormData(formIdInt, formData);

      return true;
    } catch (e) {
      _error = 'Câmpul nu a putut fi salvat: $e';
      notifyListeners();
      return false;
    }
  }

  /// Save multiple form fields at once
  Future<bool> saveFormData(String formId, Map<String, dynamic> formData) async {
    try {
      final formIdInt = int.tryParse(formId);
      if (formIdInt == null) {
        _error = 'ID de formular invalid';
        notifyListeners();
        return false;
      }

      await SyncService.instance.saveFormData(formIdInt, formData);

      final index = _forms.indexWhere((f) => f.id == formId);
      if (index != -1) {
        String? newReportNumber;
        if (formData.containsKey('report_no')) {
          newReportNumber = formData['report_no'].toString();
        }

        final mergedFormData = Map<String, dynamic>.from(_forms[index].formData);
        mergedFormData.addAll(formData);

        final numberChanged = newReportNumber != null && newReportNumber != _forms[index].reportNumber;
        _forms[index] = _forms[index].copyWith(
          formData: mergedFormData,
          reportNumber: newReportNumber,
          updatedAt: DateTime.now(),
        );

        if (numberChanged) {
          await SyncService.instance.updateForm(_forms[index]);
        }

        notifyListeners();
      }

      return true;
    } catch (e) {
      _error = 'Datele nu au putut fi salvate: $e';
      notifyListeners();
      return false;
    }
  }

  /// Delete form
  Future<bool> deleteForm(String formId) async {
    try {
      final formIdInt = int.tryParse(formId);
      if (formIdInt == null) {
        _error = 'ID de formular invalid';
        notifyListeners();
        return false;
      }

      await SyncService.instance.deleteForm(formIdInt);
      await GeneratedDocumentsService.instance.deleteForForm(formId);

      _forms.removeWhere((f) => f.id == formId);
      notifyListeners();
      return true;
    } catch (e) {
      _error = 'Formularul nu a putut fi șters: $e';
      notifyListeners();
      return false;
    }
  }

  /// Get specific form by ID
  ISCIRForm? getFormById(String id) {
    try {
      return _forms.firstWhere((form) => form.id == id);
    } catch (e) {
      return null;
    }
  }

  /// Clear error
  void clearError() {
    _error = null;
    notifyListeners();
  }
}
