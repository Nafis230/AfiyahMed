
  import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:flutter_dotenv/flutter_dotenv.dart';

class GeminiService {
  final String _apiKey = dotenv.env['GEMINI_API_KEY']!;
   final String _baseUrl = 'https://generativelanguage.googleapis.com/v1beta/models/gemini-2.5-flash:generateContent';
  
  Future<Map<String, dynamic>> analyzeSkinCondition({
    required String symptoms,
    String? imageBase64,
    required int age,
    required String gender,
  }) async {
    // Try up to 3 times with delays
    for (int attempt = 0; attempt < 3; attempt++) {
      try {
        final prompt = '''
You are a medical AI assistant specializing in dermatology. Analyze the symptoms to diagnose possible skin conditions.

PATIENT INFO:
- Age: $age years
- Gender: $gender
- Symptoms: $symptoms

INSTRUCTIONS:
1. Provide 2-4 most probable skin conditions
2. Calculate confidence percentage for each (must total 100%)
3. Determine urgency: low, medium, high, or critical
4. Provide clear recommendations
5. Explain your reasoning

Respond ONLY with valid JSON in this exact format:
{
  "diseases": [
    {"name": "Disease Name", "percentage": 45.5, "description": "Brief description"}
  ],
  "urgency_level": "medium",
  "recommendations": "What to do",
  "reasoning": "Why these diseases"
}
''';
        
        final requestBody = {
          'contents': [
            {
              'parts': [
                {'text': prompt},
                if (imageBase64 != null)
                  {
                    'inline_data': {
                      'mime_type': 'image/jpeg',
                      'data': imageBase64,
                    }
                  },
              ]
            }
          ],
          'generationConfig': {
            'temperature': 0.4,
            'topK': 32,
            'topP': 1,
            'maxOutputTokens': 2048,
          },
        };
        
        final response = await http.post(
          Uri.parse('$_baseUrl?key=$_apiKey'),
          headers: {'Content-Type': 'application/json'},
          body: jsonEncode(requestBody),
        );
        
        if (response.statusCode == 503 || response.statusCode == 429) {
          // Rate limit or service unavailable - wait and retry
          if (attempt < 2) {
            await Future.delayed(Duration(seconds: (attempt + 1) * 2));
            continue;
          }
        }
        
        if (response.statusCode != 200) {
          throw Exception('Gemini API error (${response.statusCode}): ${response.body}');
        }
        
        final jsonResponse = jsonDecode(response.body);
        final text = jsonResponse['candidates'][0]['content']['parts'][0]['text'];
        
        return _parseResponse(text);
      } catch (e) {
        if (attempt == 2) rethrow; // Last attempt, throw error
        await Future.delayed(Duration(seconds: (attempt + 1) * 2));
      }
    }
    
    throw Exception('Failed after 3 attempts');
  }
  
  Map<String, dynamic> _parseResponse(String text) {
    String cleaned = text.trim();
    if (cleaned.startsWith('```json')) cleaned = cleaned.substring(7);
    if (cleaned.startsWith('```')) cleaned = cleaned.substring(3);
    if (cleaned.endsWith('```')) cleaned = cleaned.substring(0, cleaned.length - 3);
    cleaned = cleaned.trim();
    
    final parsed = jsonDecode(cleaned);
    
    if (!parsed.containsKey('diseases') || 
        !parsed.containsKey('urgency_level') ||
        !parsed.containsKey('recommendations') ||
        !parsed.containsKey('reasoning')) {
      throw Exception('Invalid response format');
    }
    
    return parsed;
  }
}