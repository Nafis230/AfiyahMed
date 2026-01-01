import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'database_service.dart';

class GeminiService {
  final String _apiKey = dotenv.env['GEMINI_API_KEY']!;
  final String _baseUrl =
      'https://generativelanguage.googleapis.com/v1beta/models/gemini-2.5-flash:generateContent';

  final _supabase = Supabase.instance.client;

  // Analyzes skin conditions using Gemini AI with family history and past diagnoses
  Future<Map<String, dynamic>> analyzeSkinCondition({
    required String symptoms,
    String? imageBase64,
    required int age,
    required String gender,
  }) async {
    try {
      final user = _supabase.auth.currentUser;
      String familyHealthHistory = '';
      String? pastDiagnosisHistory;
      
      if (user != null) {
        final dbService = DatabaseService();
        familyHealthHistory = await dbService.getFamilyHealthHistory(user.id);
        pastDiagnosisHistory = await _getPastDiagnosisHistory(user.id);
      }

      final prompt = '''
You are an expert medical AI assistant specializing in dermatology. Analyze symptoms to diagnose skin conditions with high accuracy.

PATIENT INFORMATION:
- Age: $age years
- Gender: $gender
- Current Symptoms: $symptoms
${pastDiagnosisHistory != null && pastDiagnosisHistory.isNotEmpty ? '\nPAST DIAGNOSIS HISTORY:\n$pastDiagnosisHistory\n' : ''}
${familyHealthHistory.isNotEmpty ? familyHealthHistory : ''}

COMPREHENSIVE ANALYSIS INSTRUCTIONS:
1. Identify 2-4 most probable skin conditions based on symptoms${imageBase64 != null ? ' and uploaded image' : ''}
2. ${familyHealthHistory.isNotEmpty ? 'IMPORTANT: Analyze family health history carefully. If family members had similar conditions (eczema, psoriasis, ringworm, scabies, etc.), increase likelihood and mention family connection in reasoning.' : 'No family history available.'}
3. ${pastDiagnosisHistory != null && pastDiagnosisHistory.isNotEmpty ? 'Consider past diagnosis history - chronic conditions may recur.' : 'No past history.'}
4. If chronic diseases are mentioned (diabetes, hypertension, etc.), consider their dermatological complications
5. If multiple body parts are affected, assess if it's a systemic condition or local spread
6. Nail and hair changes can indicate fungal infections, psoriasis, lichen planus, or nutritional deficiencies
7. Applied medications may have caused allergic reactions or indicate treatment resistance
8. Assign confidence percentages totaling EXACTLY 100%
9. Determine urgency: low (routine care), medium (see doctor within week), high (within 2 days), critical (emergency requiring immediate medical attention)
10. Determine contagion level for disease map: none (not contagious), moderate (contagious but contained), high (highly contagious, spreads easily), critical (public health emergency)
11. Provide actionable recommendations
11. In reasoning: ${familyHealthHistory.isNotEmpty ? 'Mention if family history influenced diagnosis' : 'Explain diagnostic thought process'}

CONTAGIOUS DETECTION FOR MAP:
- "none": non-contagious diseases (eczema, psoriasis, acne, dermatitis)
- "moderate": mildly contagious (ringworm, scabies, mild impetigo) - mark for tracking
- "high": contagious (chickenpox, measles, herpes with lesions, impetigo spreading)
- "critical": highly contagious outbreak risk (chickenpox in community, measles, widespread contagious disease)

RESPONSE FORMAT:
- Disease descriptions: 250-350 characters covering causes, symptoms, risk factors, and characteristics. Be thorough and informative.
- Recommendations: 350-450 characters with specific action steps, home care advice, when to schedule doctor visit, warning signs requiring urgent attention, and preventive measures for future.
- Reasoning: 350-450 characters explaining diagnostic process, key symptoms that led to diagnosis${familyHealthHistory.isNotEmpty ? ', how family history influenced the assessment' : ''}, differentiating factors, and consideration of chronic conditions, body part distribution, nail/hair changes, and medication history.

RESPOND ONLY WITH VALID JSON (keep array to 2-3 diseases to stay within token limit):
{
  "diseases": [
    {
      "name": "Condition Name",
      "percentage": 45.5,
      "description": "Detailed medical description covering what causes it, typical symptoms, affected demographics, progression, and key characteristics that help identify it."
    }
  ],
  "urgency_level": "medium",
  "contagion_level": "high",
  "recommendations": "Comprehensive action plan with specific steps: immediate home care measures (e.g., apply moisturizer, avoid scratching), when to schedule doctor visit, warning signs requiring urgent attention, and preventive measures for future.",
  "reasoning": "Detailed diagnostic explanation: specific symptoms that suggested this diagnosis, key differentiating features from similar conditions${familyHealthHistory.isNotEmpty ? ', how family history influenced the assessment' : ''}, consideration of chronic diseases, body part distribution, nail/hair changes, medication history, and confidence factors based on patient age and gender."
}
''';

      // Build request parts (text + optional image)
      final List<Map<String, dynamic>> parts = [
        {'text': prompt},
      ];

      // Add image if provided for visual analysis
      if (imageBase64 != null) {
        parts.add({
          'inline_data': {
            'mime_type': 'image/jpeg',
            'data': imageBase64,
          }
        });
        print('✅ Image added to request');
      }

      // Configure AI generation parameters for medical analysis
      final requestBody = {
        'contents': [
          {'parts': parts}
        ],
        'generationConfig': {
          'temperature': 0.35, // More conservative for accurate medical responses (was 0.4)
          'topK': 28, // Tighter token sampling for more focused responses (was 32)
          'topP': 1, // Nucleus sampling parameter
          'maxOutputTokens': 4096, // Allow detailed explanations
          'responseMimeType': 'application/json', // Force JSON response format
        },
      };

      print('📤 Sending request to Gemini 2.5 Flash...');
      
      // Send API request with timeout
      final response = await http
          .post(
            Uri.parse('$_baseUrl?key=$_apiKey'),
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode(requestBody),
          )
          .timeout(
            const Duration(seconds: 60),
            onTimeout: () {
              throw Exception('Request timed out. AI service may be overloaded. Please try again in a few moments.');
            },
          );

      print('📥 Response status: ${response.statusCode}');

      // Handle various error status codes
      if (response.statusCode == 503) {
        throw Exception('AI service temporarily busy. Please wait 30 seconds and try again.');
      }

      if (response.statusCode == 429) {
        throw Exception('Too many requests. Please wait 1 minute before trying again.');
      }

      if (response.statusCode == 400) {
        print('❌ Bad request: ${response.body}');
        try {
          final errorJson = jsonDecode(response.body);
          final errorMessage = errorJson['error']?['message'] ?? 'Invalid request';
          throw Exception('API Error: $errorMessage');
        } catch (_) {
          throw Exception('Invalid request. Please check your symptoms and try again.');
        }
      }

      if (response.statusCode != 200) {
        print('❌ Unexpected status code: ${response.statusCode}');
        print('❌ Response body: ${response.body}');
        throw Exception('API error (${response.statusCode}). Please try again later.');
      }

      // Parse and validate response
      final jsonResponse = jsonDecode(response.body);
      print('📦 Full response structure: ${jsonResponse.keys}');
      
      if (jsonResponse == null || !jsonResponse.containsKey('candidates')) {
        print('❌ Response missing candidates field');
        throw Exception('Invalid API response structure. Please try again.');
      }

      final candidates = jsonResponse['candidates'] as List?;
      if (candidates == null || candidates.isEmpty) {
        print('❌ Candidates array is empty');
        // Check for safety filter blocks
        if (jsonResponse.containsKey('promptFeedback')) {
          final feedback = jsonResponse['promptFeedback'];
          print('❌ Prompt feedback: $feedback');
          throw Exception('Content blocked by AI safety filters. Try different symptoms or image.');
        }
        throw Exception('Unable to analyze. Please try with different symptoms or image.');
      }

      final candidate = candidates[0];
      print('📦 Candidate structure: ${candidate.keys}');
      
      // Check finish reason for potential issues
      if (candidate.containsKey('finishReason')) {
        final finishReason = candidate['finishReason'];
        print('✅ Finish reason: $finishReason');
        
        if (finishReason == 'SAFETY' || finishReason == 'RECITATION') {
          throw Exception('Content flagged by AI safety filters. Please try different symptoms or image.');
        }
        
        if (finishReason == 'MAX_TOKENS') {
          print('⚠️ Response truncated due to length - attempting to parse partial response');
        }
      }
      
      if (!candidate.containsKey('content')) {
        print('❌ Candidate missing content field');
        throw Exception('Invalid response structure - missing content.');
      }

      final content = candidate['content'];
      print('📦 Content structure: ${content.keys}');
      
      final responseParts = content['parts'] as List?;
      
      if (responseParts == null || responseParts.isEmpty) {
        print('❌ Response parts is null or empty');
        throw Exception('Missing response parts.');
      }
      
      print('📦 Response parts[0] structure: ${responseParts[0].keys}');
      
      if (!responseParts[0].containsKey('text')) {
        print('❌ Response parts[0] missing text field');
        print('📦 Available fields: ${responseParts[0].keys}');
        throw Exception('Missing text in API response.');
      }

      final text = responseParts[0]['text'];
      if (text == null || text.toString().isEmpty) {
        print('❌ Text field is null or empty');
        throw Exception('Empty response from AI.');
      }

      print('✅ Received response text (${text.toString().length} characters)');
      print('✅ Parsing AI response...');
      
      // Parse and validate the AI response
      final result = _parseResponse(text.toString());
      
      print('✅ Analysis complete');
      print('📊 Found ${result['diseases'].length} conditions');
      print('🚨 Urgency: ${result['urgency_level']}');
      
      return result;

    } catch (e) {
      print('❌ Error in analyzeSkinCondition: $e');
      rethrow;
    }
  }

