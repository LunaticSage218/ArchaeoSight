import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

class HelpPage extends StatelessWidget {
  const HelpPage({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: ListView(
        padding: const EdgeInsets.all(16.0),
        children: [
          _buildHeader(context),
          const SizedBox(height: 24),
          _buildSection(
            context,
            icon: Icons.dashboard_outlined,
            title: '1. Getting Started',
            children: [
              _buildSubsection(
                context,
                'Creating Your First Project',
                'Projects organize your archaeological site data, including pXRF readings, site maps, and analysis results.',
                steps: [
                  'Navigate to the "Projects" section from the main menu',
                  'Tap the "+" button to create a new project',
                  'Enter a descriptive project name (e.g., "Site_2025_ExcavationA")',
                  'Your project is now ready to receive data',
                ],
              ),
              _buildSubsection(
                context,
                'Uploading pXRF Data',
                'ArchaeoSight accepts CSV files from pXRF analyzers with element concentration readings.',
                steps: [
                  'Open your project',
                  'Tap the "+" floating action button',
                  'Select your pXRF CSV file from your device',
                  'The app will automatically clean and normalize the data',
                  'Supported elements: Ag, Al, As, Au, Ca, Cr, Cu, Fe, K, Mg, Mn, Ni, P, Pb, Sr, Ti, V, Zn',
                  'Units are automatically converted to ppm (parts per million)',
                ],
                notes: [
                  'CSV files must have a header row with element names',
                  'Element columns can be in any order',
                  'Missing elements will be filled with 0.0',
                  'Error columns (marked with +/-) are automatically ignored',
                ],
              ),
            ],
          ),
          const SizedBox(height: 24),
          _buildSection(
            context,
            icon: Icons.insights_outlined,
            title: '2. Running Predictions',
            children: [
              _buildSubsection(
                context,
                'Material Classification',
                'The built-in GBDT (Gradient Boosted Decision Trees) model can classify materials based on elemental composition.',
                steps: [
                  'Navigate to "Model Predictions"',
                  'Select your project from the dropdown',
                  'Choose a CSV file to analyze',
                  'Select prediction mode:',
                  '  • Binary Mode: Classifies as Soil vs. Non-soil',
                  '  • Multiclass Mode: Identifies specific materials (Clay, Obsidian, Bone, etc.)',
                  'Tap "Run Predictions"',
                  'Results show predicted class and confidence scores',
                ],
              ),
              _buildSubsection(
                context,
                'Generating Heatmaps',
                'Visualize spatial patterns in your data with probability heatmaps.',
                steps: [
                  'After running predictions, scroll to "Heatmap Configuration"',
                  'Enter GPS coordinates (optional):',
                  '  • NW Corner Latitude/Longitude: Reference point for your site',
                  '  • Grid Spacing: Distance between sample points (in meters)',
                  'Configure heatmap parameters:',
                  '  • Site Width/Height: Grid dimensions',
                  '  • Layer: Filter data by excavation layer',
                  '  • N Best Points: Number of top predictions to visualize',
                  'Tap "Generate Heatmap"',
                  'Use pinch-to-zoom and pan gestures to explore the heatmap',
                ],
                notes: [
                  'Heatmaps use a propagation algorithm that spreads probability values from sample points',
                  'Warmer colors (red, orange, yellow) indicate higher probability',
                  'Cooler colors (blue, green) indicate lower probability',
                  'The legend shows the probability scale',
                ],
              ),
              _buildSubsection(
                context,
                'Adjusting Filter Presets',
                'Focus on specific elements relevant to your research.',
                steps: [
                  'Tap the filter icon in the CSV viewer',
                  'Select or create a preset (e.g., "Core Elements": Cu, K, Ca, P)',
                  'Save custom presets for reuse across projects',
                ],
              ),
            ],
          ),
          const SizedBox(height: 24),
          _buildSection(
            context,
            icon: Icons.map_outlined,
            title: '3. Site Maps',
            children: [
              _buildSubsection(
                context,
                'Adding Site Maps',
                'Import site plans, excavation grids, or aerial imagery to overlay with your data.',
                steps: [
                  'Open your project',
                  'Navigate to the "Site Maps" tab',
                  'Tap "Add Site Map"',
                  'Select an image file (JPG, PNG, WEBP, BMP, GIF supported)',
                  'The map will be saved to your project folder',
                ],
              ),
              _buildSubsection(
                context,
                'Viewing Site Maps',
                'Browse and zoom into your site imagery.',
                steps: [
                  'Tap on any site map thumbnail to view full screen',
                  'Use pinch-to-zoom and pan gestures',
                  'Swipe to navigate between multiple site maps',
                ],
                notes: [
                  'Future updates will support map annotation and point overlays',
                ],
              ),
            ],
          ),
          const SizedBox(height: 24),
          _buildSection(
            context,
            icon: Icons.sync_outlined,
            title: '4. Sync & Cloud Storage',
            children: [
              _buildSubsection(
                context,
                'Understanding Sync',
                'ArchaeoSight is offline-first: all data is stored locally on your device. Sync provides optional cloud backup via your personal GitHub repository.',
                steps: [
                  'When you upload files while offline, they are queued automatically',
                  'Once online, files sync to your personal GitHub repo (repo-{yourUserId})',
                  'Synced files are accessible from any device where you log in',
                ],
              ),
              _buildSubsection(
                context,
                'Managing the Sync Queue',
                'View and control which files are syncing.',
                steps: [
                  'Navigate to "Sync Queue"',
                  'View all queued files waiting to upload',
                  'Tap the queue icon to see upload progress',
                  'Remove files from queue by tapping the delete icon',
                ],
                notes: [
                  'Large CSV files may take time to upload on slow connections',
                  'Uploads automatically pause when offline and resume when connectivity returns',
                ],
              ),
              _buildSubsection(
                context,
                'Browsing Cloud Files',
                'Access your synced data from the cloud.',
                steps: [
                  'In "Sync Queue", browse your GitHub repository structure',
                  'Navigate folders by tapping folder names',
                  'Select files to download to your device',
                  'Create new folders with the "+" button',
                ],
              ),
            ],
          ),
          const SizedBox(height: 24),
          _buildSection(
            context,
            icon: Icons.tips_and_updates_outlined,
            title: '5. Tips & Best Practices',
            children: [
              _buildTipsList(context, [
                TipItem(
                  'Consistent Naming',
                  'Use descriptive project names with dates and location codes for easy identification',
                  Icons.folder_outlined,
                ),
                TipItem(
                  'Regular Backups',
                  'Sync your data regularly, especially before major fieldwork sessions',
                  Icons.backup_outlined,
                ),
                TipItem(
                  'Grid Coordinates',
                  'Maintain consistent grid coordinate systems across your excavation units for accurate heatmaps',
                  Icons.grid_on_outlined,
                ),
                TipItem(
                  'Element Selection',
                  'Different archaeological materials have distinct elemental signatures. Experiment with filter presets to highlight relevant elements',
                  Icons.science_outlined,
                ),
                TipItem(
                  'Layer Analysis',
                  'Analyze each stratigraphic layer separately to track temporal changes in soil composition',
                  Icons.layers_outlined,
                ),
                TipItem(
                  'Quality Control',
                  'Review raw CSV data before running predictions to ensure data quality',
                  Icons.verified_outlined,
                ),
              ]),
            ],
          ),
          const SizedBox(height: 24),
          _buildSection(
            context,
            icon: Icons.troubleshoot_outlined,
            title: '6. Troubleshooting',
            children: [
              _buildTroubleshootingItem(
                context,
                'CSV File Won\'t Upload',
                [
                  'Ensure the file has a .csv extension',
                  'Check that the first row contains element names',
                  'Verify the file isn\'t corrupted or empty',
                  'Try opening the CSV in a text editor to check formatting',
                ],
              ),
              _buildTroubleshootingItem(
                context,
                'Predictions Not Running',
                [
                  'Verify you\'ve selected both a project and a CSV file',
                  'Ensure you\'ve chosen a prediction mode (Binary or Multiclass)',
                  'Check that the CSV contains the required element columns',
                  'Wait for the model to finish loading (check status message)',
                ],
              ),
              _buildTroubleshootingItem(
                context,
                'Heatmap Not Generating',
                [
                  'Ensure predictions have been run first',
                  'Check that your data contains X and Y coordinate columns',
                  'Verify site dimensions are reasonable for your dataset',
                  'Try reducing "N Best Points" if memory issues occur',
                ],
              ),
              _buildTroubleshootingItem(
                context,
                'Files Not Syncing',
                [
                  'Check your internet connection (look for "Online" status)',
                  'Verify you\'re logged in (check profile icon)',
                  'Navigate to Sync Queue to see upload status',
                  'Large files may take several minutes on slow connections',
                ],
              ),
              _buildTroubleshootingItem(
                context,
                'App Performance Issues',
                [
                  'Close and restart the app',
                  'Reduce heatmap grid size for better performance',
                  'Archive old projects you\'re not actively using',
                  'Clear device cache if storage is running low',
                ],
              ),
            ],
          ),
          const SizedBox(height: 24),
          _buildSection(
            context,
            icon: Icons.info_outlined,
            title: '7. Technical Information',
            children: [
              _buildInfoCard(
                context,
                'About the Machine Learning Model',
                'The classification model uses Gradient Boosted Decision Trees (GBDT) trained on pXRF data from archaeological contexts. The model analyzes 18 element concentrations to classify materials.',
              ),
              _buildInfoCard(
                context,
                'Data Privacy',
                'All data is stored locally on your device. When you enable sync, data is uploaded to your personal GitHub repository that only you can access. ArchaeoSight does not store or access your data on external servers.',
              ),
              _buildInfoCard(
                context,
                'Element Units',
                'All element concentrations are normalized to parts per million (ppm). Percentage values from pXRF output are automatically converted (1% = 10,000 ppm).',
              ),
              _buildInfoCard(
                context,
                'Heatmap Algorithm',
                'Heatmaps use a multi-source BFS (Breadth-First Search) propagation algorithm that spreads probability values from sample points with controlled decay. This creates smooth probability gradients that help visualize spatial patterns.',
              ),
            ],
          ),
          const SizedBox(height: 24),
          _buildSection(
            context,
            icon: Icons.contact_support_outlined,
            title: '8. Support & Feedback',
            children: [
              _buildContactInfo(context),
            ],
          ),
          const SizedBox(height: 48),
        ],
      ),
    );
  }

