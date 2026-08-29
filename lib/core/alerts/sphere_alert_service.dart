import 'dart:convert';
import 'dart:io';

class SphereAlert {
  const SphereAlert({
    required this.slot,
    required this.level,
    required this.message,
    required this.dismissible,
    required this.forceScroll,
  });

  final int slot;
  final int level;
  final String message;
  final bool dismissible;
  final bool forceScroll;

  String get identity => '$slot:$level:$message';
}

class SphereAlertService {
  static const _resolver = 'https://cloudflare-dns.com/dns-query';
  static const _domain = 'tia-plus.lastweeksproject.com';
  static const _maximumRawLength = 1000;
  static const _maximumMessageLength = 240;

  Future<List<SphereAlert>> fetchAll() async {
    final results = await Future.wait([
      for (var slot = 1; slot <= 3; slot++) _fetchSlot(slot),
    ]);
    return results.whereType<SphereAlert>().toList(growable: false);
  }

  Future<SphereAlert?> _fetchSlot(int slot) async {
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 5);
    try {
      final uri = Uri.parse(
        _resolver,
      ).replace(queryParameters: {'name': dnsNameForSlot(slot), 'type': 'TXT'});
      final request = await client.getUrl(uri);
      request.headers
        ..set(HttpHeaders.acceptHeader, 'application/dns-json')
        ..set(HttpHeaders.userAgentHeader, 'Tia-Plus');
      final response = await request.close().timeout(
        const Duration(seconds: 8),
      );
      if (response.statusCode != HttpStatus.ok) return null;
      final body = await utf8.decoder.bind(response).join();
      final decoded = jsonDecode(body);
      if (decoded is! Map<String, dynamic>) return null;
      final answers = decoded['Answer'];
      if (answers is! List || answers.isEmpty) return null;
      for (final answer in answers) {
        if (answer is! Map) continue;
        final raw = unwrapTxtData(answer['data']?.toString() ?? '');
        final alert = parseAlert(slot, raw);
        if (alert != null) return alert;
      }
      return null;
    } catch (_) {
      return null;
    } finally {
      client.close(force: true);
    }
  }

  static String dnsNameForSlot(int slot) {
    if (slot < 1 || slot > 3) {
      throw RangeError.range(slot, 1, 3, 'slot');
    }
    final subdomain = slot == 1 ? 'alert' : 'alert$slot';
    return '$subdomain.$_domain';
  }

  static SphereAlert? parseAlert(int slot, String raw) {
    if (raw.trim().isEmpty) return null;
    final clean = raw.trim().substring(
      0,
      raw.trim().length.clamp(0, _maximumRawLength),
    );
    if (!clean.startsWith('{')) return null;
    try {
      final decoded = jsonDecode(clean);
      if (decoded is! Map<String, dynamic>) return null;
      var message = decoded['m']?.toString().trim() ?? '';
      if (message.isEmpty) return null;
      if (message.length > _maximumMessageLength) {
        message =
            '${message.substring(0, _maximumMessageLength - 1).trimRight()}…';
      }
      final rawLevel = decoded['l'];
      final level = rawLevel is int && rawLevel >= 0 && rawLevel <= 4
          ? rawLevel
          : 0;
      return SphereAlert(
        slot: slot,
        level: level,
        message: message,
        dismissible: decoded['d'] != 0,
        forceScroll: decoded['s'] == 1,
      );
    } on FormatException {
      return null;
    }
  }

  static String unwrapTxtData(String raw) {
    if (raw.isEmpty) return '';
    final output = StringBuffer();
    var index = 0;
    var foundChunk = false;
    while (index < raw.length) {
      while (index < raw.length && _isWhitespace(raw[index])) {
        index++;
      }
      if (index >= raw.length) break;
      if (raw[index] == '"') {
        foundChunk = true;
        index++;
        while (index < raw.length && raw[index] != '"') {
          if (raw[index] == r'\' && index + 1 < raw.length) {
            final escaped = raw[index + 1];
            if (escaped == '"' || escaped == r'\') {
              output.write(escaped);
              index += 2;
            } else {
              output.write(raw[index]);
              index++;
            }
          } else {
            output.write(raw[index]);
            index++;
          }
        }
        if (index < raw.length && raw[index] == '"') index++;
      } else {
        output.write(raw[index]);
        index++;
      }
    }
    return foundChunk ? output.toString() : raw.trim();
  }

  static bool _isWhitespace(String value) =>
      value == ' ' || value == '\t' || value == '\r' || value == '\n';
}
