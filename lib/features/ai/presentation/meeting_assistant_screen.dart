// Meeting Assistant Screen.
// Extracts action items, decisions, responsibilities, and timelines from documents offline.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../shared/widgets/ai_activity.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/config/providers.dart';
import '../../../core/utils/responsive_utils.dart';
import '../../../core/services/local_llm_service.dart';
import '../../../core/routing/app_router.dart';
import '../../../shared/ai_done.dart';
import '../../../shared/widgets/markdown_text.dart';

class MeetingAssistantScreen extends ConsumerStatefulWidget {
  const MeetingAssistantScreen({super.key, required this.documentId});

  final String documentId;

  @override
  ConsumerState<MeetingAssistantScreen> createState() => _MeetingAssistantScreenState();
}

class _MeetingAssistantScreenState extends ConsumerState<MeetingAssistantScreen> {
  bool _isLoading = false;
  String _minutesText = '';
  String? _problem;

  @override
  void initState() {
    super.initState();
    _extractMeetingMinutes();
  }

  Future<void> _extractMeetingMinutes() async {
    setState(() {
      _isLoading = true;
      _problem = null;
    });
    final router = GoRouter.maybeOf(context);
    final path = AppRoutes.meetingAssistantPath(widget.documentId);
    try {
      final notes = await ref.read(ragServiceProvider).writeAbout(
            widget.documentId,
            cacheKey: 'meeting_notes',
            prompt: (text) =>
                'Write meeting notes from the document below, with these headings: '
                '## Topics, ## Decisions, ## Action Items, ## Responsibilities, ## Deadlines. '
                'Use short bullet points and only facts from the document. '
                'When the document has nothing for a heading, write "Not mentioned".\n\n'
                '=== DOCUMENT ===\n$text\n===',
            isUsable: (answer) => answer.trim().isNotEmpty,
          );
      if (mounted) setState(() => _minutesText = notes);
      notifyAiDone(router, 'Meeting notes ready', path);
    } catch (e) {
      if (mounted) {
        setState(() => _problem =
            e is AiException ? e.message : 'Something went wrong. Please try again.');
      }
      notifyAiDone(router, "Meeting notes couldn't be made", path);
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final padding = getPagePadding(context);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Meeting Assistant'),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_rounded),
          onPressed: () => context.pop(),
        ),
      ),
      body: SafeArea(
        child: _isLoading
            ? const Center(child: AiActivity(label: 'Writing the meeting notes'))
            : _problem != null
            ? Center(child: AiFailed(_problem!, onRetry: _extractMeetingMinutes))
            : SingleChildScrollView(
                padding: EdgeInsets.symmetric(horizontal: padding, vertical: 20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // Overview Minutes Card
                    Container(
                      padding: const EdgeInsets.all(20),
                      decoration: BoxDecoration(
                        color: AppColors.card,
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(color: AppColors.divider, width: 0.5),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              const Icon(Icons.history_edu_outlined, color: AppColors.accent),
                              const SizedBox(width: 10),
                              Text(
                                'Meeting Notes',
                                style: Theme.of(context).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.bold),
                              ),
                            ],
                          ),
                          const SizedBox(height: 12),
                          MarkdownText(_minutesText, dense: true),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
      ),
    );
  }
}
