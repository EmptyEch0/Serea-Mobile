/// Settings screen — language, storage, theme, about, privacy.
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:hive_ce_flutter/hive_flutter.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:go_router/go_router.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/constants/app_constants.dart';
import '../../../core/config/providers.dart';
import '../../../core/routing/app_router.dart';
import '../../../core/utils/file_utils.dart';
import '../../../core/utils/responsive_utils.dart';
import '../../backup/backup_actions.dart';
import '../../lock/app_lock.dart';

/// Settings state providers.
final storageUsageProvider = FutureProvider<int>((ref) async {
  final fileService = ref.watch(fileServiceProvider);
  return fileService.calculateStorageUsage();
});

final storageDirProvider = FutureProvider<String>((ref) async {
  final fileService = ref.watch(fileServiceProvider);
  return fileService.getStoragePath();
});

final documentCountSettingsProvider = FutureProvider<int>((ref) async {
  final repo = ref.watch(documentRepositoryProvider);
  return repo.count();
});

class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final padding = getPagePadding(context);
    final storageUsage = ref.watch(storageUsageProvider);
    final storageDir = ref.watch(storageDirProvider);
    final docCount = ref.watch(documentCountSettingsProvider);

    return Scaffold(
      body: SafeArea(
        child: ListView(
          padding: EdgeInsets.fromLTRB(padding, 24, padding, 100),
          children: [
            // ── Header ─────────────────────────────────────────
            Text(
              'Settings',
              style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
            ),
            const SizedBox(height: 4),
            Text(
              'Manage your preferences',
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: AppColors.textTertiary,
                  ),
            ),
            const SizedBox(height: 32),

            // ── Storage Section ────────────────────────────────
            _SectionTitle(title: 'Storage'),
            const SizedBox(height: 12),
            _SettingsCard(
              children: [
                _SettingsRow(
                  icon: Icons.storage_outlined,
                  title: 'Storage Used',
                  subtitle: storageUsage.whenOrNull(
                    data: (bytes) => FileUtils.formatFileSize(bytes),
                  ),
                ),
                const _SettingsDivider(),
                _SettingsRow(
                  icon: Icons.folder_outlined,
                  title: 'Storage Location',
                  subtitle: storageDir.whenOrNull(data: (dir) => dir),
                  subtitleMaxLines: 2,
                ),
                const _SettingsDivider(),
                _SettingsRow(
                  icon: Icons.description_outlined,
                  title: 'Total Documents',
                  subtitle: docCount.whenOrNull(
                    data: (count) => '$count document${count != 1 ? 's' : ''}',
                  ),
                ),
                const _SettingsDivider(),
                _SettingsRow(
                  icon: Icons.cached_rounded,
                  title: 'Cache & Performance Control',
                  subtitle: 'Manage local AI caches, previews, and database size',
                  onTap: () {
                    context.push(AppRoutes.cacheDashboard);
                  },
                ),
              ],
            ),

            const SizedBox(height: 28),

            // ── Backup ─────────────────────────────────────────
            _SectionTitle(title: 'Backup'),
            const SizedBox(height: 12),
            _SettingsCard(
              children: [
                _SettingsRow(
                  icon: Icons.backup_outlined,
                  title: 'Back up',
                  subtitle: 'Save everything to one password-protected file',
                  subtitleMaxLines: 2,
                  onTap: () => backUp(context, ref),
                ),
                const _SettingsDivider(),
                _SettingsRow(
                  icon: Icons.restore_rounded,
                  title: 'Restore',
                  subtitle: 'Add back your documents from a backup file',
                  subtitleMaxLines: 2,
                  onTap: () => restoreBackup(context, ref),
                ),
              ],
            ),
            const SizedBox(height: 28),

            // ── Privacy (phone only) ───────────────────────────
            if (Platform.isAndroid) ...[
              _SectionTitle(title: 'Privacy'),
              const SizedBox(height: 12),
              _SettingsCard(
                children: [
                  ValueListenableBuilder(
                    valueListenable: ref
                        .read(hiveServiceProvider)
                        .settingsBox
                        .listenable(keys: [appLockKey]),
                    builder: (context, box, _) => _SettingsRow(
                      icon: Icons.fingerprint,
                      title: 'Fingerprint lock',
                      subtitle: 'Ask for fingerprint when opening Serea',
                      trailing: Switch(
                        value: box.get(appLockKey, defaultValue: false) == true,
                        onChanged: (on) async {
                          // Confirm it works before turning it on, so you
                          // can't lock yourself out.
                          if (!on || await authenticateOwner()) {
                            await box.put(appLockKey, on);
                          }
                        },
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 28),
            ],

            // ── Appearance Section ─────────────────────────────
            _SectionTitle(title: 'Appearance'),
            const SizedBox(height: 12),
            _SettingsCard(
              children: [
                _SettingsRow(
                  icon: Icons.palette_outlined,
                  title: 'Theme',
                  subtitle: 'Light',
                  trailing: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.surface,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      'Coming Soon',
                      style:
                          Theme.of(context).textTheme.labelSmall?.copyWith(
                                color: AppColors.textTertiary,
                              ),
                    ),
                  ),
                ),
                const _SettingsDivider(),
                _SettingsRow(
                  icon: Icons.language_outlined,
                  title: 'Language',
                  subtitle: 'English',
                  trailing: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.surface,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      'Coming Soon',
                      style:
                          Theme.of(context).textTheme.labelSmall?.copyWith(
                                color: AppColors.textTertiary,
                              ),
                    ),
                  ),
                ),
              ],
            ),

            const SizedBox(height: 28),

            // ── About Section ──────────────────────────────────
            _SectionTitle(title: 'About'),
            const SizedBox(height: 12),
            _SettingsCard(
              children: [
                _SettingsRow(
                  icon: Icons.info_outline_rounded,
                  title: AppConstants.appName,
                  subtitle:
                      'Version ${AppConstants.appVersion} • ${AppConstants.appDescription}',
                ),
                const _SettingsDivider(),
                const _SettingsRow(
                  icon: Icons.code_rounded,
                  title: 'Developed by Likhith',
                ),
                const _SettingsDivider(),
                _SettingsRow(
                  icon: Icons.shield_outlined,
                  title: 'Privacy Policy',
                  subtitle: 'Your data stays on your device',
                  onTap: () {
                    // Phase 2: link to privacy policy URL
                  },
                ),
                const _SettingsDivider(),
                _SettingsRow(
                  icon: Icons.description_outlined,
                  title: 'Licenses',
                  onTap: () => showLicensePage(
                    context: context,
                    applicationName: AppConstants.appName,
                    applicationVersion: AppConstants.appVersion,
                  ),
                ),
              ],
            ),

            const SizedBox(height: 28),

            // ── AI Features Teaser ─────────────────────────────
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: AppColors.surface,
                borderRadius:
                    BorderRadius.circular(AppConstants.radiusLG),
                border: Border.all(
                  color: AppColors.divider.withValues(alpha: 0.5),
                  width: 0.5,
                ),
              ),
              child: Row(
                children: [
                  Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      color: AppColors.accent.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: const Icon(
                      Icons.auto_awesome_outlined,
                      color: AppColors.accent,
                      size: 22,
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'AI Features Coming Soon',
                          style: Theme.of(context)
                              .textTheme
                              .titleSmall
                              ?.copyWith(fontWeight: FontWeight.w600),
                        ),
                        Text(
                          'OCR, Smart Search, AI Summaries, and more',
                          style: Theme.of(context)
                              .textTheme
                              .bodySmall
                              ?.copyWith(color: AppColors.textTertiary),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ── Private Widgets ─────────────────────────────────────────────────

class _SectionTitle extends StatelessWidget {
  const _SectionTitle({required this.title});
  final String title;

  @override
  Widget build(BuildContext context) {
    return Text(
      title.toUpperCase(),
      style: Theme.of(context).textTheme.labelSmall?.copyWith(
            color: AppColors.textTertiary,
            fontWeight: FontWeight.w600,
            letterSpacing: 1.2,
          ),
    );
  }
}

class _SettingsCard extends StatelessWidget {
  const _SettingsCard({required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: AppColors.card,
        borderRadius: BorderRadius.circular(AppConstants.radiusMD),
        border: Border.all(
          color: AppColors.divider.withValues(alpha: 0.5),
          width: 0.5,
        ),
      ),
      child: Column(children: children),
    );
  }
}

class _SettingsRow extends StatelessWidget {
  const _SettingsRow({
    required this.icon,
    required this.title,
    this.subtitle,
    this.trailing,
    this.onTap,
    this.subtitleMaxLines = 1,
  });

  final IconData icon;
  final String title;
  final String? subtitle;
  final Widget? trailing;
  final VoidCallback? onTap;
  final int subtitleMaxLines;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(AppConstants.radiusMD),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        child: Row(
          children: [
            Icon(icon, size: 22, color: AppColors.iconSecondary),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                          fontWeight: FontWeight.w500,
                        ),
                  ),
                  if (subtitle != null)
                    Text(
                      subtitle!,
                      style:
                          Theme.of(context).textTheme.bodySmall?.copyWith(
                                color: AppColors.textTertiary,
                              ),
                      maxLines: subtitleMaxLines,
                      overflow: TextOverflow.ellipsis,
                    ),
                ],
              ),
            ),
            if (trailing != null) trailing!,
            if (onTap != null && trailing == null)
              const Icon(
                Icons.chevron_right_rounded,
                size: 20,
                color: AppColors.iconSecondary,
              ),
          ],
        ),
      ),
    );
  }
}

class _SettingsDivider extends StatelessWidget {
  const _SettingsDivider();

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Divider(
        color: AppColors.divider.withValues(alpha: 0.5),
        height: 0.5,
      ),
    );
  }
}
