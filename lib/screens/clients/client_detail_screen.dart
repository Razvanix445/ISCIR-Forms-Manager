import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:go_router/go_router.dart';
import '../../main.dart';
import '../../providers/client_provider.dart';
import '../../providers/form_provider.dart';
import '../../models/client.dart';
import '../../models/form.dart';
import 'generated_documents_section.dart';
import '../widgets/progress_dialog.dart';
import '../pdf/pdf_export_screen.dart';
import 'add_edit_client_screen.dart';

class ClientDetailScreen extends StatefulWidget {
  final String clientId;

  const ClientDetailScreen({super.key, required this.clientId});

  @override
  State<ClientDetailScreen> createState() => _ClientDetailScreenState();
}

class _ClientDetailScreenState extends State<ClientDetailScreen> with TickerProviderStateMixin {
  late AnimationController _animationController;
  late Animation<double> _fadeAnimation;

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

    WidgetsBinding.instance.addPostFrameCallback((_) {
      context.read<FormProvider>().loadFormsByClient(widget.clientId);
      _animationController.forward();
    });
  }

  @override
  void dispose() {
    _animationController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF8FAFC),
      body: GradientBackground(
        child: Column(
          children: [
            Consumer<ClientProvider>(
              builder: (context, clientProvider, child) {
                final client = clientProvider.getClientById(widget.clientId);
                return ModernHeader(
                  title: client?.name ?? 'Detalii Client',
                  subtitle: client != null ? 'Gestionează datele și formularele clientului' : 'Client negăsit',
                  actions: [
                    if (client != null) ...[
                      Container(
                        decoration: BoxDecoration(
                          color: Colors.white.withOpacity(0.2),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: IconButton(
                          onPressed: () => _editClient(client),
                          icon: const Icon(Icons.edit, color: Colors.white),
                          tooltip: 'Editează Client',
                        ),
                      ),
                    ],
                  ],
                );
              },
            ),

            Expanded(
              child: FadeTransition(
                opacity: _fadeAnimation,
                child: Consumer<ClientProvider>(
                  builder: (context, clientProvider, child) {
                    final client = clientProvider.getClientById(widget.clientId);

                    if (client == null) {
                      return _buildClientNotFound();
                    }

                    return SingleChildScrollView(
                      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 20),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _buildClientInfoCard(client),
                          const SizedBox(height: 20),
                          _buildApparatusCard(client),
                          const SizedBox(height: 20),
                          _buildFormsSection(client),
                          const SizedBox(height: 20),
                          Consumer<FormProvider>(
                            builder: (context, formProvider, _) =>
                                GeneratedDocumentsSection(forms: formProvider.forms),
                          ),
                        ],
                      ),
                    );
                  },
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildClientNotFound() {
    return Center(
      child: TweenAnimationBuilder<double>(
        duration: const Duration(milliseconds: 600),
        tween: Tween(begin: 0.0, end: 1.0),
        builder: (context, value, child) {
          return Transform.translate(
            offset: Offset(0, 30 * (1 - value)),
            child: Opacity(
              opacity: value,
              child: Container(
                margin: const EdgeInsets.all(20),
                padding: const EdgeInsets.all(32),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(20),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.red.withOpacity(0.1),
                      blurRadius: 20,
                      offset: const Offset(0, 10),
                    ),
                  ],
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      padding: const EdgeInsets.all(20),
                      decoration: BoxDecoration(
                        color: Colors.red.withOpacity(0.1),
                        borderRadius: BorderRadius.circular(50),
                      ),
                      child: const Icon(
                        Icons.person_off,
                        size: 64,
                        color: Colors.red,
                      ),
                    ),
                    const SizedBox(height: 24),
                    const Text(
                      'Client negăsit',
                      style: TextStyle(
                        fontSize: 24,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'Clientul cu ID-ul ${widget.clientId} nu a fost găsit în baza de date.',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: Colors.grey.shade600,
                        fontSize: 16,
                      ),
                    ),
                    const SizedBox(height: 24),
                    ElevatedButton.icon(
                      onPressed: () => Navigator.pop(context),
                      icon: const Icon(Icons.arrow_back),
                      label: const Text('Înapoi la lista clienților'),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  /// The card shows only the phone and address until it is expanded.
  bool _showDetails = false;

  Widget _summaryLine(IconData icon, String text) => Padding(
        padding: const EdgeInsets.only(top: 6),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, size: 20, color: Theme.of(context).colorScheme.primary),
            const SizedBox(width: 8),
            Expanded(child: Text(text, style: const TextStyle(fontSize: 16, color: Colors.black87))),
          ],
        ),
      );

  Widget _buildClientInfoCard(Client client) {
    final address = [client.address, client.fullStreet, if (client.county.trim().isNotEmpty) 'jud. ${client.county.trim()}']
        .where((p) => p.trim().isNotEmpty)
        .join(', ');
    return TweenAnimationBuilder<double>(
      duration: const Duration(milliseconds: 600),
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
                        width: 80,
                        height: 80,
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                            colors: [
                              Theme.of(context).colorScheme.primary,
                              Theme.of(context).colorScheme.secondary,
                            ],
                          ),
                          borderRadius: BorderRadius.circular(20),
                          boxShadow: [
                            BoxShadow(
                              color: Theme.of(context).colorScheme.primary.withOpacity(0.3),
                              blurRadius: 15,
                              offset: const Offset(0, 8),
                            ),
                          ],
                        ),
                        child: Center(
                          child: Text(
                            client.name.isNotEmpty ? client.name[0].toUpperCase() : '?',
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 32,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 20),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              client.name,
                              style: const TextStyle(
                                fontSize: 24,
                                fontWeight: FontWeight.bold,
                                color: Colors.black87,
                              ),
                            ),
                            _summaryLine(Icons.phone, client.phone.trim().isEmpty ? 'Fără număr de telefon' : client.phone),
                            _summaryLine(Icons.location_on, address.isEmpty ? 'Fără adresă' : address),
                          ],
                        ),
                      ),
                    ],
                  ),

                  const SizedBox(height: 16),

                  Center(
                    child: OutlinedButton.icon(
                      key: const Key('toggle_client_details'),
                      onPressed: () => setState(() => _showDetails = !_showDetails),
                      icon: Icon(_showDetails ? Icons.expand_less : Icons.expand_more),
                      label: Text(_showDetails ? 'Ascunde detaliile' : 'Arată detaliile clientului'),
                    ),
                  ),

                  if (_showDetails) const SizedBox(height: 24),

                  if (_showDetails) Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child:
                          /// Contact Information Section
                          _buildInfoSection(
                          'Informații de Contact',
                            Icons.contact_phone,
                            [
                              _buildInfoItem(Icons.email, 'Email', client.email),
                              _buildInfoItem(Icons.phone, 'Telefon', client.phone),
                              _buildInfoItem(Icons.badge, 'CIF', client.cif),
                              _buildInfoItem(Icons.supervisor_account, 'Reprezentant', client.representative),
                              _buildInfoItem(Icons.badge_outlined, 'Buletin', '${client.idSeries} ${client.idNumber}'.trim()),
                            ],
                          ),
                        ),
                      Expanded(
                        child:
                          /// Address Information Section
                          _buildInfoSection(
                          'Informații Adresă',
                            Icons.location_on,
                            [
                              _buildInfoItem(Icons.home, 'Localitate', client.address),
                              _buildInfoItem(Icons.map, 'Județ', client.county),
                              _buildInfoItem(Icons.streetview, 'Adresă', client.fullStreet),
                            ],
                          ),
                        ),
                    ],
                  )
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  /// Where the apparatus is installed and what it is; edited separately
  /// from the client's own data.
  Widget _buildApparatusCard(Client client) {
    final items = <(IconData, String, String)>[
      (Icons.factory, 'Aparat',
          [client.apparatusManufacturer, client.apparatusModel].where((s) => s.trim().isNotEmpty).join(' ')),
      (Icons.tag, 'Serie / An fabricație', client.apparatusSerial),
      (Icons.place, 'Loc Amplasare Aparat', client.installationLocation),
      (Icons.business, 'Deținător', client.holder),
      (Icons.category, 'Tip', client.apparatusType),
      (Icons.power, 'Putere (kW)', client.apparatusPower),
      (Icons.local_gas_station, 'Tip combustibil', client.apparatusFuel),
      (Icons.percent, 'Randament (%)', client.apparatusEfficiency),
      (Icons.speed, 'Presiune nominală (bar)', client.apparatusPressure),
      (Icons.air, 'Cu aer', const {'aspirat': 'Aspirat', 'insuflat': 'Insuflat'}[client.apparatusAir] ?? client.apparatusAir),
      (Icons.settings, 'Cu alimentare', const {'manuala': 'Manuală', 'automata': 'Automată'}[client.apparatusFeed] ?? client.apparatusFeed),
    ].where((item) => item.$3.trim().isNotEmpty).toList();

    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: Colors.white,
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
              Icon(Icons.precision_manufacturing, color: Theme.of(context).colorScheme.primary),
              const SizedBox(width: 12),
              const Expanded(
                child: Text('Aparat', style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
              ),
              FilledButton.icon(
                key: const Key('edit_apparatus'),
                onPressed: () => _editClient(client, apparatusOnly: true),
                icon: Icon(items.isEmpty ? Icons.add : Icons.edit),
                label: Text(items.isEmpty ? 'Adaugă aparat' : 'Editează aparat'),
              ),
            ],
          ),
          const SizedBox(height: 12),
          if (items.isEmpty)
            const Text('Niciun aparat adăugat încă.', style: TextStyle(fontSize: 16, color: Colors.black54))
          else
            LayoutBuilder(
              builder: (context, box) {
                final columns = box.maxWidth > 700 ? 3 : 2;
                return Wrap(
                  children: [
                    for (final (icon, label, value) in items)
                      SizedBox(width: box.maxWidth / columns, child: _buildInfoItem(icon, label, value)),
                  ],
                );
              },
            ),
        ],
      ),
    );
  }

  Widget _buildInfoSection(String title, IconData icon, List<Widget> items) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [
                    Theme.of(context).colorScheme.primary.withOpacity(0.1),
                    Theme.of(context).colorScheme.secondary.withOpacity(0.1),
                  ],
                ),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Icon(icon, color: Theme.of(context).colorScheme.primary, size: 20),
            ),
            const SizedBox(width: 12),
            Text(
              title,
              style: const TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.bold,
                color: Colors.black87,
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        ...items,
      ],
    );
  }

  Widget _buildInfoItem(IconData icon, String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.all(6),
            decoration: BoxDecoration(
              color: Colors.grey.shade100,
              borderRadius: BorderRadius.circular(6),
            ),
            child: Icon(icon, size: 16, color: Colors.grey.shade600),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: const TextStyle(
                    fontWeight: FontWeight.w500,
                    fontSize: 12,
                    color: Colors.grey,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  value.isNotEmpty ? value : 'Nu este specificat',
                  style: TextStyle(
                    fontSize: 14,
                    color: value.isNotEmpty ? Colors.black87 : Colors.grey,
                    fontWeight: value.isNotEmpty ? FontWeight.w500 : FontWeight.normal,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFormsSection(Client client) {
    return TweenAnimationBuilder<double>(
      duration: const Duration(milliseconds: 800),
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
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  _buildFormsHeader(client),
                  const SizedBox(height: 20),
                  _buildFormsContent(),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildFormsHeader(Client client) {
    return Row(
      children: [
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: [
                Theme.of(context).colorScheme.tertiary,
                Theme.of(context).colorScheme.primary,
              ],
            ),
            borderRadius: BorderRadius.circular(12),
          ),
          child: const Icon(Icons.assignment, color: Colors.white, size: 24),
        ),
        const SizedBox(width: 16),
        const Expanded(
          child: Text(
            'Rapoarte',
            style: TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.bold,
              color: Colors.black87,
            ),
          ),
        ),
        Container(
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
                blurRadius: 15,
                offset: const Offset(0, 8),
              ),
            ],
          ),
          child: ElevatedButton.icon(
            onPressed: () => _chooseFormType(client),
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.transparent,
              shadowColor: Colors.transparent,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
              ),
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
            ),
            icon: const Icon(Icons.add, size: 20),
            label: const Text(
              'Raport Nou',
              style: TextStyle(
                fontWeight: FontWeight.w600,
                fontSize: 14,
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildFormsContent() {
    return Consumer<FormProvider>(
      builder: (context, formProvider, child) {
        if (formProvider.isLoading) {
          return _buildLoadingState();
        }

        if (formProvider.error != null) {
          return _buildErrorState(formProvider);
        }

        final forms = formProvider.forms;
        if (forms.isEmpty) {
          return _buildEmptyFormsState();
        }

        return _buildFormsList(forms);
      },
    );
  }

  Widget _buildLoadingState() {
    return Container(
      padding: const EdgeInsets.all(40),
      child: Center(
        child: Column(
          children: [
            CircularProgressIndicator(
              valueColor: AlwaysStoppedAnimation<Color>(
                Theme.of(context).colorScheme.primary,
              ),
            ),
            const SizedBox(height: 16),
            const Text(
              'Se încarcă formularele...',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w500,
                color: Colors.grey,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildErrorState(FormProvider formProvider) {
    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: Colors.red.withOpacity(0.1),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.red.withOpacity(0.3)),
      ),
      child: Column(
        children: [
          const Icon(Icons.error_outline, color: Colors.red, size: 48),
          const SizedBox(height: 16),
          Text(
            'Eroare la încărcarea formularelor',
            style: const TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.bold,
              color: Colors.red,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            formProvider.error!,
            textAlign: TextAlign.center,
            style: const TextStyle(color: Colors.red),
          ),
          const SizedBox(height: 16),
          ElevatedButton.icon(
            onPressed: () {
              formProvider.clearError();
              formProvider.loadFormsByClient(widget.clientId);
            },
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
            icon: const Icon(Icons.refresh, color: Colors.white),
            label: const Text('Reîncearcă', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );
  }

  Widget _buildEmptyFormsState() {
    return Container(
      padding: const EdgeInsets.all(40),
      child: Column(
        children: [
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [
                  Theme.of(context).colorScheme.primary.withOpacity(0.1),
                  Theme.of(context).colorScheme.secondary.withOpacity(0.1),
                ],
              ),
              borderRadius: BorderRadius.circular(50),
            ),
            child: Icon(
              Icons.description_outlined,
              size: 64,
              color: Theme.of(context).colorScheme.primary,
            ),
          ),
          const SizedBox(height: 24),
          const Text(
            'Nu există formulare',
            style: TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.bold,
              color: Colors.black87,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'Acest client nu are încă formulare create.\nCreează primul formular pentru a începe.',
            textAlign: TextAlign.center,
            style: TextStyle(
              color: Colors.grey.shade600,
              fontSize: 16,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFormsList(List<ISCIRForm> forms) {
    final groups = groupFormsByType(forms);
    final children = <Widget>[];
    var index = 0;
    for (final entry in groups.entries) {
      children.add(_buildGroupHeader(entry.key, entry.value.length));
      for (final form in entry.value) {
        final delay = 300 + (index++ * 100);
        children.add(Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: TweenAnimationBuilder<double>(
            duration: Duration(milliseconds: delay),
            tween: Tween(begin: 0.0, end: 1.0),
            builder: (context, value, child) {
              return Transform.translate(
                offset: Offset(30 * (1 - value), 0),
                child: Opacity(
                  opacity: value,
                  child: ModernFormListTile(form: form),
                ),
              );
            },
          ),
        ));
      }
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children);
  }

  Widget _buildGroupHeader(FormType type, int count) {
    return Padding(
      padding: const EdgeInsets.only(top: 4, bottom: 10),
      child: Row(
        children: [
          Icon(type.icon, size: 18, color: type.color),
          const SizedBox(width: 8),
          Text(
            '${type.description} ($count)',
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w700,
              color: type.color,
            ),
          ),
        ],
      ),
    );
  }

  /// Asks which kind of report to create. Types whose form is not built yet
  /// are listed but disabled.
  Future<void> _chooseFormType(Client client) async {
    final type = await showModalBottomSheet<FormType>(
      context: context,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Padding(
              padding: EdgeInsets.all(16),
              child: Text(
                'Ce raport creezi?',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
              ),
            ),
            for (final t in FormType.values)
              ListTile(
                key: Key('create_${t.name}'),
                enabled: t.isImplemented,
                leading: Icon(t.icon, color: t.isImplemented ? t.color : Colors.grey),
                title: Text(t.description),
                subtitle: t.isImplemented ? null : const Text('În curând'),
                onTap: t.isImplemented ? () => Navigator.pop(context, t) : null,
              ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
    if (type != null && mounted) {
      await _createNewForm(client, type);
    }
  }

  Future<void> _createNewForm(Client client, FormType formType) async {
    VoidCallback? close;
    try {
      close = showProgressDialog(context, 'Se creează formularul...');

      final success = await context.read<FormProvider>().createForm(
        clientId: client.id!,
        formType: formType,
        reportNumber: '',
        reportDate: DateTime.now(),
      );

      close();

      if (mounted) {
        if (!success) {
          final error = context.read<FormProvider>().error;
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(error ?? 'Crearea formularului a eșuat'),
              backgroundColor: Colors.red,
              behavior: SnackBarBehavior.floating,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
            ),
          );
        }
      }
    } catch (e) {
      close?.call();

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Crearea formularului a eșuat: $e'),
            backgroundColor: Colors.red,
            behavior: SnackBarBehavior.floating,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
          ),
        );
      }
    }
  }

  void _editClient(Client client, {bool apparatusOnly = false}) async {
    final result = await Navigator.of(context).push<bool>(
      PageRouteBuilder(
        pageBuilder: (context, animation, secondaryAnimation) => AddEditClientScreen(client: client, apparatusOnly: apparatusOnly),
        transitionsBuilder: (context, animation, secondaryAnimation, child) {
          return SlideTransition(
            position: animation.drive(
              Tween(begin: const Offset(1.0, 0.0), end: Offset.zero)
                  .chain(CurveTween(curve: Curves.easeInOut)),
            ),
            child: child,
          );
        },
      ),
    );
    if (result == true && context.mounted) {
      context.read<ClientProvider>().loadClients();
    }
  }
}

class ModernFormListTile extends StatelessWidget {
  final ISCIRForm form;

  const ModernFormListTile({super.key, required this.form});

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Colors.white,
            Colors.grey.shade50,
          ],
        ),
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: Theme.of(context).colorScheme.primary.withOpacity(0.08),
            blurRadius: 15,
            offset: const Offset(0, 5),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: () => _onFormTap(context),
          onLongPress: () => _showFormOptions(context),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                /// Form icon with gradient background
                Container(
                  width: 50,
                  height: 50,
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: [
                        _getFormColor(),
                        _getFormColor().withOpacity(0.7),
                      ],
                    ),
                    borderRadius: BorderRadius.circular(12),
                    boxShadow: [
                      BoxShadow(
                        color: _getFormColor().withOpacity(0.3),
                        blurRadius: 8,
                        offset: const Offset(0, 4),
                      ),
                    ],
                  ),
                  child: Icon(
                    _getFormIconData(),
                    color: Colors.white,
                    size: 24,
                  ),
                ),
                const SizedBox(width: 16),

                /// Form information
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        form.formType.description,
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                          color: Colors.black87,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Nr. ${form.reportNumber}',
                        style: TextStyle(
                          fontSize: 14,
                          color: Colors.grey.shade600,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Row(
                        children: [
                          Icon(
                            Icons.calendar_today,
                            size: 14,
                            color: Colors.grey.shade500,
                          ),
                          const SizedBox(width: 4),
                          Text(
                            '${form.reportDate.day}/${form.reportDate.month}/${form.reportDate.year}',
                            style: TextStyle(
                              color: Colors.grey.shade500,
                              fontSize: 12,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),

                /// Status badge and arrow
                Column(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                      decoration: BoxDecoration(
                        color: _getFormColor().withOpacity(0.1),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        form.formType.shortName,
                        style: TextStyle(
                          color: _getFormColor(),
                          fontSize: 10,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Icon(
                      Icons.arrow_forward_ios,
                      size: 16,
                      color: Colors.grey.shade400,
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Color _getFormColor() => form.formType.color;

  IconData _getFormIconData() => form.formType.icon;

  void _onFormTap(BuildContext context) {
    context.push('/clients/${form.clientId}/forms/${form.id}/edit').then((result) {
      if (result == true) {
        context.read<FormProvider>().loadFormsByClient(form.clientId);
      }
    });
  }

  void _showFormOptions(BuildContext context) {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (context) => Container(
        decoration: const BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            /// Handle bar
            Container(
              width: 40,
              height: 4,
              margin: const EdgeInsets.symmetric(vertical: 12),
              decoration: BoxDecoration(
                color: Colors.grey.shade300,
                borderRadius: BorderRadius.circular(2),
              ),
            ),

            /// Options
            _buildOptionTile(
              context,
              Icons.edit,
              'Editează Formular',
                  () => _editForm(context),
              Colors.blue,
            ),
            _buildOptionTile(
              context,
              Icons.picture_as_pdf,
              'Generează PDF',
                  () => _generatePdf(context),
              Colors.orange,
            ),
            _buildOptionTile(
              context,
              Icons.delete,
              'Șterge Formular',
                  () => _deleteForm(context),
              Colors.red,
            ),

            const SizedBox(height: 20),
          ],
        ),
      ),
    );
  }

  Widget _buildOptionTile(
      BuildContext context,
      IconData icon,
      String title,
      VoidCallback onTap,
      Color color,
      ) {
    return ListTile(
      leading: Container(
        padding: const EdgeInsets.all(8),
        decoration: BoxDecoration(
          color: color.withOpacity(0.1),
          borderRadius: BorderRadius.circular(8),
        ),
        child: Icon(icon, color: color, size: 20),
      ),
      title: Text(
        title,
        style: TextStyle(
          fontWeight: FontWeight.w500,
          color: color == Colors.red ? Colors.red : Colors.black87,
        ),
      ),
      onTap: () {
        Navigator.pop(context);
        onTap();
      },
    );
  }

  void _editForm(BuildContext context) {
    context.push('/clients/${form.clientId}/forms/${form.id}/edit').then((result) {
      if (result == true) {
        context.read<FormProvider>().loadFormsByClient(form.clientId);
      }
    });
  }

  Future<void> _generatePdf(BuildContext context) async {
    try {
      final client = context.read<ClientProvider>().getClientById(form.clientId);
      if (client == null) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: const Text('❌ Client negăsit!'),
            backgroundColor: Colors.red,
            behavior: SnackBarBehavior.floating,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
          ),
        );
        return;
      }

      final completeFormData = Map<String, dynamic>.from(form.formData);

      completeFormData.addAll({
        'client_name': client.name,
        'client_address': client.address,
        'client_street': client.fullStreet,
        'client_phone': client.phone,
        'client_email': client.email,
        'client_installation_location': client.installationLocation,
        'client_holder': client.holder,
        'nume_client': client.lastName,
        'prenume_client': client.firstName,
        'localitate_client': client.address,
        'adresa_client': client.fullStreet,
        'telefon_client': client.phone,
        'email_client': client.email,
        'loc_aparat_client': client.installationLocation,
        'detinator_client': client.holder,
      });

      print('DEBUG: Form data after adding client: ${completeFormData.keys.length} fields');

      Navigator.of(context).push(
        MaterialPageRoute(
          builder: (context) => PdfExportScreen(
            form: form,
            client: client,
            formData: completeFormData,
            selectedPdfType: 'raport_iscir',
          ),
        ),
      );

    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('❌ Eroare la generarea PDF: $e'),
          backgroundColor: Colors.red,
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        ),
      );
    }
  }

  void _deleteForm(BuildContext context) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: Colors.red.withOpacity(0.1),
                borderRadius: BorderRadius.circular(8),
              ),
              child: const Icon(Icons.warning, color: Colors.red),
            ),
            const SizedBox(width: 12),
            const Text('Șterge Formular'),
          ],
        ),
        content: Text(
          'Ștergi ${form.formType.description} nr. ${form.reportNumber}?\n\n'
          'Nu mai poate fi recuperat din aplicație. Din cloud dispare la următoarea încărcare.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Renunță'),
          ),
          ElevatedButton(
            onPressed: () async {
              Navigator.pop(context);
              await _performDelete(context);
            },
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
            child: const Text('Șterge', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );
  }

  Future<void> _performDelete(BuildContext context) async {
    final success = await context.read<FormProvider>().deleteForm(form.id!);

    if (context.mounted) {
      if (!success) {
        final error = context.read<FormProvider>().error;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(error ?? 'Ștergerea formularului a eșuat'),
            backgroundColor: Colors.red,
            behavior: SnackBarBehavior.floating,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
          ),
        );
        return;
      }
    }
  }
}