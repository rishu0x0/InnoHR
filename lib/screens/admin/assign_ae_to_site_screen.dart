import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/app_colors.dart';
import '../../providers/auth_provider.dart';
import '../../widgets/custom_button.dart';
import '../../services/sites_service.dart';

/// Assign AE to Site Screen (DEE only)
/// Allows Deputy Execution Engineers to assign Assistant Engineers to their assigned sites.
class AssignAeToSiteScreen extends StatefulWidget {
  const AssignAeToSiteScreen({super.key});

  @override
  State<AssignAeToSiteScreen> createState() => _AssignAeToSiteScreenState();
}

class _AssignAeToSiteScreenState extends State<AssignAeToSiteScreen> {
  final _formKey = GlobalKey<FormState>();

  String? _selectedSiteId;
  String? _selectedAeId;

  bool _isLoading = false;
  bool _isLoadingSites = false;
  bool _isLoadingAes = false;

  List<Map<String, dynamic>> _mySites = [];
  List<Map<String, dynamic>> _availableAes = [];

  final SitesService _sitesService = SitesService();

  @override
  void initState() {
    super.initState();
    _loadMySites();
  }

  Future<void> _loadMySites() async {
    setState(() => _isLoadingSites = true);

    try {
      final authProvider = Provider.of<AuthProvider>(context, listen: false);
      final token = authProvider.token;
      if (token == null || token.isEmpty) throw Exception('Auth token not found');

      // For DEE, getAllSites falls back to /sites/my which returns assigned sites
      final result = await _sitesService.getAllSites(token: token);

      if (result['success'] == true) {
        final sitesData = result['data']['sites'] as List<dynamic>;
        final fetchedSites = sitesData
            .where((site) => site['is_active'] == true)
            .map((site) => <String, dynamic>{
                  'id': site['id'] as String,
                  'name': site['name'] as String,
                  'code': site['code'] as String? ?? '',
                })
            .toList();

        setState(() {
          _mySites = fetchedSites;
          _isLoadingSites = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isLoadingSites = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Unable to load sites. Please try again.'), backgroundColor: AppColors.error),
        );
      }
    }
  }

  Future<void> _loadAvailableAes(String siteId) async {
    setState(() {
      _isLoadingAes = true;
      _selectedAeId = null;
      _availableAes = [];
    });

    try {
      final authProvider = Provider.of<AuthProvider>(context, listen: false);
      final token = authProvider.token;
      if (token == null || token.isEmpty) throw Exception('Auth token not found');

      final result = await _sitesService.getUnassignedAes(token: token, siteId: siteId);

      if (result['success'] == true) {
        final aesData = result['data']['aes'] as List<dynamic>;
        final fetchedAes = aesData.map((ae) => <String, dynamic>{
              'id': ae['id'] as String,
              'name': ae['full_name'] as String? ?? 'Unnamed',
              'mobile': ae['mobile_number'] as String? ?? '',
              'office': ae['office'] as String? ?? '',
            }).toList();

        setState(() {
          _availableAes = fetchedAes;
          _isLoadingAes = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isLoadingAes = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Unable to load AEs. Please try again.'), backgroundColor: AppColors.error),
        );
      }
    }
  }

  Future<void> _assignAe() async {
    if (!_formKey.currentState!.validate()) return;

    setState(() => _isLoading = true);

    try {
      final authProvider = Provider.of<AuthProvider>(context, listen: false);
      final token = authProvider.token;
      if (token == null || token.isEmpty) throw Exception('Auth token not found');

      final selectedSite = _mySites.firstWhere((s) => s['id'] == _selectedSiteId);
      final selectedAe = _availableAes.firstWhere((a) => a['id'] == _selectedAeId);

      await _sitesService.assignAeToSite(
        token: token,
        siteId: _selectedSiteId!,
        aeId: _selectedAeId!,
      );

      if (mounted) {
        showDialog(
          context: context,
          barrierDismissible: false,
          builder: (context) => AlertDialog(
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            title: const Row(
              children: [
                Icon(Icons.check_circle, color: AppColors.success, size: 28),
                SizedBox(width: 12),
                Text('Success'),
              ],
            ),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('${selectedAe['name']} has been assigned to ${selectedSite['name']}!'),
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: AppColors.success.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Column(
                    children: [
                      Row(children: [
                        const Icon(Icons.location_city, color: AppColors.success, size: 16),
                        const SizedBox(width: 8),
                        Expanded(child: Text('Site: ${selectedSite['name']}', style: const TextStyle(color: AppColors.success, fontWeight: FontWeight.bold, fontSize: 12))),
                      ]),
                      const SizedBox(height: 6),
                      Row(children: [
                        const Icon(Icons.person, color: AppColors.success, size: 16),
                        const SizedBox(width: 8),
                        Expanded(child: Text('AE: ${selectedAe['name']}', style: const TextStyle(color: AppColors.success, fontWeight: FontWeight.bold, fontSize: 12))),
                      ]),
                    ],
                  ),
                ),
              ],
            ),
            actions: [
              TextButton(
                onPressed: () {
                  Navigator.pop(context);
                  Navigator.pop(context);
                },
                child: const Text('OK'),
              ),
            ],
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Something went wrong. Please try again.'),
            backgroundColor: AppColors.error,
            action: SnackBarAction(label: 'Retry', textColor: Colors.white, onPressed: _assignAe),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Assign AE to Site'), elevation: 0),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _buildHeaderCard(),
              const SizedBox(height: 24),
              _buildSectionHeader('Select Site', Icons.location_city),
              const SizedBox(height: 12),
              _buildSiteDropdown(),
              const SizedBox(height: 24),
              _buildSectionHeader('Select AE', Icons.person),
              const SizedBox(height: 12),
              _buildAeDropdown(),
              const SizedBox(height: 32),
              CustomButton(
                text: 'Assign AE',
                onPressed: _isLoading ? () {} : _assignAe,
                icon: Icons.person_add,
                isLoading: _isLoading,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildHeaderCard() {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [AppColors.primary, AppColors.primary.withValues(alpha: 0.7)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.2), borderRadius: BorderRadius.circular(12)),
            child: const Icon(Icons.person_add_alt_1, color: Colors.white, size: 32),
          ),
          const SizedBox(width: 16),
          const Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Assign AE', style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: Colors.white)),
                SizedBox(height: 4),
                Text('Assign an Assistant Engineer to your site', style: TextStyle(fontSize: 14, color: Colors.white70)),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSectionHeader(String title, IconData icon) {
    return Row(children: [
      Icon(icon, color: AppColors.primary, size: 20),
      const SizedBox(width: 8),
      Text(title, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: AppColors.textPrimary)),
    ]);
  }

  Widget _buildSiteDropdown() {
    return Card(
      elevation: 2,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: Padding(
        padding: const EdgeInsets.all(4),
        child: DropdownButtonFormField<String>(
          value: _selectedSiteId,
          isDense: true,
          decoration: InputDecoration(
            labelText: 'Select Site',
            prefixIcon: const Icon(Icons.location_city, color: AppColors.primary, size: 20),
            contentPadding: const EdgeInsets.symmetric(vertical: 12, horizontal: 12),
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
            filled: true,
            fillColor: AppColors.surfaceVariant,
          ),
          hint: _isLoadingSites
              ? const Text('Loading sites...')
              : Text(_mySites.isEmpty ? 'No sites assigned to you' : 'Choose a site'),
          isExpanded: true,
          items: _isLoadingSites
              ? []
              : _mySites.map((site) {
                  final code = site['code'] as String;
                  final displayText = code.isNotEmpty ? '${site['name']} ($code)' : site['name'] as String;
                  return DropdownMenuItem<String>(
                    value: site['id'] as String,
                    child: Text(displayText, style: const TextStyle(fontWeight: FontWeight.w500, fontSize: 14), overflow: TextOverflow.ellipsis),
                  );
                }).toList(),
          onChanged: _isLoadingSites || _mySites.isEmpty
              ? null
              : (value) {
                  setState(() => _selectedSiteId = value);
                  if (value != null) _loadAvailableAes(value);
                },
          validator: (value) => (value == null || value.isEmpty) ? 'Please select a site' : null,
        ),
      ),
    );
  }

  Widget _buildAeDropdown() {
    return Card(
      elevation: 2,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: Padding(
        padding: const EdgeInsets.all(4),
        child: DropdownButtonFormField<String>(
          value: _selectedAeId,
          isDense: true,
          decoration: InputDecoration(
            labelText: 'Select AE',
            prefixIcon: const Icon(Icons.person, color: AppColors.primary, size: 20),
            contentPadding: const EdgeInsets.symmetric(vertical: 12, horizontal: 12),
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
            filled: true,
            fillColor: AppColors.surfaceVariant,
          ),
          hint: _selectedSiteId == null
              ? const Text('Select a site first')
              : _isLoadingAes
                  ? const Text('Loading AEs...')
                  : Text(_availableAes.isEmpty ? 'No AEs available' : 'Choose an AE'),
          isExpanded: true,
          items: _isLoadingAes || _selectedSiteId == null
              ? []
              : _availableAes.map((ae) {
                  final mobile = ae['mobile'] as String;
                  final office = ae['office'] as String;
                  final subtitle = [if (mobile.isNotEmpty) mobile, if (office.isNotEmpty) office].join(' Â· ');
                  final displayText = subtitle.isNotEmpty ? '${ae['name']} ($subtitle)' : ae['name'] as String;
                  return DropdownMenuItem<String>(
                    value: ae['id'] as String,
                    child: Text(displayText, style: const TextStyle(fontWeight: FontWeight.w500, fontSize: 14), overflow: TextOverflow.ellipsis),
                  );
                }).toList(),
          onChanged: _isLoadingAes || _availableAes.isEmpty || _selectedSiteId == null
              ? null
              : (value) => setState(() => _selectedAeId = value),
          validator: (value) => (value == null || value.isEmpty) ? 'Please select an AE' : null,
        ),
      ),
    );
  }
}

