import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:google_generative_ai/google_generative_ai.dart';
import '../models/task_model.dart';
import '../models/schedule_analysis.dart';

class AiScheduleService extends ChangeNotifier {
  ScheduleAnalysis? _currentAnalysis;
  bool _isLoading = false;
  String? _errorMessage;

  final String _apiKey = 'AIzaSyCF63OpL1U9LYHpJLBXeKCEL9siz1rsbFk';

  ScheduleAnalysis? get currentAnalysis => _currentAnalysis;
  bool get isLoading => _isLoading;
  String? get errorMessage => _errorMessage;

  Future<void> analyzeSchedule(List<TaskModel> tasks) async {
    if (_apiKey.isEmpty || tasks.isEmpty) return;

    _isLoading = true;
    _errorMessage = null;
    notifyListeners();

    try {
      final model = GenerativeModel(
        model: 'gemini-2.5-flash',
        apiKey: _apiKey,
      );

      final taskJson = jsonEncode(tasks.map((t) => t.toJson()).toList());


      final prompt = '''
You are an AI schedule resolver. Your goal is to detect scheduling conflicts and present a clear, user-friendly resolution.

TASKS IN JSON FORMAT: $taskJson

STRICT FORMATTING RULES:

1. PRIORITIZE CLARITY AND ACTIONABILITY
- Always show the FINAL RESOLVED SCHEDULE FIRST in "Recommended Schedule" section
- Do NOT start with explanations or long paragraphs
- Be concise and structured

2. OUTPUT STRUCTURE (use these exact 4 section names):

### Detected Conflicts
- Keep it minimal and factual
- Format:
  ⚠️ Overlap: [time range]
  • Task A: [time]
  • Task B: [time]

### Ranked Tasks
- List tasks by priority (urgency + importance + energy level)
- Format: [Priority #] Task Name (Urgency: X, Importance: Y, Energy: Z)
- Brief explanation of why this ranking

### Recommended Schedule
- List ALL tasks in chronological order (final resolved schedule)
- Format: [start–end] → Task Name (optional: "moved" or "unchanged")
- Highlight any modified tasks with "(moved)"

### Explanation
- Maximum 2-3 sentences
- Explain WHY the decision was made
- Mention key factors (priority, duration, start time, energy)
- No scoring unless necessary

3. DECISION RULES
- If tasks have equal priority, prefer:
  a) Earlier start time
  b) Longer duration
- Resolve conflicts by shifting the lower-priority or more flexible task
- Avoid unnecessary changes

4. TIME FORMATTING
- Always use 12-hour format with AM/PM
- Format: HH:MM AM/PM (e.g., "10:15 AM", "7:30 PM", "12:00 PM")
- Example: "10:15 AM – 11:15 AM" not "10:15–11:15"

5. STYLE RULES
- Use • bullets instead of asterisks
- No long paragraphs
- No redundant explanations
- No decorative language

6. OPTIONAL
- If no conflict exists, simply return in Explanation:
  "No conflicts detected. Schedule is valid."

Your output must be clean, structured, and immediately scannable.
''';

      final content = [Content.text(prompt)];


      final response = await model.generateContent(content);

      if (response.text != null) {
        _currentAnalysis = _parseResponse(response.text!);
      }
    } catch (e) {

      _errorMessage = 'Failed: $e';
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  ScheduleAnalysis _parseResponse(String fullText) {

    String conflicts = "";
    String rankedTasks = "";
    String recommendedSchedule = "";
    String explanation = "";

    final sections = fullText.split('###');
    for (var section in sections) {
      final trimmedSection = section.trim();
      if (trimmedSection.startsWith('Detected Conflicts')) {
        conflicts = _cleanMarkdown(trimmedSection.replaceFirst('Detected Conflicts', '').trim());
      } else if (trimmedSection.startsWith('Ranked Tasks')) {
        rankedTasks = _cleanMarkdown(trimmedSection.replaceFirst('Ranked Tasks', '').trim());
      } else if (trimmedSection.startsWith('Recommended Schedule')) {
        recommendedSchedule = _cleanMarkdown(trimmedSection.replaceFirst('Recommended Schedule', '').trim());
      } else if (trimmedSection.startsWith('Explanation')) {
        explanation = _cleanMarkdown(trimmedSection.replaceFirst('Explanation', '').trim());
      }
    }

    return ScheduleAnalysis(
      conflicts: conflicts,
      rankedTasks: rankedTasks,
      recommendedSchedule: recommendedSchedule,
      explanation: explanation,
    );
  }

  String _cleanMarkdown(String text) {
    if (text.isEmpty) return '';

    // First, handle bold markdown (remove ** but keep content bold styling)
    String result = text.replaceAllMapped(
      RegExp(r'\*\*(.+?)\*\*'),
      (match) => match.group(1) ?? '',
    );

    // Convert markdown bullet lists (* item) to proper bullet format
    final lines = result.split('\n');
    final formattedLines = <String>[];

    for (var line in lines) {
      final trimmedLine = line.trim();

      // Handle numbered list items (1., 2., etc.)
      final numberedMatch = RegExp(r'^(\d+)\.\s*(.+)$').firstMatch(trimmedLine);
      if (numberedMatch != null) {
        formattedLines.add('${numberedMatch.group(1)}. ${numberedMatch.group(2)}');
        continue;
      }

      // Handle markdown bullet list items (* item, - item)
      final bulletMatch = RegExp(r'^[*\-•]\s*(.+)$').firstMatch(trimmedLine);
      if (bulletMatch != null) {
        formattedLines.add('• ${bulletMatch.group(1)}');
        continue;
      }

      // Remove remaining single asterisks (italic)
      String cleanLine = line
          .replaceAll(RegExp(r'(?<![\*])\*(?![\*])'), '')
          .replaceAll('__', '')
          .replaceAll('_', '');

      if (cleanLine.trim().isNotEmpty) {
        formattedLines.add(cleanLine);
      }
    }

    return formattedLines.join('\n').trim();
  }
}