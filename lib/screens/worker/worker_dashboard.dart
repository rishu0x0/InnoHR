import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../providers/auth_provider.dart';
import '../../providers/attendance_provider.dart';
import '../../providers/announcements_provider.dart';
import '../../screens/login_screen.dart';
import '../../utils/role_utils.dart';
import '../../widgets/admin_controls.dart';
import '../admin/attendance_management_screen.dart' as admin;
import '../coordinator/attendance_management_screen.dart' as coordinator;
import '../admin/create_announcement_screen.dart' as admin_announcement;
import '../coordinator/create_announcement_screen.dart' as coordinator_announcement;
import '../coordinator/my_announcements_screen.dart';
import '../admin/add_worker_to_site_screen.dart' as admin_add_worker;
import '../coordinator/add_worker_to_site_screen.dart' as coordinator_add_worker;
import '../admin/workers_in_my_sites_screen.dart' as admin_workers;
import '../admin/add_site_screen.dart';
import '../admin/manage_sites_screen.dart';
import '../admin/add_site_coordinator_screen.dart';
import '../admin/assign_dee_to_site_screen.dart';
import '../admin/assign_ae_to_site_screen.dart';
import '../admin/promote_site_coordinator_screen.dart';
import '../coordinator/workers_in_my_sites_screen.dart' as coordinator_workers;
import '../shared/proxy_attendance_screen.dart';
import '../shared/change_password_screen.dart';
import 'punch_in_screen.dart';
import 'punch_out_screen.dart';
import 'attendance_history_screen.dart';
import 'announcements_screen.dart';
import 'worker_site_assignment_screen.dart';
import '../../widgets/upcoming_holidays_widget.dart';
import '../../core/app_colors.dart';
import '../../core/app_spacing.dart';
import '../../core/app_styles.dart';

// Worker dashboard screen (Redesigned Enterprise UI)
class WorkerDashboard extends StatefulWidget {
  const WorkerDashboard({super.key});

  @override
  State<WorkerDashboard> createState() => _WorkerDashboardState();
}

class _WorkerDashboardState extends State<WorkerDashboard> {
  int _selectedIndex = 0;

