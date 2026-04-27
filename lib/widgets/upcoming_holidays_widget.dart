import 'package:flutter/material.dart';
import '../core/app_colors.dart';
import '../core/app_spacing.dart';
import '../core/app_styles.dart';

class Holiday {
  final String name;
  final String date; // E.g. 04/03/2026
  final String displayDate; // E.g. 04 Mar
  final String weekday;
  final bool isImportant;

  const Holiday({
    required this.name,
    required this.date,
    required this.displayDate,
    required this.weekday,
    this.isImportant = false,
  });
}

class UpcomingHolidaysWidget extends StatelessWidget {
  final List<Holiday> holidays;

  const UpcomingHolidaysWidget({
    super.key,
    this.holidays = const [
      Holiday(name: 'Holi', date: '04/03/2026', displayDate: '04 Mar', weekday: 'Wednesday', isImportant: true),
      Holiday(name: 'Ramzan', date: '21/03/2026', displayDate: '21 Mar', weekday: 'Saturday'),
      Holiday(name: 'Bakri-Eid', date: '27/05/2026', displayDate: '27 May', weekday: 'Wednesday'),
      Holiday(name: 'Raksha Bandhan', date: '28/08/2026', displayDate: '28 Aug', weekday: 'Friday'),
      Holiday(name: 'Independence Day', date: '15/08/2026', displayDate: '15 Aug', weekday: 'Saturday', isImportant: true),
    ],
  });

  @override
  Widget build(BuildContext context) {
    if (holidays.isEmpty) {
      return _buildEmptyState(context);
    }

    final nearestHoliday = holidays.first;
    final otherHolidays = holidays.length > 1 ? holidays.sublist(1) : <Holiday>[];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text('Upcoming Holidays', style: AppStyles.heading2),
            TextButton(
              onPressed: () {},
              child: const Text('View Calendar'),
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.sm),
        
        // Featured / Nearest Holiday Card (Prominent)
        SizedBox(
          width: double.infinity,
          child: _buildFeaturedHolidayCard(context, nearestHoliday),
        ),
        
        // Horizontal list of secondary holidays
        if (otherHolidays.isNotEmpty) ...[
          const SizedBox(height: AppSpacing.md),
          SizedBox(
            height: 120, // Increased compact height to fit larger text scales safely without overflowing
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: otherHolidays.length,
              separatorBuilder: (context, index) => const SizedBox(width: AppSpacing.md),
              itemBuilder: (context, index) {
                return _buildSecondaryHolidayCard(context, otherHolidays[index]);
              },
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildEmptyState(BuildContext context) {
    return Column(
       crossAxisAlignment: CrossAxisAlignment.start,
       children: [
         Text('Upcoming Holidays', style: AppStyles.heading2),
         const SizedBox(height: AppSpacing.sm),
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
              Icon(Icons.event_available_outlined, size: 32, color: Theme.of(context).colorScheme.outline),
              const SizedBox(height: AppSpacing.sm),
              Text('No upcoming holidays in the near future', style: AppStyles.bodyTextSecondary, textAlign: TextAlign.center),
            ],
          ),
        ),
      ]
    );
  }

