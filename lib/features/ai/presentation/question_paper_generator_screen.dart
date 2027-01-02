import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:file_picker/file_picker.dart';
import 'package:share_plus/share_plus.dart';
import 'package:uuid/uuid.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/config/providers.dart';
import '../../../core/utils/responsive_utils.dart';
import '../../../core/services/local_llm_service.dart';
import '../../../core/utils/fit_text.dart';
import '../../../shared/widgets/ai_activity.dart';
import '../domain/models/question_paper.dart';
import '../data/question_paper_parser.dart';
import '../data/services/question_paper_pdf_exporter.dart';
import '../data/services/question_paper_docx_exporter.dart';

class QuestionPaperGeneratorScreen extends ConsumerStatefulWidget {
  const QuestionPaperGeneratorScreen({super.key, this.initialDocumentId});

  /// A library document to use as the syllabus right away ("Make questions").
  final String? initialDocumentId;

  @override
  ConsumerState<QuestionPaperGeneratorScreen> createState() =>
      _QuestionPaperGeneratorScreenState();
}

class _QuestionPaperGeneratorScreenState
    extends ConsumerState<QuestionPaperGeneratorScreen> {
  final TextEditingController _promptController = TextEditingController();
  final ScrollController _scrollController = ScrollController();

  String _syllabusFileName = '';
  String _syllabusText = '';
  bool _isExtractingSyllabus = false;

  final List<QpChatMessage> _messages = [];
  bool _isGenerating = false;
  bool _showAnswerKey = true;

  @override
  void initState() {
    super.initState();
    // Initial welcome message
    _messages.add(
      QpChatMessage(
        id: const Uuid().v4(),
        text:
            'Welcome to the AI Question Paper Generator! 📄✨\n\n'
            '1. Upload your syllabus document (PDF, DOCX, or TXT).\n'
            '2. Ask me to generate questions (e.g., "10 5-mark questions", "20 MCQs", or "Full Exam Paper").\n'
            '3. Export your paper directly to PDF or Word (.docx) format.',
        isUser: false,
      ),
    );
    final id = widget.initialDocumentId;
    if (id != null) {
      WidgetsBinding.instance
          .addPostFrameCallback((_) => _loadDocumentAsSyllabus(id));
    }
  }

  @override
  void dispose() {
    _promptController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  Future<void> _pickSyllabusFile() async {
    try {
      final result = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['pdf', 'docx', 'txt'],
      );

      if (result == null || result.files.single.path == null) return;

      final filePath = result.files.single.path!;
      final fileName = result.files.single.name;
      final fileExtension = result.files.single.extension ?? fileName.split('.').last;
      await _loadSyllabus(filePath, fileExtension, fileName);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Failed to read syllabus file: $e'),
          backgroundColor: AppColors.error,
        ),
      );
    }
  }

  Future<void> _loadDocumentAsSyllabus(String id) async {
    final doc = await ref.read(documentRepositoryProvider).getById(id);
    if (doc == null || !mounted) return;
    await _loadSyllabus(doc.path, doc.extension, '${doc.name}${doc.extension}');
  }

  Future<void> _loadSyllabus(
      String filePath, String fileExtension, String fileName) async {
    try {
      setState(() {
        _isExtractingSyllabus = true;
        _syllabusFileName = fileName;
      });

      final extractor = ref.read(textExtractionServiceProvider);
      final extractionResult = await extractor.extractText(filePath, fileExtension);
      final text = extractionResult.fullText;

      if (!mounted) return;
      if (extractionResult.isEmpty || extractionResult.pages.isEmpty) {
        setState(() => _syllabusFileName = '');
        throw const AiException('there is no text to read in it.');
      }

      setState(() {
        _syllabusText = text;
        _isExtractingSyllabus = false;
      });

      _messages.add(
        QpChatMessage(
          id: const Uuid().v4(),
          text:
              '✅ Successfully read syllabus file: "$fileName" (${text.split(RegExp(r'\s+')).length} words extracted).\n\n'
              'You can now tap any quick prompt chip below or type your request, such as "Generate 10 5-mark questions from this syllabus".',
          isUser: false,
        ),
      );

      _scrollToBottom();
    } catch (e) {
      if (!mounted) return;

      setState(() {
        _isExtractingSyllabus = false;
      });

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Failed to read syllabus file: $e'),
          backgroundColor: AppColors.error,
        ),
      );
    }
  }

  /// Solves an uploaded Question Paper PDF/DOCX and generates step-by-step model answers for all questions.
  Future<void> _pickAndSolveQuestionPaper() async {
    try {
      final result = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['pdf', 'docx', 'txt'],
      );

      if (result == null || result.files.single.path == null) return;

      final filePath = result.files.single.path!;
      final fileName = result.files.single.name;
      final fileExtension = result.files.single.extension ?? fileName.split('.').last;
      await _solveQuestionPaper(filePath, fileName, fileExtension);
    } catch (e) {
      _showProblem(e, null);
    }
  }

  Future<void> _solveQuestionPaper(
      String filePath, String fileName, String fileExtension) async {
    final botMsgId = const Uuid().v4();
    try {
      setState(() {
        _isGenerating = true;
        _messages.add(
          QpChatMessage(
            id: botMsgId,
            text: 'Extracting questions from "$fileName" and generating detailed answers...',
            isUser: false,
            isGenerating: true,
          ),
        );
      });
      _scrollToBottom();

      final extractor = ref.read(textExtractionServiceProvider);
      final extractionResult = await extractor.extractText(filePath, fileExtension);
      final text = extractionResult.fullText;

      if (extractionResult.isEmpty || extractionResult.pages.isEmpty) {
        throw const AiException('There is no text to read in this question paper.');
      }

      final paper = await _generateSolutionsFromPaperText(fileName, text);

      if (!mounted) return;

      setState(() {
        _messages.removeLast();
        _messages.add(
          QpChatMessage(
            id: botMsgId,
            text: '✅ Successfully solved Question Paper "$fileName"! Here are the comprehensive step-by-step model answers and solution key:'
                '${text.length > documentBudget(ref.read(llmServiceProvider)) ? '\n\nThis paper is long, so some questions may be missing.' : ''}',
            isUser: false,
            paper: paper,
          ),
        );
        _isGenerating = false;
      });
      _scrollToBottom();
    } catch (e) {
      _showProblem(
          e, () => _solveQuestionPaper(filePath, fileName, fileExtension));
    }
  }

  /// Says that it failed. A paper is only ever shown if the AI wrote it.
  void _showProblem(Object error, VoidCallback? retry) {
    if (!mounted) return;
    setState(() {
      _messages.removeWhere((m) => m.isGenerating);
      _messages.add(
        QpChatMessage(
          id: const Uuid().v4(),
          text: error is AiException
              ? error.message
              : 'Something went wrong. Please try again.',
          isUser: false,
          retry: retry == null
              ? null
              : () {
                  if (_isGenerating) return;
                  setState(() => _messages.removeWhere((m) => m.retry != null));
                  retry();
                },
        ),
      );
      _isGenerating = false;
    });
    _scrollToBottom();
  }

  Future<QuestionPaper> _askForPaper(String prompt, String request) async {
    final answer = await generateOrThrow(ref.read(llmServiceProvider), prompt,
        onText: (_) => mounted);
    final paper = parseQuestionPaper(answer,
        request: request, syllabusName: _syllabusFileName);
    if (paper == null) {
      throw const AiException(
          "The AI didn't write any questions. Please try again.");
    }
    return paper;
  }

  Future<QuestionPaper> _generateSolutionsFromPaperText(String fileName, String paperContent) {
    final prompt = '''
You are an expert academic professor and top-ranking examination solver.
The user uploaded a Question Paper file ($fileName).
Analyze the question paper text below and generate comprehensive, high-scoring, step-by-step solutions for ALL questions (including 2-mark, 5-mark, and 10-mark questions).

QUESTION PAPER CONTENT:
---
${excerptsFor(paperContent, '', documentBudget(ref.read(llmServiceProvider)))}
---

Format the response clearly with titles and sections:
TITLE: Solved Paper - ${fileName.split('.').first}
TOTAL MARKS: 100

SECTION A: Solved Questions & Model Answers
Q1. [Question Text] [Marks]
ANSWER KEY: [Comprehensive model answer with introduction, key points, step-by-step breakdown, and conclusion]
''';

    return _askForPaper(prompt, 'Solved Question Paper $fileName');
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollController.hasClients) {
        _scrollController.animateTo(
          _scrollController.position.maxScrollExtent,
          duration: const Duration(milliseconds: 300),
          curve: Curves.easeOut,
        );
      }
    });
  }

  Future<void> _handleSendMessage([String? overrideText]) async {
    final text = (overrideText ?? _promptController.text).trim();
    if (text.isEmpty || _isGenerating) return;

    _promptController.clear();
    setState(() {
      _messages.add(
        QpChatMessage(
          id: const Uuid().v4(),
          text: text,
          isUser: true,
        ),
      );
    });
    await _answerRequest(text);
  }

  Future<void> _answerRequest(String text) async {
    final botMessageId = const Uuid().v4();
    setState(() {
      _isGenerating = true;
      _messages.add(
        QpChatMessage(
          id: botMessageId,
          text: 'Generating Question Paper based on syllabus...',
          isUser: false,
          isGenerating: true,
        ),
      );
    });

    _scrollToBottom();

    try {
      final paper = await _generateQuestionPaper(text);

      if (!mounted) return;

      setState(() {
        _messages.removeLast(); // Remove loading message
        _messages.add(
          QpChatMessage(
            id: botMessageId,
            text: 'Here is your generated question paper based on the request: "$text"',
            isUser: false,
            paper: paper,
          ),
        );
        _isGenerating = false;
      });
      _scrollToBottom();
    } catch (e) {
      _showProblem(e, () => _answerRequest(text));
    }
  }

  Future<QuestionPaper> _generateQuestionPaper(String userPrompt) {
    final budget = documentBudget(ref.read(llmServiceProvider));

    final syllabusContext = _syllabusText.isNotEmpty
        ? excerptsFor(_syllabusText, userPrompt, budget)
        : 'No syllabus was given. Use only the topics named in the request.';

    final systemPrompt = '''
You are an expert academic examination paper creator.
Generate a structured question paper based on the following request and syllabus context.

Request: $userPrompt
Syllabus Context:
$syllabusContext

Return the output in clear structured sections:
TITLE: [Subject & Paper Title]
TIME: [Time allowed e.g. 3 Hours]
TOTAL MARKS: [Total marks e.g. 100]

SECTION A: [Section Title]
[Instruction e.g. Answer all questions]
Q1. [Question text] [5 Marks]
Q2. [Question text] [5 Marks]

SECTION B: [Section Title]
Q3. [Question text] [10 Marks]
Q4. [Question text] [10 Marks]

ANSWER KEY:
Q1. [Model answer / key points]
Q2. [Model answer / key points]
''';

    return _askForPaper(systemPrompt, userPrompt);
  }

  Future<void> _exportPdf(QuestionPaper paper) async {
    try {
      await QuestionPaperPdfExporter.printOrSharePdf(paper);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Failed to export PDF: $e'),
          backgroundColor: AppColors.error,
        ),
      );
    }
  }

  Future<void> _exportDocx(QuestionPaper paper) async {
    try {
      final docxExporter =
          QuestionPaperDocxExporter(ref.read(docxGeneratorServiceProvider));
      final file = await docxExporter.generateDocx(paper);

      await Share.shareXFiles(
        [XFile(file.path)],
        text: 'Generated Question Paper (${paper.subjectName})',
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Failed to export DOCX: $e'),
          backgroundColor: AppColors.error,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final padding = getPagePadding(context);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Question Paper Assistant'),
        actions: [
          IconButton(
            icon: const Icon(Icons.upload_file_rounded),
            tooltip: 'Upload Syllabus',
            onPressed: _pickSyllabusFile,
          ),
          IconButton(
            icon: const Icon(Icons.fact_check_outlined),
            tooltip: 'Upload & Solve Question Paper',
            onPressed: _pickAndSolveQuestionPaper,
          ),
          IconButton(
            icon: Icon(
              _showAnswerKey ? Icons.visibility : Icons.visibility_off,
            ),
            tooltip: _showAnswerKey ? 'Hide Answer Key' : 'Show Answer Key',
            onPressed: () {
              setState(() {
                _showAnswerKey = !_showAnswerKey;
              });
            },
          ),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            // ── Syllabus Header Bar ──
            _buildSyllabusHeaderBar(context),

            // ── Messages List ──
            Expanded(
              child: ListView.builder(
                controller: _scrollController,
                padding: EdgeInsets.symmetric(
                  horizontal: padding,
                  vertical: 16,
                ),
                itemCount: _messages.length,
                itemBuilder: (context, index) {
                  final msg = _messages[index];
                  return _buildChatMessageCard(context, msg);
                },
              ),
            ),

            // ── Prompt Suggestions Bar ──
            _buildQuickPromptChips(),

            // ── Input Field Bar ──
            _buildInputBar(context),
          ],
        ),
      ),
    );
  }

  Widget _buildSyllabusHeaderBar(BuildContext context) {
    return Container(
      width: double.infinity,
      color: AppColors.surface,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: AppColors.accent.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(8),
            ),
            child: const Icon(
              Icons.menu_book_rounded,
              color: AppColors.accent,
              size: 20,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  _syllabusFileName.isNotEmpty
                      ? _syllabusFileName
                      : 'No Syllabus Uploaded Yet',
                  style: Theme.of(context).textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                Text(
                  _syllabusText.isNotEmpty
                      ? 'Extracted ${_syllabusText.split(RegExp(r'\s+')).length} words • Syllabus Active'
                      : 'Upload a syllabus PDF/DOCX to generate target exam papers',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: AppColors.textSecondary,
                        fontSize: 11,
                      ),
                ),
              ],
            ),
          ),
          if (_isExtractingSyllabus)
            const SizedBox(
              width: 20,
              height: 20,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
          else
            OutlinedButton.icon(
              onPressed: _pickSyllabusFile,
              icon: const Icon(Icons.file_upload_outlined, size: 16),
              label: Text(_syllabusFileName.isEmpty ? 'Upload' : 'Change'),
              style: OutlinedButton.styleFrom(
                visualDensity: VisualDensity.compact,
                textStyle: const TextStyle(fontSize: 12),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildQuickPromptChips() {
    final prompts = [
      '🎓 10 5-Mark Questions',
      '📝 5 10-Mark Questions',
      '🎯 20 MCQs (1 Mark each)',
      '📄 Standard Exam (Sec A, B & C)',
      '🔬 Unit 1 & 2 Focus',
    ];

    return Container(
      height: 44,
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: ListView.separated(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        scrollDirection: Axis.horizontal,
        itemCount: prompts.length,
        separatorBuilder: (_, __) => const SizedBox(width: 8),
        itemBuilder: (context, index) {
          final prompt = prompts[index];
          return ActionChip(
            label: Text(
              prompt,
              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w500),
            ),
            backgroundColor: AppColors.card,
            side: BorderSide(
              color: AppColors.accent.withValues(alpha: 0.3),
              width: 0.8,
            ),
            onPressed: () => _handleSendMessage(prompt.substring(3)),
          );
        },
      ),
    );
  }

  Widget _buildChatMessageCard(BuildContext context, QpChatMessage msg) {
    if (msg.isUser) {
      return Align(
        alignment: Alignment.centerRight,
        child: Container(
          margin: const EdgeInsets.only(left: 48, bottom: 12),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          decoration: const BoxDecoration(
            color: AppColors.accent,
            borderRadius: BorderRadius.only(
              topLeft: Radius.circular(16),
              topRight: Radius.circular(16),
              bottomLeft: Radius.circular(16),
            ),
          ),
          child: Text(
            msg.text,
            style: const TextStyle(color: Colors.white, fontSize: 14),
          ),
        ),
      );
    }

    return Align(
      alignment: Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.only(right: 32, bottom: 16),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: AppColors.card,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: AppColors.divider.withValues(alpha: 0.5),
            width: 0.5,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(
                  Icons.auto_awesome,
                  size: 18,
                  color: AppColors.accent,
                ),
                const SizedBox(width: 8),
                Text(
                  'Question Paper Assistant',
                  style: Theme.of(context).textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.bold,
                        color: AppColors.accent,
                      ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            if (msg.isGenerating)
              AiActivity(label: msg.text)
            else
              Text(
                msg.text,
                style: const TextStyle(fontSize: 13.5, height: 1.4),
              ),
            if (msg.retry != null) ...[
              const SizedBox(height: 12),
              FilledButton.icon(
                onPressed: msg.retry,
                icon: const Icon(Icons.refresh_rounded, size: 18),
                label: const Text('Try again'),
              ),
            ],
            if (msg.paper != null) ...[
              const SizedBox(height: 16),
              _buildPaperPreviewCard(context, msg.paper!),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildPaperPreviewCard(BuildContext context, QuestionPaper paper) {
    return Container(
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.divider),
      ),
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Paper Title & Metadata
          Center(
            child: Column(
              children: [
                Text(
                  paper.institutionName,
                  style: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                    letterSpacing: 1,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  paper.title,
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.bold,
                    color: AppColors.accent,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  'Subject: ${paper.subjectName} | Max Marks: ${paper.totalMarks} | Time: ${paper.duration}',
                  style: const TextStyle(
                    fontSize: 11,
                    color: AppColors.textSecondary,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ),
          ),
          const Divider(height: 24),

          // Questions List
          ...paper.sections.map((section) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Center(
                    child: Text(
                      section.title,
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                        color: AppColors.accent,
                      ),
                    ),
                  ),
                ),
                if (section.instruction != null)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Center(
                      child: Text(
                        '(${section.instruction})',
                        style: const TextStyle(
                          fontSize: 10.5,
                          fontStyle: FontStyle.italic,
                          color: AppColors.textTertiary,
                        ),
                      ),
                    ),
                  ),
                ...section.items.map((q) {
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Q${q.number}. ',
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                q.text,
                                style: const TextStyle(fontSize: 12),
                              ),
                              if (q.options != null && q.options!.isNotEmpty)
                                ...q.options!.asMap().entries.map((opt) {
                                  final letter = String.fromCharCode(65 + opt.key);
                                  return Padding(
                                    padding: const EdgeInsets.only(
                                      left: 8,
                                      top: 2,
                                    ),
                                    child: Text(
                                      '($letter) ${opt.value}',
                                      style: const TextStyle(
                                        fontSize: 11,
                                        color: AppColors.textSecondary,
                                      ),
                                    ),
                                  );
                                }),
                              if (_showAnswerKey &&
                                  q.answerKey != null &&
                                  q.answerKey!.isNotEmpty)
                                Container(
                                  margin: const EdgeInsets.only(top: 6),
                                  padding: const EdgeInsets.all(6),
                                  decoration: BoxDecoration(
                                    color: AppColors.accent.withValues(alpha: 0.05),
                                    borderRadius: BorderRadius.circular(4),
                                  ),
                                  child: Text(
                                    'Answer Key: ${q.answerKey}',
                                    style: const TextStyle(
                                      fontSize: 10.5,
                                      color: AppColors.accent,
                                      fontStyle: FontStyle.italic,
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: AppColors.card,
                            borderRadius: BorderRadius.circular(4),
                            border: Border.all(color: AppColors.divider),
                          ),
                          child: Text(
                            '[${q.marks}M]',
                            style: const TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                      ],
                    ),
                  );
                }),
              ],
            );
          }),

          const SizedBox(height: 16),
          const Divider(),

          // Export Buttons
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              OutlinedButton.icon(
                onPressed: () => _exportDocx(paper),
                icon: const Icon(
                  Icons.description_outlined,
                  size: 16,
                  color: AppColors.docxColor,
                ),
                label: const Text('Export Word (.docx)'),
                style: OutlinedButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                ),
              ),
              const SizedBox(width: 10),
              ElevatedButton.icon(
                onPressed: () => _exportPdf(paper),
                icon: const Icon(Icons.picture_as_pdf_rounded, size: 16),
                label: const Text('Export PDF'),
                style: ElevatedButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildInputBar(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
      color: AppColors.surface,
      child: Row(
        children: [
          Expanded(
            child: TextField(
              controller: _promptController,
              decoration: InputDecoration(
                hintText: _syllabusFileName.isNotEmpty
                    ? 'Ask to generate questions (e.g. 10 5-mark questions)...'
                    : 'Upload syllabus or ask for question paper...',
                hintStyle: const TextStyle(fontSize: 13),
                filled: true,
                fillColor: AppColors.card,
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 12,
                ),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(24),
                  borderSide: BorderSide.none,
                ),
              ),
              onSubmitted: (_) => _handleSendMessage(),
            ),
          ),
          const SizedBox(width: 8),
          IconButton.filled(
            onPressed: _isGenerating ? null : () => _handleSendMessage(),
            icon: _isGenerating
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white,
                    ),
                  )
                : const Icon(Icons.send_rounded),
          ),
        ],
      ),
    );
  }
}
