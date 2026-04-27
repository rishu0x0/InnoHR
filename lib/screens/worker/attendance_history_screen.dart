import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../providers/attendance_provider.dart';
import '../../providers/auth_provider.dart';
import '../../models/attendance_model.dart';
import '../../core/app_colors.dart';
import '../../core/app_styles.dart';
import '../../core/app_spacing.dart';
import '../../widgets/empty_state.dart';
import '../../widgets/skeleton_loader.dart';

// Attendance history screen
class AttendanceHistoryScreen extends StatefulWidget {
  const AttendanceHistoryScreen({super.key});

  @override
  State<AttendanceHistoryScreen> createState() => _AttendanceHistoryScreenState();
}

class _AttendanceHistoryScreenState extends State<AttendanceHistoryScreen> {
  DateTime? _startDate;
  DateTime? _endDate;
  bool _isInitialized = false;

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    _startDate = DateTime(now.year, now.month, 1);
    _endDate = DateTime(now.year, now.month + 1, 0);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _loadAttendanceHistory();
    });
  }

  Future<void> _loadAttendanceHistory() async {
    if (_startDate == null || _endDate == null) return;
    final authProvider = Provider.of<AuthProvider>(context, listen: false);
    final attendanceProvider = Provider.of<AttendanceProvider>(context, listen: false);
    final token = authProvider.token;

    if (token == null) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Authentication required. Please login again.'),
            backgroundColor: AppColors.error,
          ),
        );
      }
      return;
    }

    await attendanceProvider.fetchAttendanceHistory(
      startDate: _startDate!,
      endDate: _endDate!,
      token: token,
    );

    if (mounted) {
      setState(() {
        _isInitialized = true;
      });
    }
  }

  Future<void> _selectStartDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _startDate ?? DateTime.now(),
      firstDate: DateTime(2020),
      lastDate: DateTime.now(),
    );
    if (picked != null && picked != _startDate) {
      setState(() {
        _startDate = picked;
        if (_endDate != null && _endDate!.isBefore(picked)) {
          _endDate = picked;
        }
      });
      await _loadAttendanceHistory();
    }
  }

  Future<void> _selectEndDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _endDate ?? DateTime.now(),
      firstDate: _startDate ?? DateTime(2020),
      lastDate: DateTime.now(),
    );
    if (picked != null && picked != _endDate) {
      setState(() {
        _endDate = picked;
        if (_startDate != null && _startDate!.isAfter(picked)) {
          _startDate = picked;
        }
      });
      await _loadAttendanceHistory();
    }
  }

  String _formatDate(DateTime date) {
    return '${date.day}/${date.month}/${date.year}';
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Theme.of(context).colorScheme.background,
      appBar: AppBar(
        title: const Text('Attendance History'),
      ),
      body: SafeArea(
        child: Column(
          children: [
            _buildDateFilterSection(),
            Expanded(
              child: Consumer<AttendanceProvider>(
                builder: (context, attendanceProvider, _) {
                  if (!_isInitialized && attendanceProvider.isLoadingHistory) {
                    return _buildSkeletonList();
                  }

                  if (attendanceProvider.historyErrorMessage != null) {
                    return Center(
                      child: EmptyState(
                        icon: Icons.error_outline,
                        title: 'Error Loading History',
                        message: attendanceProvider.historyErrorMessage,
                        actionLabel: 'Retry',
                        onAction: () {
                          attendanceProvider.clearHistoryError();
                          _loadAttendanceHistory();
                        },
                      ),
                    );
                  }

                  if (attendanceProvider.attendanceHistory.isEmpty) {
                    return const EmptyState(
                      icon: Icons.event_busy,
                      title: 'No Records Found',
                      message: 'Try selecting a different date range.',
                    );
                  }

                  return RefreshIndicator(
                    onRefresh: _loadAttendanceHistory,
                    child: ListView.separated(
                      padding: AppSpacing.paddingMD,
                      itemCount: attendanceProvider.attendanceHistory.length,
                      separatorBuilder: (context, index) => const SizedBox(height: AppSpacing.md),
                      itemBuilder: (context, index) {
                        return _buildAttendanceCard(attendanceProvider.attendanceHistory[index]);
                      },
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildDateFilterSection() {
    return Container(
      padding: const EdgeInsets.fromLTRB(AppSpacing.md, AppSpacing.sm, AppSpacing.md, AppSpacing.md),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surface,
        border: Border(
          bottom: BorderSide(color: Theme.of(context).colorScheme.outlineVariant, width: 1),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: _buildDatePickerChip(
                  label: 'Start',
                  date: _startDate,
                  onTap: _selectStartDate,
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm),
                child: Icon(Icons.arrow_forward_rounded, size: 16, color: Theme.of(context).colorScheme.outline),
              ),
              Expanded(
                child: _buildDatePickerChip(
                  label: 'End',
                  date: _endDate,
                  onTap: _selectEndDate,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildDatePickerChip({
    required String label,
    required DateTime? date,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(AppSpacing.radiusLG),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md, vertical: AppSpacing.sm),
        decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.surfaceVariant,
          borderRadius: BorderRadius.circular(AppSpacing.radiusLG),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.calendar_today_outlined, size: 14, color: Theme.of(context).colorScheme.primary),
            const SizedBox(width: AppSpacing.sm),
            Text(
              date != null ? _formatDate(date) : label,
              style: AppStyles.bodyTextBold,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSkeletonList() {
    return ListView.separated(
      padding: AppSpacing.paddingMD,
      itemCount: 5,
      separatorBuilder: (_, __) => const SizedBox(height: AppSpacing.md),
      itemBuilder: (_, __) => Container(
        padding: AppSpacing.paddingMD,
        decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.surface,
          borderRadius: BorderRadius.circular(AppSpacing.radiusLG),
          boxShadow: AppColors.subtleShadow,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                SkeletonLoader(height: 20, width: 120),
                SkeletonLoader(height: 20, width: 80),
              ],
            ),
            const SizedBox(height: AppSpacing.md),
            const SkeletonLoader(height: 16, width: 180),
            const SizedBox(height: AppSpacing.sm),
            const SkeletonLoader(height: 16, width: 140),
          ],
        ),
      ),
    );
  }

  Widget _buildAttendanceCard(AttendanceModel attendance) {
    final isComplete = attendance.isComplete;
    final statusColor = isComplete ? AppColors.success : AppColors.warning;

    return Container(
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surface,
        borderRadius: BorderRadius.circular(AppSpacing.radiusLG),
        boxShadow: AppColors.subtleShadow,
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(AppSpacing.radiusLG),
          onTap: () => _showAttendanceDetails(attendance),
          child: IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Timeline left edge indicator
                Container(
                  width: 6,
                  decoration: BoxDecoration(
                    color: statusColor,
                    borderRadius: const BorderRadius.only(
                      topLeft: Radius.circular(AppSpacing.radiusLG),
                      bottomLeft: Radius.circular(AppSpacing.radiusLG),
                    ),
                  ),
                ),
                Expanded(
                  child: Padding(
                    padding: AppSpacing.paddingMD,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(attendance.formattedDate, style: AppStyles.heading3),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                              decoration: BoxDecoration(
                                color: statusColor.withValues(alpha: 0.1),
                                borderRadius: BorderRadius.circular(16),
                              ),
                              child: Text(
                                isComplete ? 'Complete' : 'Incomplete',
                                style: AppStyles.captionBold.copyWith(color: statusColor, fontSize: 11),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: AppSpacing.sm),
                        Row(
                          children: [
                            Expanded(
                              child: _buildTimeInfo(
                                label: 'Punch In',
                                time: attendance.formattedPunchInTime,
                                icon: Icons.login_outlined,
                              ),
                            ),
                            Container(width: 1, height: 24, color: Theme.of(context).colorScheme.outlineVariant),
                            Expanded(
                              child: Padding(
                                padding: const EdgeInsets.only(left: AppSpacing.md),
                                child: _buildTimeInfo(
                                  label: 'Punch Out',
                                  time: attendance.formattedPunchOutTime,
                                  icon: Icons.logout_outlined,
                                ),
                              ),
                            ),
                            if (attendance.formattedTotalHours != null) ...[
                              Container(width: 1, height: 24, color: Theme.of(context).colorScheme.outlineVariant),
                              Expanded(
                                child: Padding(
                                  padding: const EdgeInsets.only(left: AppSpacing.md),
                                  child: _buildTimeInfo(
                                    label: 'Duration',
                                    time: '${attendance.formattedTotalHours}h',
                                    icon: Icons.timer_outlined,
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildTimeInfo({
    required String label,
    required String? time,
    required IconData icon,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(icon, size: 14, color: Theme.of(context).colorScheme.outline),
            const SizedBox(width: 4),
            Text(label, style: AppStyles.caption),
          ],
        ),
        const SizedBox(height: 2),
        Text(
          time ?? '--:--',
          style: AppStyles.bodyTextBold.copyWith(
            color: time != null ? Theme.of(context).colorScheme.onSurface : Theme.of(context).colorScheme.outline,
          ),
        ),
      ],
    );
  }

  void _showAttendanceDetails(AttendanceModel attendance) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (context) => DraggableScrollableSheet(
        initialChildSize: 0.6,
        minChildSize: 0.4,
        maxChildSize: 0.9,
        expand: false,
        builder: (context, scrollController) => Container(
          decoration: BoxDecoration(
            color: Theme.of(context).colorScheme.surface,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(AppSpacing.radiusLG)),
          ),
          child: SingleChildScrollView(
            controller: scrollController,
            child: Padding(
              padding: AppSpacing.paddingLG,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Center(
                    child: Container(
                      width: 40,
                      height: 4,
                      margin: const EdgeInsets.only(bottom: AppSpacing.lg),
                      decoration: BoxDecoration(
                        color: Theme.of(context).colorScheme.outlineVariant,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                  Text('Timeline Details', style: AppStyles.heading2),
                  const SizedBox(height: AppSpacing.lg),
                  _buildDetailRow('Date', attendance.formattedDate, Icons.calendar_today_outlined),
                  const Divider(height: 32),
                  if (attendance.punchInTime != null) ...[
                    _buildDetailRow(
                      'Punch In Time',
                      attendance.formattedPunchInTime!,
                      Icons.login_outlined,
                      AppColors.success,
                    ),
                    if (attendance.punchInLatitude != null)
                      _buildDetailRow(
                        'Location',
                        '${attendance.punchInLatitude!.toStringAsFixed(6)}, ${attendance.punchInLongitude!.toStringAsFixed(6)}',
                        Icons.location_on_outlined,
                      ),
                    const Divider(height: 32),
                  ],
                  if (attendance.punchOutTime != null) ...[
                    _buildDetailRow(
                      'Punch Out Time',
                      attendance.formattedPunchOutTime!,
                      Icons.logout_outlined,
                      AppColors.error,
                    ),
                    if (attendance.punchOutLatitude != null)
                      _buildDetailRow(
                        'Location',
                        '${attendance.punchOutLatitude!.toStringAsFixed(6)}, ${attendance.punchOutLongitude!.toStringAsFixed(6)}',
                        Icons.location_on_outlined,
                      ),
                    const Divider(height: 32),
                  ],
                  if (attendance.totalHours != null)
                     _buildDetailRow(
                      'Total Duration',
                      '${attendance.formattedTotalHours} hours',
                      Icons.timer_outlined,
                      Theme.of(context).colorScheme.primary,
                    ),
                    const SizedBox(height: AppSpacing.xxl),
                    SizedBox(
                      width: double.infinity,
                      child: OutlinedButton(
                        onPressed: () => Navigator.pop(context),
                        child: const Text('Close'),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildDetailRow(String label, String value, IconData icon, [Color? color]) {
    final themeColor = color ?? Theme.of(context).colorScheme.onSurfaceVariant;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: themeColor.withValues(alpha: 0.1),
            shape: BoxShape.circle,
          ),
          child: Icon(icon, size: 20, color: themeColor),
        ),
        const SizedBox(width: AppSpacing.md),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(label, style: AppStyles.caption),
              const SizedBox(height: 2),
              Text(value, style: AppStyles.bodyTextBold),
            ],
          ),
        ),
      ],
    );
  }
}