  Widget _buildFeaturedHolidayCard(BuildContext context, Holiday holiday) {
    final theme = Theme.of(context);
    // Use primary container for the featured background to make it pop
    final bgColor = holiday.isImportant 
        ? theme.colorScheme.primaryContainer 
        : theme.colorScheme.surfaceVariant;
    
    final accentColor = holiday.isImportant
        ? theme.colorScheme.primary
        : theme.colorScheme.onSurfaceVariant;

    return Container(
      width: double.infinity,
      padding: AppSpacing.paddingLG,
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(AppSpacing.radiusLG),
        boxShadow: AppColors.elevatedShadow, 
        // A subtle left border act as a modern ribbon indicator
        border: Border(
           left: BorderSide(
              color: accentColor,
              width: 4,
           ),
        ),
      ),
      child: Row(
        children: [
           // Date Block (Calendar style)
           Container(
             padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
             decoration: BoxDecoration(
               color: theme.colorScheme.surface,
               borderRadius: BorderRadius.circular(AppSpacing.radiusMD),
               boxShadow: AppColors.subtleShadow,
             ),
             child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    holiday.displayDate.split(' ')[0], // e.g., '04'
                    style: AppStyles.heading1.copyWith(color: accentColor, fontSize: 24), // Reduced from 28
                  ),
                  Text(
                    holiday.displayDate.split(' ')[1].toUpperCase(), // e.g., 'MAR'
                    style: AppStyles.captionBold.copyWith(color: theme.colorScheme.onSurfaceVariant),
                  ),
                ],
             ),
           ),
           const SizedBox(width: AppSpacing.lg),
           
           // Details Block
           Expanded(
             child: Column(
               crossAxisAlignment: CrossAxisAlignment.start,
               children: [
                 Row(
                   crossAxisAlignment: CrossAxisAlignment.start,
                   children: [
                     Icon(
                       Icons.event_outlined, 
                       size: 16, 
                       color: holiday.isImportant ? accentColor : theme.colorScheme.outline
                     ),
                     const SizedBox(width: AppSpacing.xs),
                     Expanded(
                       child: Text(
                          holiday.weekday,
                          style: AppStyles.bodyTextSecondary.copyWith(
                            color: holiday.isImportant ? accentColor : theme.colorScheme.onSurfaceVariant,
                            fontWeight: FontWeight.w600,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                       ),
                     ),
                     if (holiday.isImportant) ...[
                        const SizedBox(width: AppSpacing.xs),
                        Icon(Icons.star_rounded, size: 14, color: AppColors.warning),
                     ]
                   ],
                 ),
                 const SizedBox(height: 4),
                 Text(
                   holiday.name,
                   style: AppStyles.heading2.copyWith(fontSize: 20, color: theme.colorScheme.onSurface), // Reduced from 22
                   maxLines: 1,
                   overflow: TextOverflow.ellipsis,
                 ),
                 const SizedBox(height: 4),
                 Text(
                   'Next upcoming public holiday',
                   style: AppStyles.caption,
                   maxLines: 1,
                   overflow: TextOverflow.ellipsis,
                 ),
               ],
             ),
           ),
        ],
      ),
    );
  }

  Widget _buildSecondaryHolidayCard(BuildContext context, Holiday holiday) {
    return Container(
      width: 160, // Slightly wider for full date
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12), // Give more vertical space inside
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surface,
        borderRadius: BorderRadius.circular(AppSpacing.radiusMD),
        boxShadow: AppColors.subtleShadow,
        border: holiday.isImportant 
            ? Border.all(color: Theme.of(context).colorScheme.primary.withValues(alpha: 0.3), width: 1.5)
            : Border.all(color: Theme.of(context).colorScheme.outlineVariant, width: 1),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Text(
                  holiday.name,
                  style: AppStyles.bodyTextBold.copyWith(fontSize: 14),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              if (holiday.isImportant)
                Icon(Icons.star_rounded, size: 14, color: AppColors.warning),
            ],
          ),
          const SizedBox(height: 6),
          Row(
            children: [
               Icon(Icons.event_outlined, size: 12, color: Theme.of(context).colorScheme.outline),
               const SizedBox(width: 4),
               Expanded(
                 child: Text(
                   holiday.displayDate,
                   style: AppStyles.captionBold.copyWith(
                     color: holiday.isImportant ? Theme.of(context).colorScheme.primary : Theme.of(context).colorScheme.onSurface,
                   ),
                   maxLines: 1,
                   overflow: TextOverflow.ellipsis,
                 ),
               ),
            ],
          ),
          const SizedBox(height: 2),
          Text(
            holiday.weekday,
            style: AppStyles.caption,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ),
    );
  }
}