  @override
  void initState() {
    super.initState();
    // Default selected index: 0 for Admin (Workspace), 0 for others (Home)
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (RoleUtils.getUserRole() == 'admin' && _selectedIndex == 0) {
        // Technically index 0 is already Workspace for admin since Home is removed from the list,
        // so we don't need to change _selectedIndex. It will just point to the first item (Workspace).
      }
      _refreshTodayStatus();
      _loadAnnouncements();
    });
  }

  Future<void> _loadAnnouncements() async {
    final authProvider = Provider.of<AuthProvider>(context, listen: false);
    final announcementsProvider =
        Provider.of<AnnouncementsProvider>(context, listen: false);
    final token = authProvider.token;

    if (token != null) {
      await announcementsProvider.fetchAnnouncements(token: token);
    }
  }

  Future<void> _refreshTodayStatus() async {
    final authProvider = Provider.of<AuthProvider>(context, listen: false);
    final attendanceProvider =
        Provider.of<AttendanceProvider>(context, listen: false);
    final token = authProvider.token;

    if (token != null) {
      await attendanceProvider.refreshTodayStatus(token: token);
    }
  }

  void _handlePunchIn() {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => const PunchInScreen(),
      ),
    ).then((_) {
      _refreshTodayStatus();
    });
  }

  void _handlePunchOut() {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => const PunchOutScreen(),
      ),
    ).then((_) {
      _refreshTodayStatus();
    });
  }

  void _handleLogout() async {
    final authProvider = Provider.of<AuthProvider>(context, listen: false);
    
    final confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Logout'),
        content: const Text('Are you sure you want to logout?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.error,
              foregroundColor: AppColors.onError,
            ),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Logout'),
          ),
        ],
      ),
    );

    if (confirm == true && mounted) {
      await authProvider.logout();
      if (mounted) {
        Navigator.of(context).pushAndRemoveUntil(
          MaterialPageRoute(builder: (context) => const LoginScreen()),
          (route) => false,
        );
      }
    }
  }

  String _getUserName() {
    final authProvider = Provider.of<AuthProvider>(context, listen: false);
    final user = authProvider.user;
    if (user?.fullName != null && user!.fullName!.isNotEmpty) {
      return user.fullName!;
    } else if (user?.mobileNumber != null) {
      return user!.mobileNumber;
    }
    return 'User';
  }

  @override
  Widget build(BuildContext context) {
    final userRole = RoleUtils.getUserRole();
    final destinations = _buildNavDestinations(userRole);
    final children = _buildTabChildren(userRole);

    // Clamp selectedIndex to valid range when tab count changes per role
    final clampedIndex = _selectedIndex.clamp(0, destinations.length - 1);
    if (clampedIndex != _selectedIndex) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) setState(() => _selectedIndex = clampedIndex);
      });
    }

    return Scaffold(
      body: IndexedStack(
        index: clampedIndex,
        children: children,
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: clampedIndex,
        onDestinationSelected: (index) => setState(() => _selectedIndex = index),
        backgroundColor: Theme.of(context).colorScheme.surface,
        elevation: 0,
        indicatorColor: Theme.of(context).colorScheme.secondaryContainer,
        destinations: destinations,
      ),
    );
  }

  Widget _buildHomeTab() {
    final userName = _getUserName();
    final attendanceProvider = Provider.of<AttendanceProvider>(context);

    return SafeArea(
      child: RefreshIndicator(
        onRefresh: () async {
          await _refreshTodayStatus();
          await _loadAnnouncements();
        },
        child: SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: AppSpacing.paddingMD,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _buildHeader(userName),
              const SizedBox(height: AppSpacing.xl),
              _HeroStatusCard(
                hasPunchedIn: attendanceProvider.hasPunchedInToday,
                hasPunchedOut: attendanceProvider.hasPunchedOutToday,
                punchInTime: _formatTime(attendanceProvider.todayPunchInTime),
                punchOutTime: _formatTime(attendanceProvider.todayPunchOutTime),
                onPunchIn: _handlePunchIn,
                onPunchOut: _handlePunchOut,
              ),
              // const SizedBox(height: AppSpacing.xl), // Strategic Spatial Padding Rule (32px)
              // const UpcomingHolidaysWidget(),
              // const SizedBox(height: AppSpacing.xl), // Strategic Spatial Padding Rule (32px)
              // _buildAnnouncementsSection(),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildWorkspaceTab() {
    final userRole = RoleUtils.getUserRole();
    
    return SafeArea(
      child: CustomScrollView(
        slivers: [
          SliverAppBar(
            title: Text('Workspace', style: AppStyles.heading2),
            floating: true,
            backgroundColor: Theme.of(context).colorScheme.background,
            elevation: 0,
          ),
          SliverPadding(
            padding: AppSpacing.paddingMD,
            sliver: SliverList(
              delegate: SliverChildListDelegate([
                if (userRole == 'admin') ..._buildAdminWorkspace(),
                if (userRole == 'site_coordinator') ..._buildCoordinatorWorkspace(),
                if (userRole == 'worker') ..._buildWorkerWorkspace(),
                if (userRole == 'se') ..._buildSEWorkspace(),
                if (userRole == 'ee') ..._buildEEWorkspace(),
                if (userRole == 'dee') ..._buildDEEWorkspace(),
                if (userRole == 'ae') ..._buildAEWorkspace(),
                const SizedBox(height: AppSpacing.xxl),
              ]),
            ),
          ),
        ],
      ),
    );
  }

  /// Build the tab children list based on role
  List<Widget> _buildTabChildren(String userRole) {
    final bool showHome = !RoleUtils.isEngineeringRole(userRole) && userRole != 'admin';
    final bool showWorkspace = userRole != 'worker';
    return [
      if (showHome) _buildHomeTab(),
      if (showWorkspace) _buildWorkspaceTab(),
      _buildProfileTab(),
    ];
  }

  /// Build the nav destinations based on role
  List<NavigationDestination> _buildNavDestinations(String userRole) {
    final bool showHome = !RoleUtils.isEngineeringRole(userRole) && userRole != 'admin';
    final bool showWorkspace = userRole != 'worker';
    return [
      if (showHome)
        const NavigationDestination(
          icon: Icon(Icons.home_outlined),
          selectedIcon: Icon(Icons.home, color: AppColors.primary),
          label: 'Home',
        ),
      if (showWorkspace)
        const NavigationDestination(
          icon: Icon(Icons.grid_view_outlined),
          selectedIcon: Icon(Icons.grid_view, color: AppColors.primary),
          label: 'Workspace',
        ),
      const NavigationDestination(
        icon: Icon(Icons.person_outline),
        selectedIcon: Icon(Icons.person, color: AppColors.primary),
        label: 'Profile',
      ),
    ];
  }

  Widget _buildProfileTab() {
    final authProvider = Provider.of<AuthProvider>(context);
    final userName = _getUserName();
    final mobileNumber = authProvider.user?.mobileNumber ?? 'N/A';
    final userRole = RoleUtils.getUserRole();
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final isEngineering = RoleUtils.isEngineeringRole(userRole);

    return SafeArea(
      child: SingleChildScrollView(
        padding: AppSpacing.paddingMD,
        child: Column(
          children: [
            const SizedBox(height: AppSpacing.xl),
            CircleAvatar(
              radius: 48,
              backgroundColor: Theme.of(context).colorScheme.primaryContainer,
              child: Text(
                userName.isNotEmpty ? userName[0].toUpperCase() : 'U',
                style: AppStyles.heading1.copyWith(
                  color: Theme.of(context).colorScheme.primary,
                  fontSize: 36,
                ),
              ),
            ),
            const SizedBox(height: AppSpacing.md),
            Text(userName, style: AppStyles.heading2),
            const SizedBox(height: AppSpacing.xs),
            Text(mobileNumber, style: AppStyles.bodyTextSecondary),
            if (isEngineering && authProvider.user?.office != null) ...[
              const SizedBox(height: 4),
              Text(authProvider.user!.office!, style: AppStyles.bodyTextSecondary),
            ],
            const SizedBox(height: AppSpacing.sm),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.secondaryContainer,
                borderRadius: BorderRadius.circular(16),
              ),
              child: Text(
                RoleUtils.getRoleDisplayLabel(userRole).toUpperCase(),
                style: AppStyles.captionBold.copyWith(
                  color: Theme.of(context).colorScheme.onSecondaryContainer,
                ),
              ),
            ),
            const SizedBox(height: AppSpacing.xl),
            
            // Profile Actions
            Container(
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.surface,
                borderRadius: BorderRadius.circular(AppSpacing.radiusLG),
                boxShadow: AppColors.subtleShadow,
              ),
              child: Column(
                children: [
                  if (userRole == 'worker')
                    _buildSettingsTile(
                      icon: Icons.history,
                      title: 'My Attendance History',
                      onTap: () {
                        Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (context) => const AttendanceHistoryScreen(),
                          ),
                        );
                      },
                    ),
                  if (userRole == 'worker')
                    const Divider(height: 1),
                  _buildSettingsTile(
                    icon: Icons.lock_outline,
                    title: 'Change Password',
                    onTap: () {
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (context) => const ChangePasswordScreen(),
                        ),
                      );
                    },
                  ),
                  const Divider(height: 1),
                  _buildSettingsTile(
                    icon: Icons.logout,
                    title: 'Log Out',
                    textColor: AppColors.error,
                    iconColor: AppColors.error,
                    onTap: _handleLogout,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  List<Widget> _buildAdminWorkspace() {
    return [
      _buildWorkspaceSection('Overview', [
        const AdminControls(), // The existing AdminControls widget
      ]),
      const SizedBox(height: AppSpacing.lg),
      _buildWorkspaceSection('People & Sites', [
        _buildWorkspaceTile(Icons.person_add_outlined, 'Add Outsourced Personnel to Site', () => _navigateTo(const admin_add_worker.AddWorkerToSiteScreen())),
        _buildWorkspaceTile(Icons.groups_outlined, 'Outsourced Personnel in Sites', () => _navigateTo(const admin_workers.WorkersInMySitesScreen())),
        _buildWorkspaceTile(Icons.location_city_outlined, 'Manage Sites', () => _navigateTo(const ManageSitesScreen())),
        _buildWorkspaceTile(Icons.manage_accounts_outlined, 'Assign Site Coordinator', () => _navigateTo(const AddSiteCoordinatorScreen())),
        _buildWorkspaceTile(Icons.upgrade_outlined, 'Promote Coordinator', () => _navigateTo(const PromoteSiteCoordinatorScreen())),
      ]),
      const SizedBox(height: AppSpacing.lg),
      _buildWorkspaceSection('Attendance', [
        _buildWorkspaceTile(Icons.how_to_reg, 'Proxy Attendance', () => _navigateTo(const ProxyAttendanceScreen())),
        _buildWorkspaceTile(Icons.analytics_outlined, 'Attendance Management', () => _navigateTo(const admin.AttendanceManagementScreen())),
        _buildWorkspaceTile(Icons.history_outlined, 'All Attendance History', () => _navigateTo(const AttendanceHistoryScreen())),
      ]),
//       const SizedBox(height: AppSpacing.lg),
//       _buildWorkspaceSection('Communications', [
//         _buildWorkspaceTile(Icons.campaign_outlined, 'Create Announcement', () => _navigateTo(const admin_announcement.CreateAnnouncementScreen())),
//         _buildWorkspaceTile(Icons.list_alt_outlined, 'My Announcements', () => _navigateTo(const MyAnnouncementsScreen())),
//       ]),
    ];
  }

  List<Widget> _buildCoordinatorWorkspace() {
    return [
      _buildWorkspaceSection('People', [
        _buildWorkspaceTile(Icons.person_add_outlined, 'Add Outsourced Personnel to Site', () => _navigateTo(const coordinator_add_worker.AddWorkerToSiteScreen())),
        _buildWorkspaceTile(Icons.groups_outlined, 'Outsourced Personnel in My Sites', () => _navigateTo(const coordinator_workers.WorkersInMySitesScreen())),
      ]),
      const SizedBox(height: AppSpacing.lg),
      _buildWorkspaceSection('Attendance', [
        _buildWorkspaceTile(Icons.how_to_reg, 'Proxy Attendance', () => _navigateTo(const ProxyAttendanceScreen())),
        _buildWorkspaceTile(Icons.analytics_outlined, 'Attendance Management', () => _navigateTo(const coordinator.AttendanceManagementScreen())),
        _buildWorkspaceTile(Icons.history_outlined, 'Site Attendance History', () => _navigateTo(const AttendanceHistoryScreen())),
      ]),
//       const SizedBox(height: AppSpacing.lg),
//       _buildWorkspaceSection('Communications', [
//         _buildWorkspaceTile(Icons.campaign_outlined, 'Create Announcement', () => _navigateTo(const coordinator_announcement.CreateAnnouncementScreen())),
//         _buildWorkspaceTile(Icons.list_alt_outlined, 'My Announcements', () => _navigateTo(const MyAnnouncementsScreen())),
//       ]),
    ];
  }

  List<Widget> _buildWorkerWorkspace() {
    return [
      _buildWorkspaceSection('My Info', [
        _buildWorkspaceTile(Icons.business_outlined, 'My Site Assignment', () => _navigateTo(const WorkerSiteAssignmentScreen())),
      ]),
    ];
  }

  // ─── Engineering Hierarchy Workspaces ───

  List<Widget> _buildSEWorkspace() {
    return [
      _buildWorkspaceSection('Oversight', [
        _buildWorkspaceTile(Icons.analytics_outlined, 'Attendance Management', () => _navigateTo(const admin.AttendanceManagementScreen())),
        _buildWorkspaceTile(Icons.history_outlined, 'All Attendance History', () => _navigateTo(const AttendanceHistoryScreen())),
      ]),
    ];
  }

  List<Widget> _buildEEWorkspace() {
    return [
      _buildWorkspaceSection('Sites', [
        _buildWorkspaceTile(Icons.add_location_alt_outlined, 'Create Site', () => _navigateTo(const AddSiteScreen())),
        _buildWorkspaceTile(Icons.location_city_outlined, 'Manage My Sites', () => _navigateTo(const ManageSitesScreen())),
      ]),
      const SizedBox(height: AppSpacing.lg),
      _buildWorkspaceSection('People', [
        _buildWorkspaceTile(Icons.engineering_outlined, 'Assign DEE to Site', () => _navigateTo(const AssignDeeToSiteScreen())),
      ]),
      const SizedBox(height: AppSpacing.lg),
      _buildWorkspaceSection('Attendance', [
        _buildWorkspaceTile(Icons.analytics_outlined, 'Attendance Management', () => _navigateTo(const admin.AttendanceManagementScreen())),
        _buildWorkspaceTile(Icons.history_outlined, 'Attendance History', () => _navigateTo(const AttendanceHistoryScreen())),
      ]),
    ];
  }

  List<Widget> _buildDEEWorkspace() {
    return [
      _buildWorkspaceSection('Sites', [
        _buildWorkspaceTile(Icons.location_city_outlined, 'My Assigned Sites', () => _navigateTo(const ManageSitesScreen())),
      ]),
      const SizedBox(height: AppSpacing.lg),
      _buildWorkspaceSection('People', [
        _buildWorkspaceTile(Icons.engineering_outlined, 'Assign AE to Site', () => _navigateTo(const AssignAeToSiteScreen())),
        _buildWorkspaceTile(Icons.manage_accounts_outlined, 'Assign Site Coordinator', () => _navigateTo(const AddSiteCoordinatorScreen())),
        _buildWorkspaceTile(Icons.upgrade_outlined, 'Promote Coordinator', () => _navigateTo(const PromoteSiteCoordinatorScreen())),
        _buildWorkspaceTile(Icons.groups_outlined, 'Outsourced Personnel in My Sites', () => _navigateTo(const admin_workers.WorkersInMySitesScreen())),
      ]),
      const SizedBox(height: AppSpacing.lg),
      _buildWorkspaceSection('Attendance', [
        _buildWorkspaceTile(Icons.analytics_outlined, 'Attendance Management', () => _navigateTo(const admin.AttendanceManagementScreen())),
        _buildWorkspaceTile(Icons.history_outlined, 'Attendance History', () => _navigateTo(const AttendanceHistoryScreen())),
      ]),
    ];
  }

  List<Widget> _buildAEWorkspace() {
    return [
      _buildWorkspaceSection('Sites', [
        _buildWorkspaceTile(Icons.location_city_outlined, 'My Assigned Sites', () => _navigateTo(const ManageSitesScreen())),
      ]),
      const SizedBox(height: AppSpacing.lg),
      _buildWorkspaceSection('People', [
        _buildWorkspaceTile(Icons.person_add_outlined, 'Add Outsourced Personnel to Site', () => _navigateTo(const admin_add_worker.AddWorkerToSiteScreen())),
        _buildWorkspaceTile(Icons.groups_outlined, 'Outsourced Personnel in My Sites', () => _navigateTo(const admin_workers.WorkersInMySitesScreen())),
      ]),
      const SizedBox(height: AppSpacing.lg),
      _buildWorkspaceSection('Attendance', [
        _buildWorkspaceTile(Icons.how_to_reg, 'Proxy Attendance', () => _navigateTo(const ProxyAttendanceScreen())),
        _buildWorkspaceTile(Icons.analytics_outlined, 'Attendance Management', () => _navigateTo(const admin.AttendanceManagementScreen())),
        _buildWorkspaceTile(Icons.history_outlined, 'Attendance History', () => _navigateTo(const AttendanceHistoryScreen())),
      ]),
    ];
  }

  Widget _buildWorkspaceSection(String title, List<Widget> children) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(left: 4, bottom: 8),
          child: Text(
            title,
            style: AppStyles.label.copyWith(color: AppColors.textSecondary),
          ),
        ),
        Container(
          decoration: BoxDecoration(
            color: Theme.of(context).colorScheme.surface,
            borderRadius: BorderRadius.circular(AppSpacing.radiusLG),
            boxShadow: AppColors.subtleShadow,
          ),
          child: Column(
            children: children.asMap().entries.map((entry) {
              final index = entry.key;
              final child = entry.value;
              return Column(
                children: [
                  child,
                  if (index < children.length - 1)
                    const Divider(height: 1, indent: 56), // match icon width
                ],
              );
            }).toList(),
          ),
        ),
      ],
    );
  }

  Widget _buildWorkspaceTile(IconData icon, String title, VoidCallback onTap) {
    return ListTile(
      leading: Container(
        padding: const EdgeInsets.all(8),
        decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.surfaceVariant,
          borderRadius: BorderRadius.circular(8),
        ),
        child: Icon(icon, color: Theme.of(context).colorScheme.primary, size: 20),
      ),
      title: Text(title, style: AppStyles.bodyTextBold),
      trailing: Icon(Icons.chevron_right, color: Theme.of(context).colorScheme.outline, size: 20),
      onTap: onTap,
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(0)), // rely on parent container for radius
    );
  }

  Widget _buildSettingsTile({
    required IconData icon,
    required String title,
    required VoidCallback onTap,
    Color? textColor,
    Color? iconColor,
  }) {
    return ListTile(
      leading: Icon(icon, color: iconColor ?? Theme.of(context).colorScheme.onSurfaceVariant),
      title: Text(
        title, 
        style: AppStyles.bodyTextBold.copyWith(
          color: textColor ?? Theme.of(context).colorScheme.onSurface,
        ),
      ),
      trailing: Icon(Icons.chevron_right, color: Theme.of(context).colorScheme.outline, size: 20),
      onTap: onTap,
    );
  }

  void _navigateTo(Widget screen) {
    Navigator.push(context, MaterialPageRoute(builder: (context) => screen));
  }

  Widget _buildHeader(String userName) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Welcome,',
          style: AppStyles.bodyTextSecondary.copyWith(fontSize: 16),
        ),
        const SizedBox(height: 4),
        Text(
          userName,
          style: AppStyles.heading1,
        ),
      ],
    );
  }

  String? _formatTime(DateTime? time) {
    if (time == null) return null;
    final hours = time.hour.toString().padLeft(2, '0');
    final minutes = time.minute.toString().padLeft(2, '0');
    return '$hours:$minutes';
  }

  Widget _buildAnnouncementsSection() {
    return Consumer<AnnouncementsProvider>(
      builder: (context, announcementsProvider, _) {
        final announcements = announcementsProvider.announcements
            .where((a) => !a.isExpired)
            .take(3)
            .toList();

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text('Recent Updates', style: AppStyles.heading2),
                TextButton(
                  onPressed: () => _navigateTo(const AnnouncementsScreen()),
                  child: const Text('See All'),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.sm),
            if (announcementsProvider.isLoading)
              const Center(child: Padding(padding: EdgeInsets.all(AppSpacing.md), child: CircularProgressIndicator()))
            else if (announcements.isEmpty)
              Container(
                width: double.infinity,
                padding: AppSpacing.paddingLG,
                decoration: BoxDecoration(
                  color: Theme.of(context).colorScheme.surface,
                  borderRadius: BorderRadius.circular(AppSpacing.radiusLG),
                  boxShadow: AppColors.subtleShadow,
                ),
                child: Column(
                  children: [
                    Icon(Icons.inbox_outlined, size: 32, color: Theme.of(context).colorScheme.outline),
                    const SizedBox(height: AppSpacing.sm),
                    Text('No new updates', style: AppStyles.bodyTextSecondary),
                  ],
                ),
              )
            else
              Column(
                children: announcements.map((a) => _buildAnnouncementCard(a)).toList(),
              ),
          ],
        );
      },
    );
  }

  Widget _buildAnnouncementCard(announcement) {
    final priorityColor = announcement.priorityColor;

    return Container(
      margin: const EdgeInsets.only(bottom: AppSpacing.md),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surface,
        borderRadius: BorderRadius.circular(AppSpacing.radiusLG),
        boxShadow: AppColors.subtleShadow,
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(AppSpacing.radiusLG),
          onTap: () => _navigateTo(const AnnouncementsScreen()),
          child: Padding(
            padding: AppSpacing.paddingMD,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: priorityColor.withValues(alpha: 0.1),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(Icons.campaign, color: priorityColor, size: 20),
                ),
                const SizedBox(width: AppSpacing.md),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Expanded(
                            child: Text(
                              announcement.title,
                              style: AppStyles.bodyTextBold,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          Text(
                            announcement.formattedDate,
                            style: AppStyles.caption,
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text(
                        announcement.message,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: AppStyles.bodyTextSecondary,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _HeroStatusCard extends StatelessWidget {
  final bool hasPunchedIn;
  final bool hasPunchedOut;
  final String? punchInTime;
  final String? punchOutTime;
  final VoidCallback onPunchIn;
  final VoidCallback onPunchOut;

  const _HeroStatusCard({
    required this.hasPunchedIn,
    required this.hasPunchedOut,
    this.punchInTime,
    this.punchOutTime,
    required this.onPunchIn,
    required this.onPunchOut,
  });

  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final isCurrentlyOnShift = hasPunchedIn && !hasPunchedOut;

    // Determine state presentation
    String statusTitle;
    IconData statusIcon;
    Color statusColor;
    String statusDescription;

    if (isCurrentlyOnShift) {
      statusTitle = 'Currently on shift';
      statusIcon = Icons.work_outline;
      statusColor = AppColors.success;
      statusDescription = 'Punched in at ${punchInTime ?? "--"}';
    } else if (hasPunchedIn && hasPunchedOut) {
      statusTitle = 'Shift completed';
      statusIcon = Icons.check_circle_outline;
      statusColor = colorScheme.outline;
      statusDescription = 'Last punched out at ${punchOutTime ?? "--"}';
    } else {
      statusTitle = 'Ready to start';
      statusIcon = Icons.sensors;
      statusColor = AppColors.info;
      statusDescription = "You haven't punched in today.";
    }

    return Container(
      decoration: BoxDecoration(
        color: colorScheme.surface,
        borderRadius: BorderRadius.circular(AppSpacing.radiusLG),
        boxShadow: AppColors.elevatedShadow,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: AppSpacing.paddingLG,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: statusColor.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Icon(statusIcon, color: statusColor, size: 28),
                ),
                const SizedBox(width: AppSpacing.md),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(statusTitle, style: AppStyles.heading2),
                      const SizedBox(height: 4),
                      Text(statusDescription, style: AppStyles.bodyTextSecondary),
                    ],
                  ),
                ),
              ],
            ),
          ),
          if (true) ...[
            const Divider(height: 1),
            Padding(
              padding: AppSpacing.paddingSM,
              child: InkWell(
                onTap: isCurrentlyOnShift ? onPunchOut : onPunchIn,
                borderRadius: BorderRadius.circular(AppSpacing.radiusMD),
                child: Container(
                  width: double.infinity,
                  padding: AppSpacing.paddingMD,
                  decoration: BoxDecoration(
                    color: isCurrentlyOnShift ? colorScheme.surfaceVariant : colorScheme.primary,
                    borderRadius: BorderRadius.circular(AppSpacing.radiusMD),
                  ),
                  alignment: Alignment.center,
                  child: Text(
                    isCurrentlyOnShift ? 'End Shift (Punch Out)' : (hasPunchedIn && hasPunchedOut ? 'Start Next Shift (Punch In)' : 'Start Shift (Punch In)'),
                    style: AppStyles.buttonText.copyWith(
                      color: isCurrentlyOnShift ? colorScheme.onSurface : colorScheme.onPrimary,
                    ),
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
