import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/app_colors.dart';
import '../../providers/auth_provider.dart';
import '../../services/sites_service.dart';
import 'add_site_screen.dart';

/// Manage Sites Dashboard for Admin
/// Displays all sites with search, filter, and status toggle
class ManageSitesScreen extends StatefulWidget {
  const ManageSitesScreen({super.key});

  @override
  State<ManageSitesScreen> createState() => _ManageSitesScreenState();
}

class _ManageSitesScreenState extends State<ManageSitesScreen> {
  bool _isLoading = false;
  String _searchQuery = '';
  String _filterStatus = 'all'; // 'all', 'active', 'inactive'

  List<Map<String, dynamic>> _allSites = [];

  final SitesService _sitesService = SitesService();
  final TextEditingController _searchController = TextEditingController();

  @override
  void initState() {
    super.initState();
    _loadSites();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _loadSites() async {
    setState(() {
      _isLoading = true;
    });

    try {
      final authProvider = Provider.of<AuthProvider>(context, listen: false);
      final token = authProvider.token;

      if (token == null || token.isEmpty) {
        throw Exception('Authentication token not found');
      }

      final result = await _sitesService.getAllSites(token: token);

      if (result['success'] == true) {
        final sitesData = result['data']['sites'] as List<dynamic>;
        final fetchedSites = sitesData.map((site) => <String, dynamic>{
          'id': site['id'] as String,
          'name': site['name'] as String,
          'code': site['code'] as String? ?? '',
          'address': site['address'] as String? ?? '',
          'latitude': site['latitude'],
          'longitude': site['longitude'],
          'is_active': site['is_active'] as bool? ?? true,
        }).toList();

        setState(() {
          _allSites = fetchedSites;
          _isLoading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _isLoading = false;
        });
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Unable to load sites. Please try again.'),
            backgroundColor: AppColors.error,
          ),
        );
      }
    }
  }

  List<Map<String, dynamic>> get _filteredSites {
    return _allSites.where((site) {
      // Apply search filter
      final name = (site['name'] as String).toLowerCase();
      final code = (site['code'] as String).toLowerCase();
      final query = _searchQuery.toLowerCase();
      final matchesSearch = query.isEmpty ||
          name.contains(query) ||
          code.contains(query);

      // Apply status filter
      final isActive = site['is_active'] as bool;
      final matchesFilter = _filterStatus == 'all' ||
          (_filterStatus == 'active' && isActive) ||
          (_filterStatus == 'inactive' && !isActive);

      return matchesSearch && matchesFilter;
    }).toList();
  }

  Future<void> _toggleSiteStatus(Map<String, dynamic> site) async {
    final siteId = site['id'] as String;
    final currentStatus = site['is_active'] as bool;
    final newStatus = !currentStatus;

    try {
      final authProvider = Provider.of<AuthProvider>(context, listen: false);
      final token = authProvider.token;

      if (token == null || token.isEmpty) {
        throw Exception('Authentication token not found');
      }

      final result = await _sitesService.updateSiteStatus(
        token: token,
        siteId: siteId,
        isActive: newStatus,
      );

      if (result['success'] == true && mounted) {
        setState(() {
          final index = _allSites.indexWhere((s) => s['id'] == siteId);
          if (index != -1) {
            _allSites[index]['is_active'] = newStatus;
          }
        });
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              '${site['name']} ${newStatus ? 'activated' : 'deactivated'}',
            ),
            backgroundColor: AppColors.success,
            duration: const Duration(seconds: 2),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Something went wrong. Please try again.'),
            backgroundColor: AppColors.error,
          ),
        );
      }
    }
  }

  void _showFilterMenu() {
    showMenu<String>(
      context: context,
      position: const RelativeRect.fromLTRB(1000, 80, 0, 0),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      items: [
        PopupMenuItem(
          value: 'all',
          child: Row(
            children: [
              Icon(
                _filterStatus == 'all' ? Icons.radio_button_checked : Icons.radio_button_off,
                color: _filterStatus == 'all' ? AppColors.primary : AppColors.textSecondary,
                size: 20,
              ),
              const SizedBox(width: 8),
              const Text('All Sites'),
            ],
          ),
        ),
        PopupMenuItem(
          value: 'active',
          child: Row(
            children: [
              Icon(
                _filterStatus == 'active' ? Icons.radio_button_checked : Icons.radio_button_off,
                color: _filterStatus == 'active' ? AppColors.success : AppColors.textSecondary,
                size: 20,
              ),
              const SizedBox(width: 8),
              const Text('Active Sites'),
            ],
          ),
        ),
        PopupMenuItem(
          value: 'inactive',
          child: Row(
            children: [
              Icon(
                _filterStatus == 'inactive' ? Icons.radio_button_checked : Icons.radio_button_off,
                color: _filterStatus == 'inactive' ? AppColors.error : AppColors.textSecondary,
                size: 20,
              ),
              const SizedBox(width: 8),
              const Text('Inactive Sites'),
            ],
          ),
        ),
      ],
    ).then((value) {
      if (value != null) {
        setState(() {
          _filterStatus = value;
        });
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final filtered = _filteredSites;
    final activeCount = _allSites.where((s) => s['is_active'] == true).length;
    final inactiveCount = _allSites.length - activeCount;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Manage Sites'),
        elevation: 0,
        actions: [
          IconButton(
            icon: Badge(
              isLabelVisible: _filterStatus != 'all',
              smallSize: 8,
              child: const Icon(Icons.filter_list),
            ),
            onPressed: _showFilterMenu,
            tooltip: 'Filter',
          ),
          IconButton(
            icon: const Icon(Icons.refresh),
            onPressed: _loadSites,
            tooltip: 'Refresh',
          ),
        ],
      ),
      body: Column(
        children: [
          // Stats Bar
          _buildStatsBar(activeCount, inactiveCount),

          // Search Bar
          _buildSearchBar(),

          // Sites List
          Expanded(
            child: _isLoading
                ? const Center(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        CircularProgressIndicator(),
                        SizedBox(height: 16),
                        Text('Loading sites...'),
                      ],
                    ),
                  )
                : filtered.isEmpty
                    ? _buildEmptyState()
                    : RefreshIndicator(
                        onRefresh: _loadSites,
                        child: ListView.builder(
                          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                          itemCount: filtered.length,
                          itemBuilder: (context, index) {
                            return _buildSiteCard(filtered[index]);
                          },
                        ),
                      ),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _navigateToAddSite,
        icon: const Icon(Icons.add_location_alt),
        label: const Text('Add Site'),
        backgroundColor: AppColors.primary,
        foregroundColor: Colors.white,
      ),
    );
  }

  Widget _buildStatsBar(int activeCount, int inactiveCount) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [
            AppColors.primary.withValues(alpha: 0.08),
            AppColors.primary.withValues(alpha: 0.03),
          ],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
      ),
      child: Row(
        children: [
          _buildStatChip(
            label: 'Total',
            count: _allSites.length,
            color: AppColors.primary,
            isSelected: _filterStatus == 'all',
            onTap: () => setState(() => _filterStatus = 'all'),
          ),
          const SizedBox(width: 8),
          _buildStatChip(
            label: 'Active',
            count: activeCount,
            color: AppColors.success,
            isSelected: _filterStatus == 'active',
            onTap: () => setState(() => _filterStatus = 'active'),
          ),
          const SizedBox(width: 8),
          _buildStatChip(
            label: 'Inactive',
            count: inactiveCount,
            color: AppColors.error,
            isSelected: _filterStatus == 'inactive',
            onTap: () => setState(() => _filterStatus = 'inactive'),
          ),
        ],
      ),
    );
  }

  Widget _buildStatChip({
    required String label,
    required int count,
    required Color color,
    required bool isSelected,
    required VoidCallback onTap,
  }) {
    return Expanded(
      child: GestureDetector(
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          padding: const EdgeInsets.symmetric(vertical: 10),
          decoration: BoxDecoration(
            color: isSelected ? color.withValues(alpha: 0.15) : Colors.white,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: isSelected ? color : Colors.grey.shade300,
              width: isSelected ? 1.5 : 1,
            ),
          ),
          child: Column(
            children: [
              Text(
                '$count',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                  color: isSelected ? color : AppColors.textPrimary,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                label,
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w500,
                  color: isSelected ? color : AppColors.textSecondary,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildSearchBar() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
      child: TextField(
        controller: _searchController,
        onChanged: (value) {
          setState(() {
            _searchQuery = value;
          });
        },
        decoration: InputDecoration(
          hintText: 'Search by name or code...',
          prefixIcon: const Icon(Icons.search, color: AppColors.textSecondary),
          suffixIcon: _searchQuery.isNotEmpty
              ? IconButton(
                  icon: const Icon(Icons.clear, size: 20),
                  onPressed: () {
                    _searchController.clear();
                    setState(() {
                      _searchQuery = '';
                    });
                  },
                )
              : null,
          filled: true,
          fillColor: Colors.white,
          contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: BorderSide(color: Colors.grey.shade300),
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: BorderSide(color: Colors.grey.shade300),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: const BorderSide(color: AppColors.primary, width: 1.5),
          ),
        ),
      ),
    );
  }

  Widget _buildSiteCard(Map<String, dynamic> site) {
    final isActive = site['is_active'] as bool;
    final hasLocation = site['latitude'] != null && site['longitude'] != null;

    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      elevation: 2,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Title Row
            Row(
              children: [
                // Site Icon
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: isActive
                        ? AppColors.primary.withValues(alpha: 0.1)
                        : Colors.grey.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(
                    Icons.location_city,
                    color: isActive ? AppColors.primary : Colors.grey,
                    size: 24,
                  ),
                ),
                const SizedBox(width: 12),
                // Name and code
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        site['name'] as String,
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                          color: isActive
                              ? AppColors.textPrimary
                              : AppColors.textSecondary,
                        ),
                      ),
                      if ((site['code'] as String).isNotEmpty) ...[
                        const SizedBox(height: 2),
                        Text(
                          'Code: ${site['code']}',
                          style: const TextStyle(
                            fontSize: 13,
                            color: AppColors.textSecondary,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                // Status Toggle
                Column(
                  children: [
                    Switch(
                      value: isActive,
                      onChanged: (_) => _toggleSiteStatus(site),
                      activeColor: AppColors.success,
                      inactiveThumbColor: Colors.grey.shade400,
                    ),
                    Text(
                      isActive ? 'Active' : 'Inactive',
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.bold,
                        color: isActive ? AppColors.success : Colors.grey,
                      ),
                    ),
                  ],
                ),
              ],
            ),
            // Address row
            if ((site['address'] as String).isNotEmpty) ...[
              const SizedBox(height: 10),
              Row(
                children: [
                  const Icon(Icons.location_on, size: 16, color: AppColors.textSecondary),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      site['address'] as String,
                      style: const TextStyle(
                        fontSize: 13,
                        color: AppColors.textSecondary,
                      ),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
            ],
            // Location indicator
            if (hasLocation) ...[
              const SizedBox(height: 6),
              Row(
                children: [
                  const Icon(Icons.my_location, size: 14, color: AppColors.info),
                  const SizedBox(width: 6),
                  Text(
                    'GPS: ${_formatCoord(site['latitude'])}, ${_formatCoord(site['longitude'])}',
                    style: const TextStyle(
                      fontSize: 11,
                      color: AppColors.info,
                    ),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }

  String _formatCoord(dynamic coord) {
    if (coord == null) return '--';
    final val = double.tryParse(coord.toString());
    if (val == null) return '--';
    return val.toStringAsFixed(4);
  }

  Widget _buildEmptyState() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            Icons.location_off_outlined,
            size: 64,
            color: Colors.grey.shade400,
          ),
          const SizedBox(height: 16),
          Text(
            _searchQuery.isNotEmpty
                ? 'No sites match your search'
                : _filterStatus != 'all'
                    ? 'No ${_filterStatus} sites found'
                    : 'No sites found',
            style: const TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w500,
              color: AppColors.textSecondary,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            _searchQuery.isNotEmpty
                ? 'Try a different search term'
                : 'Tap the + button to add a site',
            style: const TextStyle(
              fontSize: 14,
              color: AppColors.textSecondary,
            ),
          ),
        ],
      ),
    );
  }

  void _navigateToAddSite() {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => const AddSiteScreen(),
      ),
    ).then((_) {
      // Refresh sites when returning from add site screen
      _loadSites();
    });
  }
}

