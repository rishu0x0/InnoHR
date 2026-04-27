import 'package:flutter/material.dart';
import '../../core/app_colors.dart';

/// One-stop shop for reusable Enterprise UI components & style guide.
/// Use these patterns throughout the app to maintain consistency.
class EnterpriseStyleGuideScreen extends StatelessWidget {
  const EnterpriseStyleGuideScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Enterprise Design System')),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _buildSectionHeader(context, 'Typography'),
            _buildTypographySection(context),
            const Divider(height: 48),

            _buildSectionHeader(context, 'Buttons'),
            _buildButtonsSection(context),
            const Divider(height: 48),

            _buildSectionHeader(context, 'Input Fields'),
            _buildInputsSection(context),
            const Divider(height: 48),

            _buildSectionHeader(context, 'Cards & Containers'),
            _buildCardsSection(context),
            const Divider(height: 48),

            _buildSectionHeader(context, 'Feedback & Status'),
            _buildStatusSection(context),
          ],
        ),
      ),
    );
  }

  Widget _buildSectionHeader(BuildContext context, String title) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Text(
        title,
        style: Theme.of(context).textTheme.headlineMedium?.copyWith(
              color: Theme.of(context).colorScheme.primary,
            ),
      ),
    );
  }

  // --- 1. Typography Examples ---
  Widget _buildTypographySection(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Headline Large', style: textTheme.headlineLarge),
        const SizedBox(height: 8),
        Text('Headline Medium', style: textTheme.headlineMedium),
        const SizedBox(height: 8),
        Text('Title Large (Section Headers)', style: textTheme.titleLarge),
        const SizedBox(height: 8),
        Text('Body Large (Primary Content)', style: textTheme.bodyLarge),
        const SizedBox(height: 8),
        Text('Body Medium (Secondary Content)', style: textTheme.bodyMedium),
        const SizedBox(height: 8),
        Text('Label Small (Captions/Overlines)', style: textTheme.labelSmall),
      ],
    );
  }

  // --- 2. Button Examples ---
  Widget _buildButtonsSection(BuildContext context) {
    return Wrap(
      spacing: 16,
      runSpacing: 16,
      children: [
        // Primary Action
        ElevatedButton(
          onPressed: () {},
          child: const Text('Primary Action'),
        ),
        // Primary with Icon
        ElevatedButton.icon(
          onPressed: () {},
          icon: const Icon(Icons.add),
          label: const Text('Add Item'),
        ),
        // Secondary Action
        OutlinedButton(
          onPressed: () {},
          child: const Text('Secondary Action'),
        ),
        // Tertiary / Text Action
        TextButton(
          onPressed: () {},
          child: const Text('Cancel'),
        ),
        // Disabled State
        const ElevatedButton(
          onPressed: null,
          child: Text('Disabled'),
        ),
      ],
    );
  }

  // --- 3. Input Examples ---
  Widget _buildInputsSection(BuildContext context) {
    return const Column(
      children: [
        TextField(
          decoration: InputDecoration(
            labelText: 'Username',
            hintText: 'Enter your corporate ID',
            prefixIcon: Icon(Icons.person),
            helperText: 'Required for login',
          ),
        ),
        SizedBox(height: 16),
        TextField(
          decoration: InputDecoration(
            labelText: 'Password',
            prefixIcon: Icon(Icons.lock),
            suffixIcon: Icon(Icons.visibility),
            errorText: 'Incorrect password', // Shows error state
          ),
        ),
      ],
    );
  }

  // --- 4. Card Examples ---
  Widget _buildCardsSection(BuildContext context) {
    return Column(
      children: [
        // Standard Information Card
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16.0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(Icons.analytics, color: Theme.of(context).colorScheme.primary),
                    const SizedBox(width: 12),
                    Text(
                      'Summary Report',
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                const Text(
                  'This card uses the standard enterprise elevation and rounded corners. '
                  'Use this for grouping related content.',
                ),
                const SizedBox(height: 16),
                Align(
                  alignment: Alignment.centerRight,
                  child: TextButton(onPressed: () {}, child: const Text('View Details')),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),
        // Actionable List Item
        Card(
          elevation: 0,
          color: Theme.of(context).colorScheme.surfaceVariant.withValues(alpha: 0.5),
          child: ListTile(
            leading: const CircleAvatar(child: Text('JD')),
            title: const Text('John Doe'),
            subtitle: const Text('Site Engineer - Pending Approval'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () {},
          ),
        ),
      ],
    );
  }

  // --- 5. Status & Feedback Examples ---
  Widget _buildStatusSection(BuildContext context) {
    return Wrap(
      spacing: 16,
      runSpacing: 16,
      children: [
        _buildStatusChip(context, 'Active', AppColors.statusActive),
        _buildStatusChip(context, 'Pending', AppColors.statusPending),
        _buildStatusChip(context, 'Rejected', AppColors.statusRejected),
        _buildStatusChip(context, 'Inactive', AppColors.statusInactive),
      ],
    );
  }

  Widget _buildStatusChip(BuildContext context, String label, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: color.withValues(alpha: 0.5)),
      ),
      child: Text(
        label.toUpperCase(),
        style: Theme.of(context).textTheme.labelSmall?.copyWith(
              color: color,
              fontWeight: FontWeight.bold,
              letterSpacing: 1.0,
            ),
      ),
    );
  }
}
