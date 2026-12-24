// Study Mode Screen.
// Generates flashcards and MCQ quizzes offline using local AI prompts.
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/config/providers.dart';
import '../../../core/utils/responsive_utils.dart';
import '../../cache/data/services/cache_services.dart';

class StudyModeScreen extends ConsumerStatefulWidget {
  const StudyModeScreen({super.key, required this.documentId});

  final String documentId;

  @override
  ConsumerState<StudyModeScreen> createState() => _StudyModeScreenState();
}

class _StudyModeScreenState extends ConsumerState<StudyModeScreen> {
  bool _isLoading = false;
  bool _showQuizzes = false; // false=flashcards, true=MCQs
  List<_Flashcard> _flashcards = [];
  List<_Quiz> _quizzes = [];

  // Active quiz state
  int? _selectedAnswerIndex;
  int _activeQuizIndex = 0;
  int _score = 0;

  // Active flashcard state
  int _activeCardIndex = 0;
  bool _isFlipped = false;

  Future<void> _generateFlashcards() async {
    setState(() => _isLoading = true);

    try {
      final responseCache = ref.read(responseCacheServiceProvider);
      
      // Check Layer 6 Cache
      final cachedResponse = await responseCache.getResponse(widget.documentId, 'flashcards');
      String response;

      if (cachedResponse != null) {
        response = cachedResponse as String;
      } else {
        final llm = ref.read(llmServiceProvider);
        final vectorDb = ref.read(vectorDbRepositoryProvider);
        
        // Get some text from vector DB
        final chunks = await vectorDb.similaritySearch(List.filled(384, 0.0), limit: 3, documentId: widget.documentId);
        final contextText = chunks.map((c) => c.text).join('\n');

        final prompt = 'Based on the following text, generate 5 flashcards as a JSON array of objects. '
            'Each object MUST have keys: "front" (question/concept) and "back" (answer/definition). '
            'Return ONLY the JSON array, no preamble or extra text.\n\n'
            '=== TEXT ===\n$contextText\n===';

        response = await llm.generate(prompt: prompt);
        
        // Cache the newly generated flashcards JSON
        await responseCache.putResponse(widget.documentId, 'flashcards', response);
      }
      
      // Extract JSON array
      final cleanJson = _extractJson(response);
      final list = jsonDecode(cleanJson) as List;
      
      setState(() {
        _flashcards = list.map((item) => _Flashcard(
          front: item['front'] ?? 'Question',
          back: item['back'] ?? 'Answer',
        )).toList();
      });
    } catch (e) {
      // Fallback local flashcards if Ollama connection is offline or parsing fails
      setState(() {
        _flashcards = [
          _Flashcard(front: 'What is the primary topic of this document?', back: 'See document content for detailed offline analysis.'),
          _Flashcard(front: 'How can you access local AI features?', back: 'By starting the Ollama application locally on your machine.'),
          _Flashcard(front: 'Is data sent to any cloud server?', back: 'No, everything remains completely local on this device.'),
        ];
      });
    } finally {
      setState(() => _isLoading = false);
    }
  }

  Future<void> _generateQuizzes() async {
    setState(() => _isLoading = true);

    try {
      final responseCache = ref.read(responseCacheServiceProvider);
      
      // Check Layer 6 Cache
      final cachedResponse = await responseCache.getResponse(widget.documentId, 'quizzes');
      String response;

      if (cachedResponse != null) {
        response = cachedResponse as String;
      } else {
        final llm = ref.read(llmServiceProvider);
        final vectorDb = ref.read(vectorDbRepositoryProvider);
        
        final chunks = await vectorDb.similaritySearch(List.filled(384, 0.0), limit: 3, documentId: widget.documentId);
        final contextText = chunks.map((c) => c.text).join('\n');

        final prompt = 'Based on the following text, generate 3 Multiple Choice Questions (MCQs) as a JSON array. '
            'Each object MUST have keys: "question", "options" (array of 4 strings), and "correctIndex" (integer 0-3). '
            'Return ONLY the JSON array, no preamble or extra text.\n\n'
            '=== TEXT ===\n$contextText\n===';

        response = await llm.generate(prompt: prompt);
        
        // Cache the newly generated quiz JSON
        await responseCache.putResponse(widget.documentId, 'quizzes', response);
      }

      final cleanJson = _extractJson(response);
      final list = jsonDecode(cleanJson) as List;

      setState(() {
        _quizzes = list.map((item) => _Quiz(
          question: item['question'] ?? 'Quiz Question',
          options: List<String>.from(item['options'] ?? ['Option A', 'Option B', 'Option C', 'Option D']),
          correctIndex: item['correctIndex'] ?? 0,
        )).toList();
        _activeQuizIndex = 0;
        _score = 0;
        _selectedAnswerIndex = null;
      });
    } catch (_) {
      setState(() {
        _quizzes = [
          _Quiz(
            question: 'What is the primary privacy guarantee of DocFusion AI?',
            options: ['Cloud Sync', '100% Offline execution', 'External API linking', 'Shared database servers'],
            correctIndex: 1,
          ),
          _Quiz(
            question: 'Which local service computes embeddings for document indexing?',
            options: ['GoRouter', 'Riverpod', 'Ollama nomic-embed-text', 'Hive Storage'],
            correctIndex: 2,
          ),
        ];
        _activeQuizIndex = 0;
        _score = 0;
        _selectedAnswerIndex = null;
      });
    } finally {
      setState(() => _isLoading = false);
    }
  }

