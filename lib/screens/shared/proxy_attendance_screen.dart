import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/app_colors.dart';
import '../../providers/auth_provider.dart';
import '../../services/sites_service.dart';
import 'proxy_attendance_screen/proxy_punch_action_screen.dart';

class ProxyAttendanceScreen extends StatefulWidget {
  const ProxyAttendanceScreen({super.key});

  @override
  State<ProxyAttendanceScreen> createState() => _ProxyAttendanceScreenState();
}

class _ProxyAttendanceScreenState extends State<ProxyAttendanceScreen> {
  final SitesService _sitesService = SitesService();
  
  bool _isLoadingSites = false;
  bool _isLoadingWorkers = false;
  
  List<Map<String, dynamic>> _mySites = [];
  List<Map<String, dynamic>> _workers = [];
  
  String? _selectedSiteId;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    _loadSites();
  }

  Future<void> _loadSites() async {
    setState(() {
      _isLoadingSites = true;
      _errorMessage = null;
    });

    try {
      final authProvider = Provider.of<AuthProvider>(context, listen: false);
      final token = authProvider.token;
      final userRole = authProvider.user?.role;

      if (token == null) return;

      Map<String, dynamic> result;
      if (userRole == 'admin') {
        result = await _sitesService.getAllSites(token: token);
      } else {
        result = await _sitesService.getMySites(token: token);
      }

      if (result['success'] == true) {
        final sitesData = result['data']['sites'] as List<dynamic>;
        setState(() {
          _mySites = sitesData.map((s) => {
            'id': s['id'] as String,
            'name': s['name'] as String,
            'code': s['code'] as String? ?? '',
          }).toList();
        });
      }
    } catch (e) {
      setState(() {
        _errorMessage = 'Failed to load sites: $e';
      });
    } finally {
      setState(() {
        _isLoadingSites = false;
      });
    }
  }

  Future<void> _loadWorkers(String siteId) async {
    setState(() {
      _selectedSiteId = siteId;
      _isLoadingWorkers = true;
      _errorMessage = null;
      _workers = [];
    });

    try {
      final authProvider = Provider.of<AuthProvider>(context, listen: false);
      final token = authProvider.token;

      if (token == null) return;

      final result = await _sitesService.getWorkersBySite(
        token: token,
        siteId: siteId,
      );

      if (result['success'] == true) {
        final workersData = result['data']['workers'] as List<dynamic>;
        setState(() {
          _workers = workersData.map((w) => {
            'id': w['id'] as String,
            'name': w['name'] as String? ?? 'Unnamed Worker',
            'mobile': w['mobile_number'] as String? ?? '',
          }).toList();
        });
      }
    } catch (e) {
      setState(() {
        _errorMessage = 'Failed to load workers: $e';
      });
    } finally {
      setState(() {
        _isLoadingWorkers = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Proxy Attendance'),
      ),
      body: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (_errorMessage != null)
              Container(
                padding: const EdgeInsets.all(12),
                margin: const EdgeInsets.only(bottom: 16),
                decoration: BoxDecoration(
                  color: AppColors.error.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: AppColors.error.withValues(alpha: 0.3)),
                ),
                child: Text(
                  _errorMessage!,
                  style: const TextStyle(color: AppColors.error),
                ),
              ),
            
            // Site Selection
            Card(
              elevation: 2,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                child: DropdownButtonFormField<String>(
                  value: _selectedSiteId,
                  decoration: const InputDecoration(
                    labelText: 'Select Target Site',
                    prefixIcon: Icon(Icons.business, color: AppColors.primary),
                    border: InputBorder.none,
                  ),
                  hint: _isLoadingSites 
                      ? const Text('Loading sites...') 
                      : const Text('Choose a site'),
                  items: _mySites.map((site) {
                    final code = site['code'] as String;
                    final display = code.isNotEmpty ? '${site['name']} ($code)' : site['name'];
                    return DropdownMenuItem<String>(
                      value: site['id'],
                      child: Text(display, overflow: TextOverflow.ellipsis),
                    );
                  }).toList(),
                  onChanged: _isLoadingSites ? null : (value) {
                    if (value != null) _loadWorkers(value);
                  },
                ),
              ),
            ),
            const SizedBox(height: 24),
            
            // Workers List
            if (_selectedSiteId != null) ...[
              const Text(
                'Select Outsourced Personnel to Proxy',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 12),
              Expanded(
                child: _isLoadingWorkers
                    ? const Center(child: CircularProgressIndicator())
                    : _workers.isEmpty
                        ? const Center(child: Text('No workers found for this site.'))
                        : ListView.builder(
                            itemCount: _workers.length,
                            itemBuilder: (context, index) {
                              final worker = _workers[index];
                              return Card(
                                margin: const EdgeInsets.only(bottom: 12),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                child: ListTile(
                                  leading: CircleAvatar(
                                    backgroundColor: AppColors.primaryContainer,
                                    child: Text(
                                      worker['name'][0].toUpperCase(),
                                      style: const TextStyle(color: AppColors.primary),
                                    ),
                                  ),
                                  title: Text(worker['name'], style: const TextStyle(fontWeight: FontWeight.bold)),
                                  subtitle: Text(worker['mobile']),
                                  trailing: ElevatedButton(
                                    style: ElevatedButton.styleFrom(
                                      backgroundColor: AppColors.primary,
                                      foregroundColor: AppColors.onPrimary,
                                      shape: RoundedRectangleBorder(
                                        borderRadius: BorderRadius.circular(20),
                                      ),
                                    ),
                                    onPressed: () {
                                      Navigator.push(
                                        context,
                                        MaterialPageRoute(
                                          builder: (context) => ProxyPunchActionScreen(
                                            targetWorkerId: worker['id'],
                                            targetWorkerName: worker['name'],
                                            siteId: _selectedSiteId!,
                                          ),
                                        ),
                                      );
                                    },
                                    child: const Text('Punch'),
                                  ),
                                ),
                              );
                            },
                          ),
              ),
            ] else ...[
              const Expanded(
                child: Center(
                  child: Text(
                    'Please select a site to view active workforce',
                    style: TextStyle(color: Colors.grey, fontSize: 16),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
