import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/app_colors.dart';
import '../../providers/auth_provider.dart';
import '../../widgets/custom_button.dart';
import '../../services/users_service.dart';
import 'add_site_coordinator_screen.dart';

class PromoteSiteCoordinatorScreen extends StatefulWidget {
  const PromoteSiteCoordinatorScreen({super.key});

  @override
  State<PromoteSiteCoordinatorScreen> createState() =>
      _PromoteSiteCoordinatorScreenState();
}

class _PromoteSiteCoordinatorScreenState
    extends State<PromoteSiteCoordinatorScreen> {
  final _formKey = GlobalKey<FormState>();

  String? _selectedWorkerId;
  
  bool _isLoading = false;
  bool _isLoadingWorkers = false;

  List<Map<String, dynamic>> _unassignedWorkers = [];

  final UsersService _usersService = UsersService();

  @override
  void initState() {
    super.initState();
    _loadUnassignedWorkers();
  }

  Future<void> _loadUnassignedWorkers() async {
    setState(() {
      _isLoadingWorkers = true;
    });

    try {
      final authProvider = Provider.of<AuthProvider>(context, listen: false);
      final token = authProvider.token;

      if (token == null || token.isEmpty) {
        throw Exception('Authentication token not found');
      }

      final result = await _usersService.getUnassignedWorkers(token: token);

      if (result['success'] == true) {
        final workersData = result['data']['workers'] as List<dynamic>;
        final fetchedWorkers = workersData.map((worker) {
          return {
            'id': worker['id'] as String,
            'name': worker['full_name'] as String? ?? 'Unnamed Worker',
            'mobile': worker['mobile_number'] as String? ?? '',
            'role': worker['role'] as String? ?? 'worker',
          };
        }).toList();

        setState(() {
          _unassignedWorkers = fetchedWorkers;
          _isLoadingWorkers = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _isLoadingWorkers = false;
        });
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Unable to load workers. Please try again.'),
            backgroundColor: AppColors.error,
          ),
        );
      }
    }
  }

  Future<void> _promoteWorker() async {
    if (!_formKey.currentState!.validate() || _selectedWorkerId == null) {
      return;
    }

    setState(() {
      _isLoading = true;
    });

    try {
      final authProvider = Provider.of<AuthProvider>(context, listen: false);
      final token = authProvider.token;

      if (token == null || token.isEmpty) {
        throw Exception('Authentication token not found');
      }

      final promotedUserId = _selectedWorkerId!;

      // Call API to patch promotion
      final result = await _usersService.promoteToSiteCoordinator(
        token: token,
        userId: promotedUserId,
      );

      if (result['success'] != true) {
        throw Exception('Failed to promote user');
      }
      
      if (mounted) {
        _showSuccessDialog(promotedUserId);
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Promotion failed. Please try again.'),
            backgroundColor: AppColors.error,
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() {
          _isLoading = false;
        });
      }
    }
  }

  void _showSuccessDialog(String promotedUserId) {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) => AlertDialog(
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
        ),
        title: const Row(
          children: [
            Icon(Icons.check_circle, color: AppColors.success, size: 28),
            SizedBox(width: 12),
            Expanded(child: Text('User promoted successfully')),
          ],
        ),
        content: const Text(
          'Do you want to assign a site to this coordinator now?',
          style: TextStyle(fontSize: 16),
        ),
        actions: [
          TextButton(
            onPressed: () {
              Navigator.pop(context); // Close dialog
              _handleAssignLater();
            },
            child: const Text('Assign Later', style: TextStyle(color: Colors.grey)),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.primary,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(8),
              ),
            ),
            onPressed: () {
              Navigator.pop(context); // Close dialog
              _handleAssignNow(promotedUserId);
            },
            child: const Text('Assign Site Now'),
          ),
        ],
      ),
    );
  }

  void _handleAssignLater() {
    setState(() {
      _selectedWorkerId = null;
    });
    _loadUnassignedWorkers(); // Refresh list to remove the promoted user

    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Coordinator promoted successfully. Site can be assigned later.'),
        backgroundColor: AppColors.success,
      ),
    );
  }

  void _handleAssignNow(String promotedUserId) {
    // Navigate with the coordinator ID to auto-select without relying on pushNamed unregistered route
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => AddSiteCoordinatorScreen(
          preSelectedCoordinatorId: promotedUserId,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Promote Coordinator'),
        elevation: 0,
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _buildHeaderCard(),
              const SizedBox(height: 24),

              // Unassigned Outsourced Personnel Selection
              Row(
                children: [
                  Icon(Icons.engineering, color: AppColors.primary, size: 20),
                  const SizedBox(width: 8),
                  const Text(
                    'Select Unassigned Worker',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                      color: AppColors.textPrimary,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              _buildWorkerDropdown(),
              const SizedBox(height: 32),

              // Promote Button
              CustomButton(
                text: 'Promote to Site-Coordinator',
                onPressed: (_isLoading || _selectedWorkerId == null)
                    ? () {} // Do nothing if disabled
                    : _promoteWorker,
                icon: Icons.upgrade,
                isLoading: _isLoading,
                // We'll mimic disabled style by wrapping or modifying colors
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
          colors: [
            AppColors.primary,
            AppColors.primary.withValues(alpha: 0.7),
          ],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.2),
              borderRadius: BorderRadius.circular(12),
            ),
            child: const Icon(
              Icons.stars,
              color: Colors.white,
              size: 32,
            ),
          ),
          const SizedBox(width: 16),
          const Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Promote Worker',
                  style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.bold,
                    color: Colors.white,
                  ),
                ),
                SizedBox(height: 4),
                Text(
                  'Elevate an unassigned worker role to Site Coordinator status.',
                  style: TextStyle(
                    fontSize: 14,
                    color: Colors.white70,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildWorkerDropdown() {
    return Card(
      elevation: 2,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
      ),
      child: Padding(
        padding: const EdgeInsets.all(4),
        child: DropdownButtonFormField<String>(
          value: _selectedWorkerId,
          isDense: true,
          decoration: InputDecoration(
            labelText: 'Outsourced Personnel',
            prefixIcon: const Icon(Icons.person_search, color: AppColors.primary, size: 20),
            contentPadding: const EdgeInsets.symmetric(vertical: 12, horizontal: 12),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
            ),
            filled: true,
            fillColor: AppColors.surfaceVariant,
          ),
          hint: _isLoadingWorkers
              ? const Text('Loading workers...')
              : Text(_unassignedWorkers.isEmpty
                  ? 'No unassigned workers available'
                  : 'Choose a worker to promote'),
          isExpanded: true,
          items: _isLoadingWorkers
              ? []
              : _unassignedWorkers.map((worker) {
                  final mobile = worker['mobile'] as String;
                  final displayText = mobile.isNotEmpty
                      ? '${worker['name']} ($mobile)'
                      : worker['name'] as String;
                  return DropdownMenuItem<String>(
                    value: worker['id'] as String,
                    child: Text(
                      displayText,
                      style: const TextStyle(
                        fontWeight: FontWeight.w500,
                        fontSize: 14,
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                  );
                }).toList(),
          onChanged: _isLoadingWorkers || _unassignedWorkers.isEmpty
              ? null
              : (value) {
                  setState(() {
                    _selectedWorkerId = value;
                  });
                },
          validator: (value) {
            if (value == null || value.isEmpty) {
              return 'Please select an unassigned worker';
            }
            return null;
          },
        ),
      ),
    );
  }
}