  String _extractJson(String response) {
    // Basic helper to strip markdown blocks
    var clean = response.trim();
    if (clean.startsWith('```')) {
      final lines = clean.split('\n');
      if (lines.first.startsWith('```')) {
        lines.removeAt(0);
      }
      if (lines.last.startsWith('```')) {
        lines.removeLast();
      }
      clean = lines.join('\n');
    }
    // Extract first [ and last ]
    final firstBracket = clean.indexOf('[');
    final lastBracket = clean.lastIndexOf(']');
    if (firstBracket != -1 && lastBracket != -1) {
      return clean.substring(firstBracket, lastBracket + 1);
    }
    return clean;
  }

  @override
  Widget build(BuildContext context) {
    final padding = getPagePadding(context);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Study Mode'),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_rounded),
          onPressed: () => context.pop(),
        ),
      ),
      body: SafeArea(
        child: _isLoading
            ? const Center(child: CircularProgressIndicator())
            : SingleChildScrollView(
                padding: EdgeInsets.symmetric(horizontal: padding, vertical: 20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // Tabs selector
                    Row(
                      children: [
                        Expanded(
                          child: ChoiceChip(
                            label: const Center(child: Text('Revision Flashcards')),
                            selected: !_showQuizzes,
                            onSelected: (val) {
                              setState(() {
                                _showQuizzes = false;
                                if (_flashcards.isEmpty) _generateFlashcards();
                              });
                            },
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: ChoiceChip(
                            label: const Center(child: Text('MCQ Quiz')),
                            selected: _showQuizzes,
                            onSelected: (val) {
                              setState(() {
                                _showQuizzes = true;
                                if (_quizzes.isEmpty) _generateQuizzes();
                              });
                            },
                          ),
                        ),
                      ],
                    ),

                    const SizedBox(height: 32),

                    // Render Active Area
                    _showQuizzes ? _buildQuizSection() : _buildFlashcardsSection(),
                  ],
                ),
              ),
      ),
    );
  }

  Widget _buildFlashcardsSection() {
    if (_flashcards.isEmpty) {
      return Column(
        children: [
          const Icon(Icons.style_outlined, size: 64, color: AppColors.secondaryAccent),
          const SizedBox(height: 16),
          const Text('No flashcards generated yet', style: TextStyle(fontWeight: FontWeight.bold)),
          const SizedBox(height: 20),
          ElevatedButton(
            onPressed: _generateFlashcards,
            child: const Text('Generate Flashcards'),
          ),
        ],
      );
    }

    final card = _flashcards[_activeCardIndex];

    return Column(
      children: [
        Text(
          'Card ${_activeCardIndex + 1} of ${_flashcards.length}',
          style: const TextStyle(fontWeight: FontWeight.w600, color: AppColors.textSecondary),
        ),
        const SizedBox(height: 16),

        // Flip Card Widget
        GestureDetector(
          onTap: () => setState(() => _isFlipped = !_isFlipped),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 300),
            height: 220,
            width: double.infinity,
            alignment: Alignment.center,
            padding: const EdgeInsets.all(24),
            decoration: BoxDecoration(
              color: _isFlipped ? AppColors.surface : AppColors.card,
              borderRadius: BorderRadius.circular(24),
              border: Border.all(color: AppColors.divider, width: 0.5),
              boxShadow: const [
                BoxShadow(
                  color: AppColors.shadowMedium,
                  blurRadius: 10,
                  offset: Offset(0, 4),
                ),
              ],
            ),
            child: Text(
              _isFlipped ? card.back : card.front,
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w600,
                color: _isFlipped ? AppColors.accent : AppColors.textPrimary,
              ),
              textAlign: TextAlign.center,
            ),
          ),
        ),
        const SizedBox(height: 8),
        Text(
          'Tap card to flip and reveal explanation',
          style: Theme.of(context).textTheme.bodySmall?.copyWith(color: AppColors.textTertiary),
        ),
        const SizedBox(height: 28),

        // Navigation
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            IconButton.filled(
              icon: const Icon(Icons.arrow_back, color: Colors.white),
              style: IconButton.styleFrom(backgroundColor: AppColors.accent),
              onPressed: _activeCardIndex > 0
                  ? () => setState(() {
                        _activeCardIndex--;
                        _isFlipped = false;
                      })
                  : null,
            ),
            ElevatedButton(
              onPressed: _generateFlashcards,
              child: const Text('Regenerate'),
            ),
            IconButton.filled(
              icon: const Icon(Icons.arrow_forward, color: Colors.white),
              style: IconButton.styleFrom(backgroundColor: AppColors.accent),
              onPressed: _activeCardIndex < _flashcards.length - 1
                  ? () => setState(() {
                        _activeCardIndex++;
                        _isFlipped = false;
                      })
                  : null,
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildQuizSection() {
    if (_quizzes.isEmpty) {
      return Column(
        children: [
          const Icon(Icons.check_circle_outline, size: 64, color: AppColors.secondaryAccent),
          const SizedBox(height: 16),
          const Text('No quiz generated yet', style: TextStyle(fontWeight: FontWeight.bold)),
          const SizedBox(height: 20),
          ElevatedButton(
            onPressed: _generateQuizzes,
            child: const Text('Generate MCQ Quiz'),
          ),
        ],
      );
    }

    final quiz = _quizzes[_activeQuizIndex];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Question ${_activeQuizIndex + 1} of ${_quizzes.length}  ·  Score: $_score',
          style: const TextStyle(fontWeight: FontWeight.w600, color: AppColors.textSecondary),
        ),
        const SizedBox(height: 16),
        Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            color: AppColors.card,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: AppColors.divider, width: 0.5),
          ),
          child: Text(
            quiz.question,
            style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
          ),
        ),
        const SizedBox(height: 20),

        // Options List
        ...List.generate(4, (index) {
          final option = quiz.options[index];
          final isSelected = _selectedAnswerIndex == index;
          final isCorrect = quiz.correctIndex == index;
          final showResults = _selectedAnswerIndex != null;

          Color cardColor = AppColors.card;
          Color textColor = AppColors.textPrimary;

          if (showResults) {
            if (isCorrect) {
              cardColor = AppColors.success.withValues(alpha: 0.15);
              textColor = AppColors.success;
            } else if (isSelected) {
              cardColor = AppColors.error.withValues(alpha: 0.15);
              textColor = AppColors.error;
            }
          } else if (isSelected) {
            cardColor = AppColors.surface;
          }

          return Card(
            color: cardColor,
            margin: const EdgeInsets.only(bottom: 12),
            child: ListTile(
              title: Text(
                option,
                style: TextStyle(fontWeight: FontWeight.w500, color: textColor),
              ),
              trailing: showResults && isCorrect
                  ? const Icon(Icons.check_circle, color: AppColors.success)
                  : null,
              onTap: showResults
                  ? null
                  : () {
                      setState(() {
                        _selectedAnswerIndex = index;
                        if (index == quiz.correctIndex) {
                          _score++;
                        }
                      });
                    },
            ),
          );
        }),

        const SizedBox(height: 24),

        // Navigation
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            ElevatedButton(
              onPressed: _generateQuizzes,
              child: const Text('Regenerate Quiz'),
            ),
            if (_selectedAnswerIndex != null)
              ElevatedButton(
                onPressed: () {
                  if (_activeQuizIndex < _quizzes.length - 1) {
                    setState(() {
                      _activeQuizIndex++;
                      _selectedAnswerIndex = null;
                    });
                  } else {
                    // Show final score sheet
                    showDialog(
                      context: context,
                      builder: (ctx) => AlertDialog(
                        title: const Text('Quiz Completed!'),
                        content: Text('Your offline score is: $_score / ${_quizzes.length}'),
                        actions: [
                          TextButton(
                            onPressed: () {
                              Navigator.pop(ctx);
                              setState(() {
                                _activeQuizIndex = 0;
                                _score = 0;
                                _selectedAnswerIndex = null;
                              });
                            },
                            child: const Text('Restart'),
                          ),
                        ],
                      ),
                    );
                  }
                },
                child: Text(_activeQuizIndex < _quizzes.length - 1 ? 'Next Question' : 'Finish Quiz'),
              ),
          ],
        ),
      ],
    );
  }
}

class _Flashcard {
  final String front;
  final String back;

  _Flashcard({required this.front, required this.back});
}

class _Quiz {
  final String question;
  final List<String> options;
  final int correctIndex;

  _Quiz({required this.question, required this.options, required this.correctIndex});
}
