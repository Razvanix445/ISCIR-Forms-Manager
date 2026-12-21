import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../main.dart';
import '../../providers/client_provider.dart';
import '../../models/client.dart';
import '../forms/widgets/modern_form_widgets.dart';

class AddEditClientScreen extends StatefulWidget {
  final Client? client;

  /// Shows only the installation and apparatus sections of an existing client.
  final bool apparatusOnly;

  const AddEditClientScreen({super.key, this.client, this.apparatusOnly = false})
      : assert(!apparatusOnly || client != null);

  @override
  State<AddEditClientScreen> createState() => _AddEditClientScreenState();
}

class _AddEditClientScreenState extends State<AddEditClientScreen> with TickerProviderStateMixin {
  final _formKey = GlobalKey<FormState>();
  final _firstNameController = TextEditingController();
  final _lastNameController = TextEditingController();
  final _emailController = TextEditingController();
  final _addressController = TextEditingController();
  final _streetController = TextEditingController();
  final _phoneController = TextEditingController();
  final _installationLocationController = TextEditingController();
  final _holderController = TextEditingController();
  final _cifController = TextEditingController();
  final _representativeController = TextEditingController();
  final _countyController = TextEditingController();
  final _streetNumberController = TextEditingController();
  final _blockController = TextEditingController();
  final _apartmentController = TextEditingController();
  final _idSeriesController = TextEditingController();
  final _idNumberController = TextEditingController();
  final _apparatusManufacturerController = TextEditingController();
  final _apparatusModelController = TextEditingController();
  final _apparatusSerialController = TextEditingController();
  final _apparatusTypeController = TextEditingController();
  final _apparatusPowerController = TextEditingController();
  final _apparatusFuelController = TextEditingController();
  final _apparatusEfficiencyController = TextEditingController();
  final _apparatusPressureController = TextEditingController();
  String _apparatusAir = '';
  String _apparatusFeed = '';

  late AnimationController _animationController;
  late Animation<double> _fadeAnimation;
  late Animation<Offset> _slideAnimation;

  bool get isEditing => widget.client != null;
  bool _isLoading = false;

  @override
  void initState() {
    super.initState();
    _animationController = AnimationController(
      duration: const Duration(milliseconds: 800),
      vsync: this,
    );
    _fadeAnimation = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(parent: _animationController, curve: Curves.easeInOut),
    );
    _slideAnimation = Tween<Offset>(
      begin: const Offset(0, 0.3),
      end: Offset.zero,
    ).animate(CurvedAnimation(parent: _animationController, curve: Curves.easeOutBack));

    if (isEditing) {
      _populateFields();
    }

