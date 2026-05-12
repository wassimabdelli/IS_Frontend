import 'dart:convert';
import 'package:http/http.dart' as http;
import '../core/api_config.dart';
import '../services/auth_service.dart';
import '../models/video.dart';
import 'package:flutter/foundation.dart';

import '../models/video_generator_models.dart';

class VideoGeneratorService {
  /// Génère une idée de vidéo (script IA) à partir d'un prompt (Agent Full Access)
  /// Utilise POST /ai/video-ideas/generate (VideoIdeaAiController — OpenAI)
  static Future<VideoIdea> generateVideoIdeaFromPrompt({
    required String prompt,
  }) async {
    try {
      final token = AuthService().accessToken;
      if (token == null) throw Exception('Not authenticated');

      // ✅ Correct endpoint: AI script generation via OpenAI (VideoIdeaAiController)
      final url = Uri.parse(ApiConfig.generateAiVideoIdeaUrl);

      final response = await http.post(
        url,
        headers: {
          'Authorization': 'Bearer $token',
          'Content-Type': 'application/json',
        },
        body: jsonEncode({
          'platform': 'instagram',
          'duration': '30s',
          'goal': 'ViralEngagement',
          'creatorType': 'Influencer',
          'tone': 'Trendy',
          'language': 'French',
          'productName': 'Agent AI',
          'productCategory': 'Marketing',
          'keyBenefits': ['Orchestration AI'],
          'targetAudience': 'Entrepreneurs',
          'productDescription': prompt,
        }),
      ).timeout(const Duration(seconds: 60));

      if (response.statusCode == 201 || response.statusCode == 200) {
        final data = jsonDecode(response.body) as Map<String, dynamic>;
        // /ai/video-ideas/generate returns a flat ContentBlockGenerationResult:
        // { title, hooks, scriptOutline, contentType, ctaType, platform, format, description, tags }
        // Normalize to VideoIdea-compatible format before parsing
        final normalized = _normalizeAiVideoIdeaResponse(data, prompt);
        return VideoIdea.fromJson(normalized);
      } else {
        throw Exception(
          'Failed to generate video idea: ${response.statusCode} — ${response.body}',
        );
      }
    } catch (e) {
      print('❌ [VideoGenerator] Error in generateVideoIdeaFromPrompt: $e');
      rethrow;
    }
  }

  /// Normalise la réponse de /ai/video-ideas/generate vers le format VideoIdea
  static Map<String, dynamic> _normalizeAiVideoIdeaResponse(
    Map<String, dynamic> data,
    String prompt,
  ) {
    final hooks = data['hooks'] as List<dynamic>? ?? [];
    final firstHook = hooks.isNotEmpty ? hooks.first as String : '';
    final scriptOutline = data['scriptOutline'] as String? ?? '';
    final tags = (data['tags'] as List<dynamic>?)?.cast<String>() ?? [];

    return {
      'id': 'agent-${DateTime.now().millisecondsSinceEpoch}',
      'title': data['title'] ?? 'Concept Vidéo',
      'hook': firstHook,
      // Combine scriptOutline + all hooks as the script body
      'script': [
        if (scriptOutline.isNotEmpty) scriptOutline,
        if (hooks.length > 1) '\nVariantes de hook:\n${hooks.skip(1).join('\n')}',
      ].join('\n'),
      'scenes': <dynamic>[],
      'cta': data['ctaType'] ?? '',
      'caption': data['description'] ?? '',
      'hashtags': tags,
      'thumbnailText': data['title'] ?? '',
      'filmingNotes': data['format'] != null ? 'Format: ${data['format']}' : '',
      'complianceNote': '',
      'suggestedLocations': <dynamic>[],
      'locationHooks': <dynamic>[],
      'createdAt': DateTime.now().toIso8601String(),
    };
  }

  /// Rechercher une vidéo via Pexels Videos API
  static Future<Video> generateVideo({
    required String description,
    String? category,
    String? specificObject,
    String? duration,
    String? orientation,
  }) async {
    try {
      final token = AuthService().accessToken;
      if (token == null) throw Exception('Not authenticated');

      final url = Uri.parse(ApiConfig.searchVideoUrl);

      String query = '';
      if (specificObject != null && specificObject.isNotEmpty) {
        query = specificObject;
      }
      if (description.isNotEmpty) {
        query = query.isEmpty ? description : '$query $description';
      }
      if (category != null && category.isNotEmpty) {
        query = query.isEmpty ? category : '$query $category';
      }

      final response = await http.post(
        url,
        headers: {
          'Authorization': 'Bearer $token',
          'Content-Type': 'application/json',
        },
        body: jsonEncode({
          'query': query,
          'orientation': orientation,
        }),
      ).timeout(const Duration(seconds: 30));

      if (response.statusCode == 201 || response.statusCode == 200) {
        final data = jsonDecode(response.body);
        if (data == null) throw Exception('No video found');
        return Video.fromJson(data);
      } else {
        throw Exception('Failed to generate video: ${response.statusCode}');
      }
    } catch (e) {
      rethrow;
    }
  }

