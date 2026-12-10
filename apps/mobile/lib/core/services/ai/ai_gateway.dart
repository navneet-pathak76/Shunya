import 'package:dio/dio.dart';
import 'package:google_sign_in/google_sign_in.dart';

class SunyaAiGateway {
  SunyaAiGateway({Dio? dio, String? baseUrl})
      : _dio = dio ?? Dio(BaseOptions(connectTimeout: const Duration(seconds: 15), receiveTimeout: const Duration(seconds: 60))),
        _baseUrl = baseUrl ??
            const String.fromEnvironment('SUNYA_API_URL', defaultValue: '');

  final Dio _dio;
  final String _baseUrl;
  bool get configured => _baseUrl.trim().isNotEmpty;

  Future<String?> chat({
    required String message,
    required String provider,
    Map<String, dynamic> context = const {},
  }) async {
    if (!configured) throw StateError('SUNYA_API_URL is not configured.');
    final account = await GoogleSignIn.instance.attemptLightweightAuthentication();
    final token = account?.authentication.idToken;
    if (token == null || token.isEmpty) {
      throw StateError('Sign in with Google before using remote AI.');
    }
    try {
      final response = await _dio.post<Map<String, dynamic>>(
        '${_baseUrl.replaceFirst(RegExp(r'/+$'), '')}/v1/ai/chat',
        options: Options(headers: {'Authorization': 'Bearer $token'}),
        data: {'message': message, 'provider': provider, 'context': context},
      );
      final text = response.data?['text'];
      if (text is! String || text.trim().isEmpty) throw StateError('AI returned an empty response.');
      return text;
    } on DioException catch (e) {
      switch (e.response?.statusCode) {
        case 401: throw StateError('Your Google session has expired. Sign in again.');
        case 403: throw StateError('Remote SUNYA AI is not enabled for this account.');
        case 503: throw StateError('The AI service is not configured.');
        case 429: throw StateError('AI request limit reached. Try again later.');
        default: throw StateError('AI request failed. Check your connection and server configuration.');
      }
    }
  }
}