    _animationController.forward();
  }

  @override
  void dispose() {
    _animationController.dispose();
    _firstNameController.dispose();
    _lastNameController.dispose();
    _emailController.dispose();
    _addressController.dispose();
    _streetController.dispose();
    _phoneController.dispose();
    _installationLocationController.dispose();
    _holderController.dispose();
    _cifController.dispose();
    _representativeController.dispose();
    _countyController.dispose();
    _streetNumberController.dispose();
    _blockController.dispose();
    _apartmentController.dispose();
    _idSeriesController.dispose();
    _idNumberController.dispose();
    _apparatusManufacturerController.dispose();
    _apparatusModelController.dispose();
    _apparatusSerialController.dispose();
    _apparatusTypeController.dispose();
    _apparatusPowerController.dispose();
    _apparatusFuelController.dispose();
    _apparatusEfficiencyController.dispose();
    _apparatusPressureController.dispose();
    super.dispose();
  }

  void _populateFields() {
    final client = widget.client!;
    _firstNameController.text = client.firstName;
    _lastNameController.text = client.lastName;
    _emailController.text = client.email;
    _addressController.text = client.address;
    final address = client.addressParts;
    _streetController.text = address.street;
    _streetNumberController.text = address.number;
    _blockController.text = address.block;
    _apartmentController.text = address.apartment;
    _countyController.text = client.county;
    _idSeriesController.text = client.idSeries;
    _idNumberController.text = client.idNumber;
    _phoneController.text = client.phone;
    _installationLocationController.text = client.installationLocation;
    _holderController.text = client.holder;
    _cifController.text = client.cif;
    _representativeController.text = client.representative;
    _apparatusManufacturerController.text = client.apparatusManufacturer;
    _apparatusModelController.text = client.apparatusModel;
    _apparatusSerialController.text = client.apparatusSerial;
    _apparatusTypeController.text = client.apparatusType;
    _apparatusPowerController.text = client.apparatusPower;
    _apparatusFuelController.text = client.apparatusFuel;
    _apparatusEfficiencyController.text = client.apparatusEfficiency;
    _apparatusPressureController.text = client.apparatusPressure;
    _apparatusAir = client.apparatusAir;
    _apparatusFeed = client.apparatusFeed;
    // usually the client owns the apparatus
    if (widget.apparatusOnly && client.holder.trim().isEmpty) {
      _holderController.text = client.name;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF8FAFC),
      body: GradientBackground(
        child: Column(
          children: [
            ModernHeader(
              title: widget.apparatusOnly
                  ? 'Aparat'
                  : (isEditing ? 'Editează Client' : 'Adaugă Client Nou'),
              subtitle: widget.apparatusOnly
                  ? widget.client!.name
                  : (isEditing ? 'Modifică datele clientului' : 'Creează un nou profil al clientului'),
            ),

            Expanded(
              child: FadeTransition(
                opacity: _fadeAnimation,
                child: SlideTransition(
                  position: _slideAnimation,
                  child: Container(
                    margin: const EdgeInsets.only(top: 20),
                    child: Form(
                      key: _formKey,
                      child: SingleChildScrollView(
                        padding: const EdgeInsets.symmetric(horizontal: 20),
                        child: Column(
                          children: [
                            if (!widget.apparatusOnly) ...[
                              _buildPersonalInfoSection(),
                              const SizedBox(height: 20),
                              _buildAddressSection(),
                              const SizedBox(height: 20),
                              _buildCompanySection(),
                            ] else ...[
                              _buildInstallationSection(),
                              const SizedBox(height: 20),
                              _buildApparatusSection(),
                            ],
                            const SizedBox(height: 30),
                            _buildSaveButton(),
                            const SizedBox(height: 20),
                            _buildHelpCard(),
                            const SizedBox(height: 40),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildPersonalInfoSection() {
    return _buildAnimatedSection(
      title: 'Date Personale',
      icon: Icons.person,
      delay: 100,
      children: [
        Row(
          children: [
            Expanded(
              child: _buildModernTextField(
                controller: _firstNameController,
                label: 'Prenume *',
                icon: Icons.person_outline,
                validator: (value) => value?.trim().isEmpty == true
                    ? 'Prenumele este obligatoriu' : null,
              ),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: _buildModernTextField(
                controller: _lastNameController,
                label: 'Nume *',
                icon: Icons.person_outline,
                validator: (value) => value?.trim().isEmpty == true
                    ? 'Numele este obligatoriu' : null,
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),
        _buildModernTextField(
          controller: _emailController,
          label: 'Email',
          icon: Icons.email_outlined,
          keyboardType: TextInputType.emailAddress,
        ),
        const SizedBox(height: 16),
        _buildModernTextField(
          controller: _phoneController,
          label: 'Număr de Telefon',
          icon: Icons.phone_outlined,
          keyboardType: TextInputType.phone,
        ),
      ],
    );
  }

  Widget _buildAddressSection() {
    return _buildAnimatedSection(
      title: 'Date despre Adresă',
      icon: Icons.location_on,
      delay: 200,
      children: [
        _buildModernTextField(
          controller: _addressController,
          label: 'Localitate *',
          icon: Icons.home_outlined,
          validator: (value) => value?.trim().isEmpty == true
              ? 'Localitatea este obligatorie' : null,
        ),
        const SizedBox(height: 16),
        _buildModernTextField(
          controller: _countyController,
          label: 'Județ',
          icon: Icons.map_outlined,
        ),
        const SizedBox(height: 16),
        _buildModernTextField(
          controller: _streetController,
          label: 'Strada',
          icon: Icons.streetview,
        ),
        const SizedBox(height: 16),
        _buildModernTextField(
          controller: _streetNumberController,
          label: 'Nr.',
          icon: Icons.numbers,
        ),
        const SizedBox(height: 16),
        _buildModernTextField(
          controller: _blockController,
          label: 'Bloc',
          icon: Icons.apartment,
        ),
        const SizedBox(height: 16),
        _buildModernTextField(
          controller: _apartmentController,
          label: 'Apartament',
          icon: Icons.door_front_door_outlined,
        ),
      ],
    );
  }

  /// Optional company data (no validators: both fields may stay empty).
  Widget _buildCompanySection() {
    return _buildAnimatedSection(
      title: 'Firmă și act de identitate (opțional)',
      icon: Icons.apartment,
      delay: 250,
      children: [
        _buildModernTextField(
          controller: _cifController,
          label: 'CIF',
          icon: Icons.badge_outlined,
        ),
        const SizedBox(height: 16),
        _buildModernTextField(
          controller: _representativeController,
          label: 'Reprezentant',
          icon: Icons.supervisor_account_outlined,
        ),
        const SizedBox(height: 16),
        _buildModernTextField(
          controller: _idSeriesController,
          label: 'Buletin - seria',
          icon: Icons.badge,
        ),
        const SizedBox(height: 16),
        _buildModernTextField(
          controller: _idNumberController,
          label: 'Buletin - număr',
          icon: Icons.badge_outlined,
        ),
      ],
    );
  }

  /// The client's apparatus, reused by every report. Same inputs as the VTP
  /// form; all optional.
  Widget _buildApparatusSection() {
    return _buildAnimatedSection(
      title: 'Date Aparat (opțional)',
      icon: Icons.precision_manufacturing,
      delay: 350,
      children: [
        ModernRow(children: [
          ModernManufacturerField(controller: _apparatusManufacturerController),
          ModernTextField(
            controller: _apparatusSerialController,
            label: 'Serie/An fabricație',
            icon: Icons.tag,
          ),
        ]),
        ModernRow(children: [
          ModernTextField(controller: _apparatusTypeController, label: 'Tip', icon: Icons.category),
          ModernTextField(
            controller: _apparatusPowerController,
            label: 'Putere (kW)',
            icon: Icons.power,
            keyboardType: TextInputType.number,
          ),
        ]),
        ModernRow(children: [
          ModernTextField(
            controller: _apparatusModelController,
            label: 'Model',
            icon: Icons.precision_manufacturing,
          ),
          ModernTextField(
            controller: _apparatusFuelController,
            label: 'Tip combustibil',
            icon: Icons.local_gas_station,
          ),
        ]),
        ModernRow(children: [
          ModernTextField(
            controller: _apparatusEfficiencyController,
            label: 'Randament (%)',
            icon: Icons.percent,
            keyboardType: TextInputType.number,
          ),
          ModernTextField(
            controller: _apparatusPressureController,
            label: 'Presiune nominală (bar)',
            icon: Icons.speed,
            keyboardType: TextInputType.number,
          ),
        ]),
        ModernRow(children: [
          _choice('Cu aer', const {'aspirat': 'Aspirat', 'insuflat': 'Insuflat'}, _apparatusAir,
              (v) => setState(() => _apparatusAir = v)),
          _choice('Cu alimentare', const {'manuala': 'Manuală', 'automata': 'Automată'}, _apparatusFeed,
              (v) => setState(() => _apparatusFeed = v)),
        ]),
      ],
    );
  }

  /// Pick one value (tap the chosen one again to clear it).
  Widget _choice(String title, Map<String, String> options, String current, ValueChanged<String> onPick) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: Colors.black87)),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          children: [
            for (final e in options.entries)
              ChoiceChip(
                key: Key('choice_${e.key}'),
                label: Text(e.value),
                selected: current == e.key,
                onSelected: (_) => onPick(current == e.key ? '' : e.key),
              ),
          ],
        ),
      ],
    );
  }

  Widget _buildInstallationSection() {
    return _buildAnimatedSection(
      title: 'Date despre Instalare',
      icon: Icons.build,
      delay: 300,
      children: [
        _buildModernTextField(
          controller: _installationLocationController,
          label: 'Loc de Amplasare Aparat *',
          icon: Icons.place_outlined,
          validator: (value) => value?.trim().isEmpty == true
              ? 'Locul de Amplasare Aparat este obligatoriu' : null,
        ),
        const SizedBox(height: 16),
        _buildModernTextField(
          controller: _holderController,
          label: 'Deținător *',
          icon: Icons.business_outlined,
          validator: (value) => value?.trim().isEmpty == true
              ? 'Deținătorul este obligatoriu' : null,
        ),
      ],
    );
  }

  Widget _buildAnimatedSection({
    required String title,
    required IconData icon,
    required List<Widget> children,
    required int delay,
  }) {
    return TweenAnimationBuilder<double>(
      duration: Duration(milliseconds: 600 + delay),
      tween: Tween(begin: 0.0, end: 1.0),
      builder: (context, value, child) {
        return Transform.translate(
          offset: Offset(0, 30 * (1 - value)),
          child: Opacity(
            opacity: value,
            child: Container(
              padding: const EdgeInsets.all(24),
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [
                    Colors.white,
                    Colors.grey.shade50,
                  ],
                ),
                borderRadius: BorderRadius.circular(20),
                boxShadow: [
                  BoxShadow(
                    color: Theme.of(context).colorScheme.primary.withOpacity(0.1),
                    blurRadius: 20,
                    offset: const Offset(0, 8),
                  ),
                ],
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            colors: [
                              Theme.of(context).colorScheme.primary,
                              Theme.of(context).colorScheme.secondary,
                            ],
                          ),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Icon(icon, color: Colors.white, size: 20),
                      ),
                      const SizedBox(width: 12),
                      Text(
                        title,
                        style: const TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 20),
                  ...children,
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildModernTextField({
    required TextEditingController controller,
    required String label,
    required IconData icon,
    String? Function(String?)? validator,
    TextInputType? keyboardType,
  }) {
    return TextFormField(
      controller: controller,
      validator: validator,
      keyboardType: keyboardType,
      decoration: InputDecoration(
        labelText: label,
        prefixIcon: Container(
          margin: const EdgeInsets.all(8),
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            color: Theme.of(context).colorScheme.primary.withOpacity(0.1),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Icon(
            icon,
            color: Theme.of(context).colorScheme.primary,
            size: 20,
          ),
        ),
        filled: true,
        fillColor: Colors.white,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: BorderSide.none,
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: BorderSide(color: Colors.grey.shade200),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: BorderSide(
            color: Theme.of(context).colorScheme.primary,
            width: 2,
          ),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: const BorderSide(color: Colors.red),
        ),
        focusedErrorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: const BorderSide(color: Colors.red, width: 2),
        ),
      ),
    );
  }

  Widget _buildSaveButton() {
    return TweenAnimationBuilder<double>(
      duration: const Duration(milliseconds: 800),
      tween: Tween(begin: 0.0, end: 1.0),
      builder: (context, value, child) {
        return Transform.scale(
          scale: value,
          child: Container(
            width: double.infinity,
            height: 56,
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [
                  Theme.of(context).colorScheme.primary,
                  Theme.of(context).colorScheme.secondary,
                ],
              ),
              borderRadius: BorderRadius.circular(16),
              boxShadow: [
                BoxShadow(
                  color: Theme.of(context).colorScheme.primary.withOpacity(0.4),
                  blurRadius: 20,
                  offset: const Offset(0, 10),
                ),
              ],
            ),
            child: ElevatedButton(
              onPressed: _isLoading ? null : _saveClient,
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.transparent,
                shadowColor: Colors.transparent,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                ),
              ),
              child: _isLoading
                  ? const CircularProgressIndicator(color: Colors.white)
                  : Text(
                widget.apparatusOnly
                    ? 'Salvează Aparatul'
                    : (isEditing ? 'Modifică Client' : 'Creează Client'),
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 18,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildHelpCard() {
    return TweenAnimationBuilder<double>(
      duration: const Duration(milliseconds: 1000),
      tween: Tween(begin: 0.0, end: 1.0),
      builder: (context, value, child) {
        return Transform.translate(
          offset: Offset(0, 20 * (1 - value)),
          child: Opacity(
            opacity: value,
            child: Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [
                    Theme.of(context).colorScheme.tertiary.withOpacity(0.1),
                    Theme.of(context).colorScheme.primary.withOpacity(0.05),
                  ],
                ),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: Theme.of(context).colorScheme.tertiary.withOpacity(0.2),
                ),
              ),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: Theme.of(context).colorScheme.tertiary.withOpacity(0.2),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Icon(
                      Icons.info_outline,
                      color: Theme.of(context).colorScheme.tertiary,
                      size: 20,
                    ),
                  ),
                  const SizedBox(width: 12),
                  const Expanded(
                    child: Text(
                      'Câmpurile marcate cu * sunt obligatorii.',
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Future<void> _saveClient() async {
    final invalid = _formKey.currentState!.validateGranularly();
    if (invalid.isNotEmpty) {
      // the empty fields may be far above the button
      Scrollable.ensureVisible(
        invalid.first.context,
        alignment: 0.2,
        duration: const Duration(milliseconds: 300),
      );
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Completează câmpurile obligatorii (marcate cu *).'),
          backgroundColor: Colors.red,
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }

    setState(() => _isLoading = true);

    try {
      final now = DateTime.now();
      final client = Client(
        id: isEditing ? widget.client!.id : null,
        firstName: _firstNameController.text.trim(),
        lastName: _lastNameController.text.trim(),
        email: _emailController.text.trim(),
        address: _addressController.text.trim(),
        street: _streetController.text.trim(),
        phone: _phoneController.text.trim(),
        installationLocation: _installationLocationController.text.trim(),
        holder: _holderController.text.trim(),
        cif: _cifController.text.trim(),
        representative: _representativeController.text.trim(),
        county: _countyController.text.trim(),
        streetNumber: _streetNumberController.text.trim(),
        block: _blockController.text.trim(),
        apartment: _apartmentController.text.trim(),
        idSeries: _idSeriesController.text.trim(),
        idNumber: _idNumberController.text.trim(),
        apparatusManufacturer: _apparatusManufacturerController.text.trim(),
        apparatusModel: _apparatusModelController.text.trim(),
        apparatusSerial: _apparatusSerialController.text.trim(),
        apparatusType: _apparatusTypeController.text.trim(),
        apparatusPower: _apparatusPowerController.text.trim(),
        apparatusFuel: _apparatusFuelController.text.trim(),
        apparatusEfficiency: _apparatusEfficiencyController.text.trim(),
        apparatusPressure: _apparatusPressureController.text.trim(),
        apparatusAir: _apparatusAir,
        apparatusFeed: _apparatusFeed,
        createdAt: isEditing ? widget.client!.createdAt : now,
        updatedAt: now,
      );

      final clientProvider = context.read<ClientProvider>();
      bool success;

      if (isEditing) {
        success = await clientProvider.updateClient(client);
      } else {
        success = await clientProvider.addClient(client);
      }

      if (mounted) {
        if (success) {
          Navigator.of(context).pop(true);
        } else {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('❌ ${clientProvider.error ?? 'Salvarea clientului a eșuat!'}'),
              backgroundColor: Colors.red,
              behavior: SnackBarBehavior.floating,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
            ),
          );
        }
      }
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }
}