  // Gets user's past diagnoses for context on chronic/recurring conditions
  Future<String?> _getPastDiagnosisHistory(String userId) async {
    try {
      final diagnoses = await _supabase
          .from('diagnoses')
          .select('diseases, urgency_level, created_at')
          .eq('user_id', userId)
          .order('created_at', ascending: false)
          .limit(5);
      
      if (diagnoses.isEmpty) return null;
      
      List<String> history = [];
      
      for (var diagnosis in diagnoses) {
        final diseases = diagnosis['diseases'] as List;
        final urgency = diagnosis['urgency_level'];
        final date = DateTime.parse(diagnosis['created_at']);
        final daysAgo = DateTime.now().difference(date).inDays;
        
        for (var disease in diseases) {
          history.add(
            '- ${disease['name']} (${disease['percentage']?.toStringAsFixed(0)}% confidence, '
            '$urgency urgency, $daysAgo days ago)'
          );
        }
      }
      
      return history.isEmpty ? null : history.join('\n');
    } catch (e) {
      print('Error fetching past diagnosis history: $e');
      return null;
    }
  }

  // Cleans and validates AI response, handling markdown, JSON repair, and field validation
  Map<String, dynamic> _parseResponse(String text) {
    try {
      String cleaned = text.trim();
      
      // Remove markdown code blocks if present
      if (cleaned.startsWith('\`\`\`json')) {
        cleaned = cleaned.substring(7);
      } else if (cleaned.startsWith('\`\`\`')) {
        cleaned = cleaned.substring(3);
      }
      if (cleaned.endsWith('\`\`\`')) {
        cleaned = cleaned.substring(0, cleaned.length - 3);
      }
      cleaned = cleaned.trim();

      // Remove control characters that break JSON parsing
      cleaned = cleaned.replaceAll(RegExp(r'[\x00-\x1F\x7F]'), ' ');
      
      // Normalize whitespace
      cleaned = cleaned.replaceAll('\n', ' ').replaceAll('\r', ' ');
      cleaned = cleaned.replaceAll(RegExp(r'\s+'), ' ');
      
      // Fix common JSON issues from AI responses
      // Replace smart quotes with regular quotes
      cleaned = cleaned.replaceAll('"', '"').replaceAll('"', '"').replaceAll(''', "'").replaceAll(''', "'");
      
      // Find JSON object boundaries
      int jsonStart = cleaned.indexOf('{');
      if (jsonStart == -1) {
        print('No opening brace found in response');
        throw Exception('No JSON object found in response. AI may have returned plain text.');
      }
      
      if (jsonStart > 0) {
        cleaned = cleaned.substring(jsonStart);
      }
      
      int jsonEnd = cleaned.lastIndexOf('}');
      if (jsonEnd == -1) {
        // Attempt to repair truncated JSON
        print('No closing brace found - attempting repair');
        
        int openBraces = 0;
        int openBrackets = 0;
        bool inString = false;
        bool escaped = false;
        
        // Count unclosed structures
        for (int i = 0; i < cleaned.length; i++) {
          String char = cleaned[i];
          
          if (escaped) {
            escaped = false;
            continue;
          }
          
          if (char == '\\') {
            escaped = true;
            continue;
          }
          
          if (char == '"') {
            inString = !inString;
            continue;
          }
          
          if (!inString) {
            if (char == '{') openBraces++;
            if (char == '}') openBraces--;
            if (char == '[') openBrackets++;
            if (char == ']') openBrackets--;
          }
        }
        
        // Close any unclosed string
        if (inString) {
          cleaned += '"';
        }
        
        // Close unclosed arrays and objects
        while (openBrackets > 0) {
          cleaned += ']';
          openBrackets--;
        }
        while (openBraces > 0) {
          cleaned += '}';
          openBraces--;
        }
        
        print('Repaired truncated JSON');
      } else if (jsonEnd < cleaned.length - 1) {
        cleaned = cleaned.substring(0, jsonEnd + 1);
      }
      
      // Additional JSON repair: fix missing commas in arrays
      // Look for patterns like "}" followed immediately by "{" without comma
      cleaned = cleaned.replaceAll(RegExp(r'}\s*{'), '},{');
      // Look for patterns like "]" followed immediately by "{" without comma
      cleaned = cleaned.replaceAll(RegExp(r']\s*{'), '},{');
      // Fix double commas
      cleaned = cleaned.replaceAll(RegExp(r',\s*,'), ',');

      // Try to parse JSON
      Map<String, dynamic> parsed;
      try {
        parsed = jsonDecode(cleaned) as Map<String, dynamic>;
      } catch (e) {
        // If parsing still fails, try to extract just the diseases array
        print('JSON decode failed: $e');
        print('Attempting fallback parsing...');
        
        // Try to extract diseases array manually
        int diseasesStart = cleaned.indexOf('"diseases"');
        if (diseasesStart == -1) {
          throw Exception('Cannot find diseases field in response');
        }
        
        // Find the array start
        int arrayStart = cleaned.indexOf('[', diseasesStart);
        if (arrayStart == -1) {
          throw Exception('Cannot find diseases array in response');
        }
        
        // Extract just the array and wrap in minimal JSON
        int arrayEnd = _findMatchingBracket(cleaned, arrayStart);
        if (arrayEnd == -1) {
          throw Exception('Cannot find matching bracket for diseases array');
        }
        
        String diseasesArray = cleaned.substring(arrayStart, arrayEnd + 1);
        String fallbackJson = '{"diseases":$diseasesArray,"urgency_level":"medium","recommendations":"Consult a dermatologist","reasoning":"AI analysis"}';
        
        try {
          parsed = jsonDecode(fallbackJson) as Map<String, dynamic>;
          print('Fallback parsing succeeded');
        } catch (e2) {
          throw Exception('Both JSON parsing and fallback failed: $e2');
        }
      }

      // Validate required fields
      if (!parsed.containsKey('diseases') || parsed['diseases'] is! List) {
        throw Exception('Invalid response: missing diseases array');
      }
      
      if (!parsed.containsKey('urgency_level')) {
        parsed['urgency_level'] = 'medium';
      }

      if (!parsed.containsKey('contagion_level')) {
        parsed['contagion_level'] = 'none';
      }

      final diseases = parsed['diseases'] as List;
      if (diseases.isEmpty) {
        throw Exception('No conditions identified in response');
      }

      // Validate and fix disease entries
      for (int i = 0; i < diseases.length; i++) {
        final disease = diseases[i];
        if (disease is! Map) continue;
        
        disease['name'] ??= 'Unidentified Condition ${i + 1}';
        disease['percentage'] ??= 100.0 / diseases.length;
        disease['description'] ??= 'A skin condition requiring medical evaluation.';
      }

      // Validate urgency level
      final validUrgencyLevels = ['low', 'medium', 'high', 'critical'];
      final urgencyLevel = parsed['urgency_level'].toString().toLowerCase();
      if (!validUrgencyLevels.contains(urgencyLevel)) {
        parsed['urgency_level'] = 'medium';
      }

      // Validate contagion level
      final validContagionLevels = ['none', 'moderate', 'high', 'critical'];
      final contagionLevel = parsed['contagion_level'].toString().toLowerCase();
      if (!validContagionLevels.contains(contagionLevel)) {
        parsed['contagion_level'] = 'none';
      }
      
      parsed['recommendations'] ??= 'Consult a dermatologist for accurate diagnosis and treatment plan.';
      parsed['reasoning'] ??= 'AI analysis based on provided symptoms and available medical information.';

      return parsed;
    } catch (e) {
      print('Error parsing AI response: $e');
      // Return a safe default response instead of crashing
      return {
        'diseases': [
          {
            'name': 'Unable to determine condition',
            'percentage': 100,
            'description': 'AI analysis encountered an error. Please try again.',
          }
        ],
        'urgency_level': 'medium',
        'contagion_level': 'none',
        'recommendations': 'Please consult a healthcare provider for a proper diagnosis.',
        'reasoning': 'Analysis failed due to response parsing error.',
      };
    }
  }
  
  // Helper method to find matching bracket
  int _findMatchingBracket(String text, int startIndex) {
    if (text[startIndex] != '[') return -1;
    
    int depth = 0;
    bool inString = false;
    bool escaped = false;
    
    for (int i = startIndex; i < text.length; i++) {
      String char = text[i];
      
      if (escaped) {
        escaped = false;
        continue;
      }
      
      if (char == '\\') {
        escaped = true;
        continue;
      }
      
      if (char == '"') {
        inString = !inString;
        continue;
      }
      
      if (!inString) {
        if (char == '[') depth++;
        if (char == ']') {
          depth--;
          if (depth == 0) return i;
        }
      }
    }
    
    return -1;
  }
}