  Widget _buildHeader(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(Icons.help_outline, size: 32, color: theme.colorScheme.primary),
            const SizedBox(width: 12),
            Text(
              'User Manual',
              style: theme.textTheme.headlineMedium?.copyWith(
                fontWeight: FontWeight.bold,
                color: theme.colorScheme.primary,
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Text(
          'Complete guide to using ArchaeoSight for archaeological site analysis',
          style: theme.textTheme.bodyLarge?.copyWith(
            color: theme.colorScheme.onSurface.withOpacity(0.7),
          ),
        ),
        const Divider(height: 32),
      ],
    );
  }

  Widget _buildSection(
    BuildContext context, {
    required IconData icon,
    required String title,
    required List<Widget> children,
  }) {
    final theme = Theme.of(context);
    return Card(
      elevation: 2,
      child: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(icon, color: theme.colorScheme.secondary),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    title,
                    style: theme.textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ],
            ),
            const Divider(height: 24),
            ...children,
          ],
        ),
      ),
    );
  }

  Widget _buildSubsection(
    BuildContext context,
    String title,
    String description, {
    List<String>? steps,
    List<String>? notes,
  }) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 16.0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w600,
              color: theme.colorScheme.primary,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            description,
            style: theme.textTheme.bodyMedium,
          ),
          if (steps != null) ...[
            const SizedBox(height: 12),
            ...steps.asMap().entries.map((entry) {
              final isIndented = entry.value.startsWith('  ');
              return Padding(
                padding: EdgeInsets.only(
                  left: isIndented ? 32.0 : 16.0,
                  bottom: 6.0,
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      isIndented ? '◦' : '${entry.key + 1}.',
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: theme.colorScheme.primary,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        entry.value.trim(),
                        style: theme.textTheme.bodyMedium,
                      ),
                    ),
                  ],
                ),
              );
            }).toList(),
          ],
          if (notes != null) ...[
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: theme.colorScheme.surfaceContainerHighest.withOpacity(0.3),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(
                  color: theme.colorScheme.outline.withOpacity(0.3),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(
                        Icons.info_outline,
                        size: 16,
                        color: theme.colorScheme.secondary,
                      ),
                      const SizedBox(width: 6),
                      Text(
                        'Note',
                        style: theme.textTheme.labelLarge?.copyWith(
                          fontWeight: FontWeight.w600,
                          color: theme.colorScheme.secondary,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  ...notes.map((note) => Padding(
                        padding: const EdgeInsets.only(bottom: 4.0),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('• ', style: theme.textTheme.bodySmall),
                            Expanded(
                              child: Text(note, style: theme.textTheme.bodySmall),
                            ),
                          ],
                        ),
                      )),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildTipsList(BuildContext context, List<TipItem> tips) {
    return Column(
      children: tips.map((tip) => _buildTipCard(context, tip)).toList(),
    );
  }

  Widget _buildTipCard(BuildContext context, TipItem tip) {
    final theme = Theme.of(context);
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: ListTile(
        leading: CircleAvatar(
          backgroundColor: theme.colorScheme.secondaryContainer,
          child: Icon(tip.icon, color: theme.colorScheme.onSecondaryContainer),
        ),
        title: Text(
          tip.title,
          style: theme.textTheme.titleSmall?.copyWith(
            fontWeight: FontWeight.w600,
          ),
        ),
        subtitle: Text(tip.description),
      ),
    );
  }

  Widget _buildTroubleshootingItem(
    BuildContext context,
    String problem,
    List<String> solutions,
  ) {
    final theme = Theme.of(context);
    return ExpansionTile(
      leading: Icon(Icons.error_outline, color: theme.colorScheme.error),
      title: Text(
        problem,
        style: theme.textTheme.titleSmall?.copyWith(
          fontWeight: FontWeight.w600,
        ),
      ),
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 8.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: solutions
                .map((solution) => Padding(
                      padding: const EdgeInsets.only(bottom: 8.0),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Icon(
                            Icons.check_circle_outline,
                            size: 16,
                            color: theme.colorScheme.primary,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              solution,
                              style: theme.textTheme.bodyMedium,
                            ),
                          ),
                        ],
                      ),
                    ))
                .toList(),
          ),
        ),
      ],
    );
  }

  Widget _buildInfoCard(BuildContext context, String title, String content) {
    final theme = Theme.of(context);
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      color: theme.colorScheme.primaryContainer.withOpacity(0.3),
      child: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              title,
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w600,
                color: theme.colorScheme.primary,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              content,
              style: theme.textTheme.bodyMedium,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildContactInfo(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      children: [
        _buildInfoCard(
          context,
          'Need Help?',
          'For questions, bug reports, or feature requests, please contact the development team or visit the project repository.',
        ),
        const SizedBox(height: 12),
        OutlinedButton.icon(
          onPressed: () async {
            final uri = Uri.parse('https://github.com/ArchaeoSight');
            if (await canLaunchUrl(uri)) {
              await launchUrl(uri, mode: LaunchMode.externalApplication);
            }
          },
          icon: const Icon(Icons.open_in_new),
          label: const Text('Visit GitHub Repository'),
        ),
      ],
    );
  }
}

class TipItem {
  final String title;
  final String description;
  final IconData icon;

  TipItem(this.title, this.description, this.icon);
}
