import 'package:flutter/material.dart';

/// Kinds of records stored in the `forms` table.
///
/// [raportIscir] is the VTP report (its stored code stays 'Anexa 3' so every
/// form created by older versions keeps loading as VTP). Livret and the
/// installation declaration are generated from a VTP form and are not stored.
/// [service] is one service job: contract + Anexa 1 + repair declaration.
enum FormType {
  raportIscir('Anexa 3', 'Raport de verificări (VTP)', 'vtp'),
  service('Service', 'Contract de service', 'contract'),
  pvConstatare('PV Constatare', 'Proces verbal de constatare', 'pv');

  const FormType(this.code, this.description, this.numberSequence);
  final String code;
  final String description;

  /// Forms of the same sequence share one counter (service contract, Anexa 1
  /// and the repair declaration all use the contract number).
  final String numberSequence;

  String get templatePath => 'assets/templates/raport_iscir.pdf';

  IconData get icon => switch (this) {
        FormType.raportIscir => Icons.assignment,
        FormType.service => Icons.handyman,
        FormType.pvConstatare => Icons.fact_check,
      };

  /// Short label for badges.
  String get shortName => switch (this) {
        FormType.raportIscir => 'VTP',
        FormType.service => 'Service',
        FormType.pvConstatare => 'PV',
      };

  Color get color => switch (this) {
        FormType.raportIscir => Colors.blue,
        FormType.service => Colors.teal,
        FormType.pvConstatare => Colors.deepOrange,
      };

  /// Whether the editing screen for this type exists yet. Types that are not
  /// ready are shown disabled when creating a report.
  bool get isImplemented => this != FormType.pvConstatare;

  /// Unknown, empty or missing codes (old data) are VTP reports.
  static FormType fromCode(Object? code) {
    final text = code?.toString().trim();
    for (final t in FormType.values) {
      if (t.code == text) return t;
    }
    return FormType.raportIscir;
  }
}

/// Groups forms by type (enum order), newest number first inside each group.
Map<FormType, List<ISCIRForm>> groupFormsByType(Iterable<ISCIRForm> forms) {
  final result = <FormType, List<ISCIRForm>>{};
  for (final type in FormType.values) {
    final ofType = forms.where((f) => f.formType == type).toList()
      ..sort((a, b) {
        final byNumber = (int.tryParse(b.reportNumber) ?? 0).compareTo(int.tryParse(a.reportNumber) ?? 0);
        return byNumber != 0 ? byNumber : b.createdAt.compareTo(a.createdAt);
      });
    if (ofType.isNotEmpty) result[type] = ofType;
  }
  return result;
}

class ISCIRForm {
  final String? id;
  final String clientId;
  final FormType formType;
  final String reportNumber;
  final DateTime reportDate;
  final DateTime createdAt;
  final DateTime updatedAt;
  final Map<String, dynamic> formData;

  ISCIRForm({
    this.id,
    required this.clientId,
    this.formType = FormType.raportIscir,
    required this.reportNumber,
    required this.reportDate,
    required this.createdAt,
    required this.updatedAt,
    this.formData = const {},
  });

  Map<String, dynamic> toMap() {
    return {
      'client_id': clientId,
      'form_type': formType.code,
      'report_number': reportNumber,
      'report_date': reportDate.toIso8601String(),
      'created_at': createdAt.toIso8601String(),
      'updated_at': updatedAt.toIso8601String(),
    };
  }

  Map<String, dynamic> toFirestoreMap() {
    return {
      'clientId': clientId,
      'formType': formType.code,
      'reportNumber': reportNumber,
      'reportDate': reportDate.toIso8601String(),
      'createdAt': createdAt.toIso8601String(),
      'updatedAt': updatedAt.toIso8601String(),
      'formData': formData,
    };
  }

  factory ISCIRForm.fromMap(Map<String, dynamic> map) {
    return ISCIRForm(
      id: map['id']?.toString(),
      clientId: map['client_id']?.toString() ?? map['clientId']?.toString() ?? '',
      formType: FormType.fromCode(map['form_type'] ?? map['formType']),
      reportNumber: map['report_number'] ?? map['reportNumber'] ?? '',
      reportDate: DateTime.parse(map['report_date'] ?? map['reportDate']),
      createdAt: DateTime.parse(map['created_at'] ?? map['createdAt']),
      updatedAt: DateTime.parse(map['updated_at'] ?? map['updatedAt']),
      formData: map['form_data'] as Map<String, dynamic>? ??
          map['formData'] as Map<String, dynamic>? ?? {},
    );
  }

  ISCIRForm copyWith({
    String? id,
    String? clientId,
    FormType? formType,
    String? reportNumber,
    DateTime? reportDate,
    DateTime? createdAt,
    DateTime? updatedAt,
    Map<String, dynamic>? formData,
  }) {
    return ISCIRForm(
      id: id ?? this.id,
      clientId: clientId ?? this.clientId,
      formType: formType ?? this.formType,
      reportNumber: reportNumber ?? this.reportNumber,
      reportDate: reportDate ?? this.reportDate,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      formData: formData ?? this.formData,
    );
  }

  @override
  String toString() {
    return 'ISCIRForm{id: $id, clientId: $clientId, type: ${formType.code}, reportNumber: $reportNumber}';
  }
}