  /// Récupérer l'historique des vidéos générées
  static Future<List<Video>> getHistory() async {
    try {
      final token = AuthService().accessToken;
      if (token == null) throw Exception('Not authenticated');

      final url = Uri.parse('${ApiConfig.baseUrl}/video-generator/history');

      debugPrint('📚 [VideoGenerator] Fetching history...');

      final response = await http.get(
        url,
        headers: {
          'Authorization': 'Bearer $token',
        },
      ).timeout(const Duration(seconds: 10));

      debugPrint('📚 [VideoGenerator] Status: ${response.statusCode}');
      debugPrint('📚 [VideoGenerator] Body: ${response.body}');

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        
        debugPrint('📊 [VideoGenerator] Parsed data type: ${data.runtimeType}');
        
        // Gérer différents formats de réponse
        List<dynamic> list;
        if (data is List) {
          // Si c'est directement un array
          debugPrint('✅ [VideoGenerator] Response is direct List');
          list = data;
        } else if (data is Map && data.containsKey('videos')) {
          // Si c'est un objet avec clé 'videos'
          debugPrint('✅ [VideoGenerator] Response has "videos" key');
          list = data['videos'] as List;
        } else if (data is Map && data.containsKey('data')) {
          // Si c'est un objet avec clé 'data'
          debugPrint('✅ [VideoGenerator] Response has "data" key');
          list = data['data'] as List;
        } else {
          throw Exception('Format de réponse non reconnu: $data');
        }
        
        final videos = list.map((json) => Video.fromJson(json as Map<String, dynamic>)).toList();
        debugPrint('✅ [VideoGenerator] Found ${videos.length} videos');
        return videos;
      } else {
        debugPrint('❌ [VideoGenerator] Error: ${response.statusCode}');
        debugPrint('❌ [VideoGenerator] Body: ${response.body}');
        throw Exception('Failed to fetch history: ${response.statusCode} - ${response.body}');
      }
    } catch (e) {
      debugPrint('❌ [VideoGenerator] History error: $e');
      rethrow;
    }
  }

  /// Sauvegarder la vidéo dans un post
  static Future<void> saveVideoToPost(String blockId, Video video) async {
    try {
      final token = AuthService().accessToken;
      if (token == null) throw Exception('Not authenticated');

      final url = Uri.parse('${ApiConfig.baseUrl}/content-blocks/$blockId/video');

      debugPrint('💾 [VideoGenerator] Saving video to post $blockId...');

      final response = await http.patch(
        url,
        headers: {
          'Authorization': 'Bearer $token',
          'Content-Type': 'application/json',
        },
        body: jsonEncode({
          'videoUrl': video.videoUrl,
          'videoThumbnail': video.thumbnailUrl,
          'videoDuration': video.duration,
        }),
      ).timeout(const Duration(seconds: 10));

      debugPrint('💾 [VideoGenerator] Status: ${response.statusCode}');

      if (response.statusCode == 200) {
        debugPrint('✅ [VideoGenerator] Video saved to post');
      } else {
        throw Exception('Failed to save video: ${response.statusCode}');
      }
    } catch (e) {
      debugPrint('❌ [VideoGenerator] Save error: $e');
      rethrow;
    }
  }

  /// Détecter la catégorie depuis la description de la marque
  static String detectCategory(String brandDescription) {
    final desc = brandDescription.toLowerCase();

    if (desc.contains('cosmetic') ||
        desc.contains('makeup') ||
        desc.contains('beauty') ||
        desc.contains('skincare') ||
        desc.contains('parfum')) {
      return 'cosmetics';
    } else if (desc.contains('sport') ||
        desc.contains('fitness') ||
        desc.contains('gym') ||
        desc.contains('training')) {
      return 'sports';
    } else if (desc.contains('fashion') ||
        desc.contains('vêtement') ||
        desc.contains('mode') ||
        desc.contains('clothing')) {
      return 'fashion';
    } else if (desc.contains('food') ||
        desc.contains('cuisine') ||
        desc.contains('restaurant') ||
        desc.contains('nourriture')) {
      return 'food';
    } else if (desc.contains('tech') ||
        desc.contains('digital') ||
        desc.contains('software') ||
        desc.contains('app')) {
      return 'technology';
    } else if (desc.contains('travel') ||
        desc.contains('voyage') ||
        desc.contains('tourism')) {
      return 'travel';
    }

    return 'lifestyle';
  }
}
