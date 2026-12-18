class Client {
  final String? id;
  final String firstName;
  final String lastName;
  final String email;
  final String address;
  final String street;
  final String phone;
  final String installationLocation;
  final String holder;

  /// Company tax id (CIF). Optional - empty for private clients and for
  /// clients created before this field existed.
  final String cif;

  /// Legal representative of the company. Optional, same rules as [cif].
  final String representative;

  /// The client's apparatus (one per client). All optional; reused by every
  /// report type, and used to pre-fill the VTP report.
  final String apparatusManufacturer;
  final String apparatusModel;
  final String apparatusSerial;
  final String apparatusType;
  final String apparatusPower;
  final String apparatusFuel;
  final String apparatusEfficiency;
  final String apparatusPressure;

  /// 'aspirat' / 'insuflat' and 'manuala' / 'automata' (empty = not set)
  final String apparatusAir;
  final String apparatusFeed;

  final DateTime createdAt;
  final DateTime updatedAt;
  final bool needsSync;

  Client({
    this.id,
    required this.firstName,
    required this.lastName,
    required this.email,
    required this.address,
    required this.street,
    required this.phone,
    required this.installationLocation,
    required this.holder,
    this.cif = '',
    this.representative = '',
    this.apparatusManufacturer = '',
    this.apparatusModel = '',
    this.apparatusSerial = '',
    this.apparatusType = '',
    this.apparatusPower = '',
    this.apparatusFuel = '',
    this.apparatusEfficiency = '',
    this.apparatusPressure = '',
    this.apparatusAir = '',
    this.apparatusFeed = '',
    required this.createdAt,
    required this.updatedAt,
    this.needsSync = true,
  });

  String get name => '$firstName $lastName'.trim();

  bool get hasApparatus => apparatusFormData.isNotEmpty;

  /// Apparatus values under the field names of the VTP form. Empty values are
  /// left out so they never overwrite a form default (e.g. the default type).
  Map<String, String> get apparatusFormData {
    final all = {
      'producator': apparatusManufacturer,
      'model': apparatusModel,
      'serie_an_fabricatie': apparatusSerial,
      'tip': apparatusType,
      'putere': apparatusPower,
      'tip_combustibil': apparatusFuel,
      'randament': apparatusEfficiency,
      'presiune_nominala': apparatusPressure,
      'cu_aer': apparatusAir,
      'cu_alimentare': apparatusFeed,
    };
    return {
      for (final e in all.entries)
        if (e.value.trim().isNotEmpty) e.key: e.value.trim(),
    };
  }

  Map<String, dynamic> toMap() {
    return {
      'first_name': firstName,
      'last_name': lastName,
      'email': email,
      'address': address,
      'street': street,
      'phone': phone,
      'installation_location': installationLocation,
      'holder': holder,
      'cif': cif,
      'representative': representative,
      'apparatus_manufacturer': apparatusManufacturer,
      'apparatus_model': apparatusModel,
      'apparatus_serial': apparatusSerial,
      'apparatus_type': apparatusType,
      'apparatus_power': apparatusPower,
      'apparatus_fuel': apparatusFuel,
      'apparatus_efficiency': apparatusEfficiency,
      'apparatus_pressure': apparatusPressure,
      'apparatus_air': apparatusAir,
      'apparatus_feed': apparatusFeed,
      'created_at': createdAt.toIso8601String(),
      'updated_at': updatedAt.toIso8601String(),
    };
  }

  factory Client.fromMap(Map<String, dynamic> map) {
    return Client(
      id: map['id']?.toString(),
      firstName: map['first_name'] ?? '',
      lastName: map['last_name'] ?? '',
      email: map['email'] ?? '',
      address: map['address'] ?? '',
      street: map['street'] ?? '',
      phone: map['phone'] ?? '',
      installationLocation: map['installation_location'] ?? '',
      holder: map['holder'] ?? '',
      // Absent in clients saved before these fields existed (old SQLite rows,
      // old Firestore documents) -> default to empty.
      cif: (map['cif'] ?? '').toString(),
      representative: (map['representative'] ?? '').toString(),
      apparatusManufacturer: (map['apparatus_manufacturer'] ?? '').toString(),
      apparatusModel: (map['apparatus_model'] ?? '').toString(),
      apparatusSerial: (map['apparatus_serial'] ?? '').toString(),
      apparatusType: (map['apparatus_type'] ?? '').toString(),
      apparatusPower: (map['apparatus_power'] ?? '').toString(),
      apparatusFuel: (map['apparatus_fuel'] ?? '').toString(),
      apparatusEfficiency: (map['apparatus_efficiency'] ?? '').toString(),
      apparatusPressure: (map['apparatus_pressure'] ?? '').toString(),
      apparatusAir: (map['apparatus_air'] ?? '').toString(),
      apparatusFeed: (map['apparatus_feed'] ?? '').toString(),
      createdAt: DateTime.parse(map['created_at']),
      updatedAt: DateTime.parse(map['updated_at']),
      needsSync: (map['needs_sync'] ?? 1) == 1,
    );
  }

  Client copyWith({
    String? id,
    String? firstName,
    String? lastName,
    String? email,
    String? address,
    String? street,
    String? phone,
    String? installationLocation,
    String? holder,
    String? cif,
    String? representative,
    String? apparatusManufacturer,
    String? apparatusModel,
    String? apparatusSerial,
    String? apparatusType,
    String? apparatusPower,
    String? apparatusFuel,
    String? apparatusEfficiency,
    String? apparatusPressure,
    String? apparatusAir,
    String? apparatusFeed,
    DateTime? createdAt,
    DateTime? updatedAt,
    bool? needsSync,
  }) {
    return Client(
      id: id ?? this.id,
      firstName: firstName ?? this.firstName,
      lastName: lastName ?? this.lastName,
      email: email ?? this.email,
      address: address ?? this.address,
      street: street ?? this.street,
      phone: phone ?? this.phone,
      installationLocation: installationLocation ?? this.installationLocation,
      holder: holder ?? this.holder,
      cif: cif ?? this.cif,
      representative: representative ?? this.representative,
      apparatusManufacturer: apparatusManufacturer ?? this.apparatusManufacturer,
      apparatusModel: apparatusModel ?? this.apparatusModel,
      apparatusSerial: apparatusSerial ?? this.apparatusSerial,
      apparatusType: apparatusType ?? this.apparatusType,
      apparatusPower: apparatusPower ?? this.apparatusPower,
      apparatusFuel: apparatusFuel ?? this.apparatusFuel,
      apparatusEfficiency: apparatusEfficiency ?? this.apparatusEfficiency,
      apparatusPressure: apparatusPressure ?? this.apparatusPressure,
      apparatusAir: apparatusAir ?? this.apparatusAir,
      apparatusFeed: apparatusFeed ?? this.apparatusFeed,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      needsSync: needsSync ?? this.needsSync,
    );
  }

  @override
  String toString() {
    return 'Client{id: $id, name: $name, email: $email, address: $address, phone: $phone}';
  }
}