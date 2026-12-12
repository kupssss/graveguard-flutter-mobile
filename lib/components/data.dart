import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';

class ApiConfig {
  static const String _rawBaseUrl = String.fromEnvironment(
    'API_BASE_URL',
    defaultValue: 'http://192.168.100.59:8000',
  );

  static String get baseUrl => _rawBaseUrl.replaceAll(RegExp(r'/+$'), '');

  static const Duration timeout = Duration(seconds: 15);
  static const Duration pingTimeout = Duration(seconds: 4);

  static Uri api(String path) {
    final clean = path.startsWith('/') ? path : '/$path';
    return Uri.parse('$baseUrl$clean').replace(
      queryParameters: {'_': DateTime.now().millisecondsSinceEpoch.toString()},
    );
  }

  static const Map<String, String> headers = {
    'Accept': 'application/json',
    'Cache-Control': 'no-cache',
  };
}

// ============================================================================
// AUTH SESSION
// ============================================================================

/// Holds the currently logged-in user (in memory).
/// Set automatically by [RegistrationApi.login] on success.
/// Call [AuthSession.signOut] from your logout button.
class AuthSession {
  AuthSession._();

  static final ValueNotifier<Map<String, dynamic>?> user =
      ValueNotifier<Map<String, dynamic>?>(null);

  static bool get isLoggedIn => user.value != null;

  static String? get fullName => _clean(user.value?['full_name']);
  static String? get email => _clean(user.value?['email']);
  static String? get purpose => _clean(user.value?['purpose']);

  /// Normalized role key: 'visitor', 'reserve' or 'manage' (null if unknown).
  static String? get role => purpose?.toLowerCase();

  /// Only the Reserve role may inquire about / reserve a vacant niche.
  /// If the server did not send a role at all, we do not block the user.
  static bool get canReserve => role == null || role == 'reserve';

  /// Friendly role name for messages.
  static String get roleLabel => switch (role) {
        'visitor' => 'Visitor',
        'manage' => 'Grave Manager',
        'reserve' => 'Reserver',
        _ => purpose ?? 'Guest',
      };

  /// Bearer token issued by the server at login (cleared at logout).
  static String? token;

  /// Default headers + Authorization when a token exists.
  static Map<String, String> get authHeaders => {
        ...ApiConfig.headers,
        if (token != null) 'Authorization': 'Bearer $token',
      };

  static void signIn(Map<String, dynamic>? data, {String? token}) {
    // Server may not return a user map; still mark the session as active.
    AuthSession.token = token;
    user.value = data ?? <String, dynamic>{'logged_in': true};
  }

  static void signOut() {
    token = null;
    user.value = null;
  }
}

enum MemorialIcon { cross, bird }

enum NicheStatus { occupied, reserved, vacant }

const int kRowsPerColumn = 4;

String memorialKey(int cluster, int column, int row) =>
    'CL$cluster-C$column-R$row';

class MemorialRecord {
  final String? name;
  final String? birthDate;
  final String? deathDate;
  final String? quote;
  final String? photoUrl;
  final MemorialIcon icon;
  final NicheStatus status;
  final String? notes;
  final int? leaseYears;
  final String? leaseStatus;
  final String? key;

  const MemorialRecord({
    this.name,
    this.birthDate,
    this.deathDate,
    this.quote,
    this.photoUrl,
    this.icon = MemorialIcon.cross,
    this.status = NicheStatus.vacant,
    this.notes,
    this.leaseYears,
    this.leaseStatus,
    this.key,
  });

  static const MemorialRecord vacant = MemorialRecord();

  bool get isOccupied => name != null && name!.isNotEmpty;
  bool get isReserved => !isOccupied && status == NicheStatus.reserved;

  factory MemorialRecord.fromJson(String key, Map<String, dynamic> j) {
    final normalizedKey = key.trim().toUpperCase();

    final status = switch (_clean(j['status'])?.toLowerCase()) {
      'reserved' => NicheStatus.reserved,
      'vacant' => NicheStatus.vacant,
      _ => NicheStatus.occupied,
    };

    final photo = _clean(j['photo_display']) ?? _clean(j['photo_url']);

    return MemorialRecord(
      name: _clean(j['name']),
      birthDate: _clean(j['birth_date']),
      deathDate: _clean(j['death_date']),
      quote: _clean(j['quote']),
      photoUrl: _resolvePhoto(photo),
      icon: _iconFor(normalizedKey),
      status: status,
      notes: _clean(j['notes']),
      leaseYears: _asInt(j['lease_years']),
      leaseStatus: _clean(j['lease_status']),
      key: normalizedKey,
    );
  }
}

String? _clean(dynamic value) {
  final s = value?.toString().trim();
  return (s == null || s.isEmpty || s == 'null') ? null : s;
}

int? _asInt(dynamic v) {
  if (v is int) return v;
  if (v is num) return v.toInt();
  return int.tryParse(v?.toString() ?? '');
}

MemorialIcon _iconFor(String key) {
  var hash = 5381;
  for (final unit in key.codeUnits) {
    hash = ((hash * 33) + unit) & 0x7fffffff;
  }
  return math.Random(hash).nextBool() ? MemorialIcon.bird : MemorialIcon.cross;
}

bool _isUnreachableHost(String host) {
  final h = host.toLowerCase();
  if (h == 'localhost' || h == '0.0.0.0' || h.endsWith('.local')) return true;

  final m = RegExp(r'^(\d+)\.(\d+)\.(\d+)\.(\d+)$').firstMatch(h);
  if (m == null) return false;

  final a = int.parse(m.group(1)!);
  final b = int.parse(m.group(2)!);
  return a == 127 ||
      a == 10 ||
      (a == 192 && b == 168) ||
      (a == 172 && b >= 16 && b <= 31) ||
      (a == 169 && b == 254);
}

String? _resolvePhoto(String? raw) {
  if (raw == null) return null;

  final uri = Uri.tryParse(raw);
  if (uri == null) return null;

  final base = Uri.parse(ApiConfig.baseUrl);

  if (!uri.hasScheme) return base.resolve(raw).toString();

  String onServer() => Uri(
        scheme: base.scheme,
        host: base.host,
        port: base.hasPort ? base.port : null,
        path: uri.path,
        query: uri.hasQuery ? uri.query : null,
      ).toString();

  if (uri.host != base.host && _isUnreachableHost(uri.host)) return onServer();
  if (uri.host == base.host && uri.scheme != base.scheme) return onServer();

  return raw;
}

class _OfflineStore {
  static Future<File> _file() async {
    final dir = await getApplicationDocumentsDirectory();
    return File('${dir.path}/memorials_cache.json');
  }

  static Future<void> save(String? version, List raw) async {
    final file = await _file();
    final temp = File('${file.path}.tmp');
    await temp.writeAsString(
      jsonEncode({
        'version': version,
        'saved_at': DateTime.now().toIso8601String(),
        'records': raw,
      }),
      flush: true,
    );
    await temp.rename(file.path);
  }

  static Future<Map<String, dynamic>?> read() async {
    try {
      final file = await _file();
      if (!await file.exists()) return null;
      final decoded = jsonDecode(await file.readAsString());
      return decoded is Map<String, dynamic> ? decoded : null;
    } catch (e) {
      if (kDebugMode) debugPrint('Offline cache read failed: $e');
      return null;
    }
  }
}

class MemorialRepository {
  MemorialRepository._();

  static Map<String, MemorialRecord> _records = {};

  static final ValueNotifier<int> version = ValueNotifier<int>(0);
  static final ValueNotifier<bool> loading = ValueNotifier<bool>(false);
  static final ValueNotifier<String?> error = ValueNotifier<String?>(null);
  static final ValueNotifier<DateTime?> lastSynced =
      ValueNotifier<DateTime?>(null);

  static String? localVersion;

  static bool get hasData => _records.isNotEmpty;

  static Iterable<MemorialRecord> get allRecords => _records.values;

  static MemorialRecord? byKey(String key) =>
      _records[key.trim().toUpperCase()];

  static Map<String, MemorialRecord> _parse(List raw) {
    final parsed = <String, MemorialRecord>{};

    for (final item in raw) {
      if (item is! Map) continue;
      final j = item.cast<String, dynamic>();

      var key = _clean(j['key'] ?? j['plot_key']);
      if (key == null) {
        final cluster = _asInt(j['cluster']);
        final column = _asInt(j['column'] ?? j['column_no']);
        final row = _asInt(j['row'] ?? j['row_no']);
        if (cluster == null || column == null || row == null) continue;
        key = memorialKey(cluster, column, row);
      }

      parsed[key.toUpperCase()] = MemorialRecord.fromJson(key, j);
    }
    return parsed;
  }

  static Future<({bool reachable, String? version})> checkServer() async {
    try {
      final res = await http
          .get(ApiConfig.api('/api/memorials/version/'),
              headers: ApiConfig.headers)
          .timeout(ApiConfig.pingTimeout);

      String? v;
      if (res.statusCode == 200) {
        final body = jsonDecode(utf8.decode(res.bodyBytes));
        if (body is Map) v = body['version']?.toString();
      } else if (kDebugMode) {
        debugPrint('SYNC version endpoint returned ${res.statusCode}');
      }
      return (reachable: true, version: v);
    } catch (e) {
      if (kDebugMode) debugPrint('SYNC server not reachable: $e');
      return (reachable: false, version: null);
    }
  }

  static Future<bool> loadFromCache() async {
    final cached = await _OfflineStore.read();
    if (cached == null) return false;

    try {
      final parsed = _parse(cached['records'] as List? ?? const []);
      if (parsed.isEmpty) return false;

      _records = parsed;
      localVersion = cached['version']?.toString();
      lastSynced.value = DateTime.tryParse(cached['saved_at']?.toString() ?? '');
      version.value++;
      return true;
    } catch (e) {
      if (kDebugMode) debugPrint('Offline cache could not be parsed: $e');
      return false;
    }
  }

  static Future<void> load({String? serverVersion}) async {
    if (loading.value) return;
    loading.value = true;
    error.value = null;

    try {
      final dataVersion = serverVersion ?? (await checkServer()).version;

      final res = await http
          .get(ApiConfig.api('/api/memorials/'), headers: ApiConfig.headers)
          .timeout(ApiConfig.timeout);

      if (res.statusCode != 200) {
        throw HttpException('Server returned ${res.statusCode}');
      }

      final decoded = jsonDecode(utf8.decode(res.bodyBytes));
      final List raw = decoded is Map<String, dynamic>
          ? (decoded['records'] as List? ?? const [])
          : (decoded as List);

      _records = _parse(raw);
      localVersion = dataVersion;
      lastSynced.value = DateTime.now();

      if (kDebugMode) {
        debugPrint('SYNC loaded ${_records.length} records, version=$dataVersion');
      }

      try {
        await _OfflineStore.save(dataVersion, raw);
      } catch (e) {
        if (kDebugMode) debugPrint('Could not save offline copy: $e');
      }

      version.value++;
    } on TimeoutException {
      error.value = 'Connection timed out. Please try again.';
      if (!hasData) await loadFromCache();
    } on SocketException {
      error.value = 'No internet connection.';
      if (!hasData) await loadFromCache();
    } catch (e) {
      error.value = 'Could not load records: $e';
      if (kDebugMode) debugPrint('MemorialRepository error: $e');
      if (!hasData) await loadFromCache();
    } finally {
      loading.value = false;
    }
  }
}

MemorialRecord getMemorialRecord(int cluster, int column, int row) =>
    MemorialRepository.byKey(memorialKey(cluster, column, row)) ??
    MemorialRecord.vacant;

// ============================================================================
// REGISTRATION
// ============================================================================

class MemorialSearchHit {
  final int id;
  final String key;
  final String name;
  final int cluster;
  final int column;
  final int row;
  final String? birthDate;
  final String? deathDate;
  final String? leaseStatus;

  const MemorialSearchHit({
    required this.id,
    required this.key,
    required this.name,
    required this.cluster,
    required this.column,
    required this.row,
    this.birthDate,
    this.deathDate,
    this.leaseStatus,
  });

  factory MemorialSearchHit.fromJson(Map<String, dynamic> j) {
    return MemorialSearchHit(
      id: _asInt(j['id']) ?? 0,
      key: _clean(j['key']) ?? '',
      name: _clean(j['name']) ?? '',
      cluster: _asInt(j['cluster']) ?? 0,
      column: _asInt(j['column']) ?? 0,
      row: _asInt(j['row']) ?? 0,
      birthDate: _clean(j['birth_date']),
      deathDate: _clean(j['death_date']),
      leaseStatus: _clean(j['lease_status']),
    );
  }
}

class RegistrationResult {
  final bool ok;
  final String? referenceNo;
  final String? status;
  final String? message;
  final Map<String, dynamic>? errors;
  final String? networkError;

  const RegistrationResult({
    required this.ok,
    this.referenceNo,
    this.status,
    this.message,
    this.errors,
    this.networkError,
  });

  factory RegistrationResult.failure(String msg) =>
      RegistrationResult(ok: false, networkError: msg);
}

class RegistrationStatus {
  final String referenceNo;
  final String status;
  final String statusLabel;
  final String purpose;
  final String? reviewNote;
  final DateTime? createdAt;

  const RegistrationStatus({
    required this.referenceNo,
    required this.status,
    required this.statusLabel,
    required this.purpose,
    this.reviewNote,
    this.createdAt,
  });

  bool get isPending => status == 'pending';
  bool get isApproved => status == 'approved';
  bool get isRejected => status == 'rejected';
  bool get isCancelled => status == 'cancelled';

  factory RegistrationStatus.fromJson(Map<String, dynamic> j) {
    return RegistrationStatus(
      referenceNo: _clean(j['reference_no']) ?? '',
      status: _clean(j['status']) ?? 'pending',
      statusLabel: _clean(j['status_label']) ?? '',
      purpose: _clean(j['purpose']) ?? '',
      reviewNote: _clean(j['review_note']),
      createdAt: DateTime.tryParse(_clean(j['created_at']) ?? ''),
    );
  }
}

class LoginResult {
  final bool ok;
  final String? code;
  final String? message;
  final String? referenceNo;
  final String? reviewNote;
  final Map<String, dynamic>? user;

  const LoginResult({
    required this.ok,
    this.code,
    this.message,
    this.referenceNo,
    this.reviewNote,
    this.user,
  });

  bool get isPending => code == 'pending';
  bool get isRejected => code == 'rejected';
  bool get isCancelled => code == 'cancelled';
  bool get isInvalidCreds => code == 'invalid_credentials';
  bool get isNetwork => code == 'network';

  String? get fullName => _clean(user?['full_name']);
  String? get email => _clean(user?['email']);
  String? get purpose => _clean(user?['purpose']);
  bool get requiresKyc => user?['requires_kyc'] == true;
}

class RegistrationApi {
  RegistrationApi._();

  static Future<List<MemorialSearchHit>> searchMemorials(String query) async {
    final q = query.trim();
    if (q.length < 2) return const [];

    try {
      final uri = ApiConfig.api('/api/memorials/search/').replace(
        queryParameters: {
          'q': q,
          '_': DateTime.now().millisecondsSinceEpoch.toString(),
        },
      );

      final res = await http
          .get(uri, headers: ApiConfig.headers)
          .timeout(ApiConfig.pingTimeout);

      if (res.statusCode != 200) return const [];

      final body = jsonDecode(utf8.decode(res.bodyBytes));
      final list = (body is Map ? body['results'] : null) as List? ?? const [];
      return list
          .whereType<Map>()
          .map((m) => MemorialSearchHit.fromJson(m.cast<String, dynamic>()))
          .toList();
    } catch (e) {
      if (kDebugMode) debugPrint('memorial search failed: $e');
      return const [];
    }
  }

  static Future<RegistrationResult> submit({
    required Map<String, String> fields,
    Map<String, File> files = const {},
  }) async {
    try {
      final req = http.MultipartRequest(
        'POST',
        ApiConfig.api('/api/registration/'),
      );
      req.headers.addAll(ApiConfig.headers);
      req.fields.addAll(fields);

      for (final entry in files.entries) {
        req.files.add(await http.MultipartFile.fromPath(
          entry.key,
          entry.value.path,
        ));
      }

      final streamed = await req.send().timeout(ApiConfig.timeout);
      final res = await http.Response.fromStream(streamed);
      final body = _decodeJson(res.bodyBytes);

      if (res.statusCode == 200 && body is Map && body['ok'] == true) {
        return RegistrationResult(
          ok: true,
          referenceNo: body['reference_no']?.toString(),
          status: body['status']?.toString(),
          message: body['message']?.toString(),
        );
      }

      if (res.statusCode == 400 && body is Map) {
        return RegistrationResult(
          ok: false,
          message: body['error']?.toString(),
          errors: (body['errors'] as Map?)?.cast<String, dynamic>(),
        );
      }

      return RegistrationResult.failure('Server returned ${res.statusCode}.');
    } on TimeoutException {
      return RegistrationResult.failure(
          'Connection timed out. Please try again.');
    } on SocketException {
      return RegistrationResult.failure('No internet connection.');
    } catch (e) {
      if (kDebugMode) debugPrint('submit registration failed: $e');
      return RegistrationResult.failure('Could not submit registration.');
    }
  }

  static Future<RegistrationStatus?> checkStatus(String referenceNo) async {
    try {
      final res = await http
          .get(ApiConfig.api('/api/registration/$referenceNo/'),
              headers: ApiConfig.headers)
          .timeout(ApiConfig.timeout);

      if (res.statusCode != 200) return null;

      final body = _decodeJson(res.bodyBytes);
      if (body is! Map<String, dynamic>) return null;
      return RegistrationStatus.fromJson(body);
    } catch (e) {
      if (kDebugMode) debugPrint('checkStatus failed: $e');
      return null;
    }
  }

  static Future<LoginResult> login({
    required String email,
    required String password,
  }) async {
    try {
      final res = await http
          .post(
            ApiConfig.api('/api/login/'),
            headers: {
              ...ApiConfig.headers,
              'Content-Type': 'application/json',
            },
            body: jsonEncode({'email': email, 'password': password}),
          )
          .timeout(ApiConfig.timeout);

      final body = _decodeJson(res.bodyBytes);
      if (body is! Map) {
        return const LoginResult(
          ok: false,
          code: 'unknown',
          message: 'Unexpected server response.',
        );
      }

      if (res.statusCode == 200 && body['ok'] == true) {
        final user = (body['user'] as Map?)?.cast<String, dynamic>();
        // Mark the user as logged in for the whole app.
        AuthSession.signIn(
          user ?? {'email': email},
          token: _clean(body['token']),
        );
        return LoginResult(ok: true, user: user);
      }

      return LoginResult(
        ok: false,
        code: body['code']?.toString(),
        message: body['error']?.toString(),
        referenceNo: body['reference_no']?.toString(),
        reviewNote: body['review_note']?.toString(),
        user: (body['user'] as Map?)?.cast<String, dynamic>(),
      );
    } on TimeoutException {
      return const LoginResult(
        ok: false,
        code: 'network',
        message: 'Connection timed out. Please try again.',
      );
    } on SocketException {
      return const LoginResult(
        ok: false,
        code: 'network',
        message: 'No internet connection.',
      );
    } catch (e) {
      if (kDebugMode) debugPrint('login failed: $e');
      return const LoginResult(
        ok: false,
        code: 'network',
        message: 'Could not sign in. Please try again.',
      );
    }
  }

  /// Tells the server to delete the token, then clears the local session.
  /// The local session is always cleared, even if the network call fails.
  static Future<void> logout() async {
    final headers = AuthSession.authHeaders;
    try {
      await http
          .post(ApiConfig.api('/api/logout/'), headers: headers)
          .timeout(ApiConfig.pingTimeout);
    } catch (e) {
      if (kDebugMode) debugPrint('logout request failed: $e');
    } finally {
      AuthSession.signOut();
    }
  }

  static dynamic _decodeJson(List<int> bytes) {
    try {
      return jsonDecode(utf8.decode(bytes));
    } catch (_) {
      return null;
    }
  }
}

// ============================================================================
// TICKETS (inquiries / messages)
// ============================================================================

class TicketResult {
  final bool ok;
  final String? ticketNo;
  final String? message;
  final String? code;

  const TicketResult({
    required this.ok,
    this.ticketNo,
    this.message,
    this.code,
  });

  bool get isUnauthorized => code == 'unauthorized';
  bool get isRoleBlocked => code == 'role_not_allowed';
  bool get isClosed => code == 'closed';
  bool get isNetwork => code == 'network';
}

class TicketSummary {
  final String ticketNo;
  final String topic;
  final String topicLabel;
  final String subject;
  final String status;
  final String statusLabel;
  final String source; // 'app' | 'chatbot'
  final String? closedBy; // 'user' | 'admin' | null
  final String? plotKey;
  final bool unread;
  final DateTime? createdAt;
  final DateTime? lastReplyAt;
  final DateTime? lastActivityAt;

  const TicketSummary({
    required this.ticketNo,
    required this.topic,
    required this.topicLabel,
    required this.subject,
    required this.status,
    required this.statusLabel,
    this.source = 'app',
    this.closedBy,
    this.plotKey,
    this.unread = false,
    this.createdAt,
    this.lastReplyAt,
    this.lastActivityAt,
  });

  bool get isClosed => status == 'closed';
  bool get fromChatbot => source == 'chatbot';

  /// Newest activity first in the inbox.
  DateTime get sortTime =>
      lastActivityAt ??
      lastReplyAt ??
      createdAt ??
      DateTime.fromMillisecondsSinceEpoch(0);

  factory TicketSummary.fromJson(Map<String, dynamic> j) {
    return TicketSummary(
      ticketNo: _clean(j['ticket_no']) ?? '',
      topic: _clean(j['topic']) ?? 'other',
      topicLabel: _clean(j['topic_label']) ?? '',
      subject: _clean(j['subject']) ?? '',
      status: _clean(j['status']) ?? 'open',
      statusLabel: _clean(j['status_label']) ?? '',
      source: _clean(j['source']) ?? 'app',
      closedBy: _clean(j['closed_by']),
      plotKey: _clean(j['plot_key']),
      unread: j['unread'] == true,
      createdAt: DateTime.tryParse(_clean(j['created_at']) ?? ''),
      lastReplyAt: DateTime.tryParse(_clean(j['last_reply_at']) ?? ''),
      lastActivityAt: DateTime.tryParse(_clean(j['last_activity_at']) ?? ''),
    );
  }
}

class TicketReplyItem {
  final int id;
  final String senderType; // 'user' | 'admin' | 'bot'
  final String senderName;
  final String message;
  final DateTime? createdAt;

  const TicketReplyItem({
    required this.id,
    required this.senderType,
    required this.senderName,
    required this.message,
    this.createdAt,
  });

  bool get fromStaff => senderType == 'admin';
  bool get fromBot => senderType == 'bot';

  factory TicketReplyItem.fromJson(Map<String, dynamic> j) {
    return TicketReplyItem(
      id: _asInt(j['id']) ?? 0,
      senderType: _clean(j['sender_type']) ?? 'user',
      senderName: _clean(j['sender_name']) ?? '',
      message: _clean(j['message']) ?? '',
      createdAt: DateTime.tryParse(_clean(j['created_at']) ?? ''),
    );
  }
}

class TicketThread {
  final TicketSummary ticket;
  final String message;
  final List<TicketReplyItem> replies;

  const TicketThread({
    required this.ticket,
    required this.message,
    required this.replies,
  });
}

class TicketApi {
  TicketApi._();

  static TicketResult _failure(http.Response res, dynamic body) {
    final map = body is Map ? body : const {};
    var code = map['code']?.toString();
    if (res.statusCode == 401) {
      code = 'unauthorized';
      AuthSession.signOut(); // token is no longer valid
    }
    return TicketResult(
      ok: false,
      code: code,
      message: map['error']?.toString() ?? 'Server returned ${res.statusCode}.',
    );
  }

  static const TicketResult _timeout = TicketResult(
    ok: false,
    code: 'network',
    message: 'Connection timed out. Please try again.',
  );
  static const TicketResult _offline = TicketResult(
    ok: false,
    code: 'network',
    message: 'No internet connection.',
  );

  /// Opens a new ticket. For a niche inquiry use topic 'plot_inquiry'
  /// and pass the plot key, e.g. 'CL1-C2-R3'.
  static Future<TicketResult> create({
    required String topic,
    String? subject,
    String message = '',
    String? plotKey,
    String? phone,
  }) async {
    try {
      final res = await http
          .post(
            ApiConfig.api('/api/tickets/'),
            headers: {
              ...AuthSession.authHeaders,
              'Content-Type': 'application/json',
            },
            body: jsonEncode({
              'topic': topic,
              if (subject != null && subject.isNotEmpty) 'subject': subject,
              'message': message,
              if (plotKey != null) 'plot_key': plotKey,
              if (phone != null && phone.isNotEmpty) 'phone': phone,
            }),
          )
          .timeout(ApiConfig.timeout);

      final body = RegistrationApi._decodeJson(res.bodyBytes);
      if (res.statusCode == 200 && body is Map && body['ok'] == true) {
        return TicketResult(
          ok: true,
          ticketNo: body['ticket_no']?.toString(),
          message: body['message']?.toString(),
        );
      }
      return _failure(res, body);
    } on TimeoutException {
      return _timeout;
    } on SocketException {
      return _offline;
    } catch (e) {
      if (kDebugMode) debugPrint('ticket create failed: $e');
      return const TicketResult(
        ok: false,
        code: 'unknown',
        message: 'Could not send your message.',
      );
    }
  }

  static Future<({List<TicketSummary> tickets, int unread, String? error})>
      list() async {
    try {
      final res = await http
          .get(ApiConfig.api('/api/tickets/'), headers: AuthSession.authHeaders)
          .timeout(ApiConfig.timeout);

      final body = RegistrationApi._decodeJson(res.bodyBytes);
      if (res.statusCode == 401) AuthSession.signOut();
      if (res.statusCode != 200 || body is! Map) {
        return (
          tickets: <TicketSummary>[],
          unread: 0,
          error: res.statusCode == 401
              ? 'Your session has expired. Please log in again.'
              : 'Could not load your messages.',
        );
      }

      final items = (body['tickets'] as List? ?? const [])
          .whereType<Map>()
          .map((m) => TicketSummary.fromJson(m.cast<String, dynamic>()))
          .toList()
        ..sort((a, b) => b.sortTime.compareTo(a.sortTime));
      return (tickets: items, unread: _asInt(body['unread']) ?? 0, error: null);
    } on TimeoutException {
      return (
        tickets: <TicketSummary>[],
        unread: 0,
        error: 'Connection timed out. Please try again.',
      );
    } on SocketException {
      return (
        tickets: <TicketSummary>[],
        unread: 0,
        error: 'No internet connection.',
      );
    } catch (e) {
      if (kDebugMode) debugPrint('ticket list failed: $e');
      return (
        tickets: <TicketSummary>[],
        unread: 0,
        error: 'Could not load your messages.',
      );
    }
  }

  /// The ticket and its conversation (staff notes are never included).
  static Future<TicketThread?> detail(String ticketNo) async {
    try {
      final res = await http
          .get(
            ApiConfig.api('/api/tickets/$ticketNo/'),
            headers: AuthSession.authHeaders,
          )
          .timeout(ApiConfig.timeout);

      if (res.statusCode == 401) AuthSession.signOut();
      final body = RegistrationApi._decodeJson(res.bodyBytes);
      if (res.statusCode != 200 || body is! Map<String, dynamic>) return null;

      return TicketThread(
        ticket: TicketSummary.fromJson(body),
        message: _clean(body['message']) ?? '',
        replies: (body['replies'] as List? ?? const [])
            .whereType<Map>()
            .map((m) => TicketReplyItem.fromJson(m.cast<String, dynamic>()))
            .toList(),
      );
    } catch (e) {
      if (kDebugMode) debugPrint('ticket detail failed: $e');
      return null;
    }
  }

  static Future<TicketResult> reply(String ticketNo, String message) async {
    try {
      final res = await http
          .post(
            ApiConfig.api('/api/tickets/$ticketNo/reply/'),
            headers: {
              ...AuthSession.authHeaders,
              'Content-Type': 'application/json',
            },
            body: jsonEncode({'message': message}),
          )
          .timeout(ApiConfig.timeout);

      final body = RegistrationApi._decodeJson(res.bodyBytes);
      if (res.statusCode == 200 && body is Map && body['ok'] == true) {
        return TicketResult(ok: true, ticketNo: ticketNo);
      }
      return _failure(res, body);
    } on TimeoutException {
      return _timeout;
    } on SocketException {
      return _offline;
    } catch (e) {
      if (kDebugMode) debugPrint('ticket reply failed: $e');
      return const TicketResult(
        ok: false,
        code: 'unknown',
        message: 'Could not send your reply.',
      );
    }
  }

  /// Saves the whole chatbot conversation for the staff (LIVE AGENT).
  /// transcript = [{'from': 'user'|'bot', 'text': '...'}, ...]
  static Future<TicketResult> liveAgent(
      List<Map<String, String>> transcript) async {
    try {
      final res = await http
          .post(
            ApiConfig.api('/api/tickets/live-agent/'),
            headers: {
              ...AuthSession.authHeaders,
              'Content-Type': 'application/json',
            },
            body: jsonEncode({'transcript': transcript}),
          )
          .timeout(ApiConfig.timeout);

      final body = RegistrationApi._decodeJson(res.bodyBytes);
      if (res.statusCode == 200 && body is Map && body['ok'] == true) {
        return TicketResult(
          ok: true,
          ticketNo: body['ticket_no']?.toString(),
          message: body['message']?.toString(),
        );
      }
      return _failure(res, body);
    } on TimeoutException {
      return _timeout;
    } on SocketException {
      return _offline;
    } catch (e) {
      if (kDebugMode) debugPrint('live agent failed: $e');
      return const TicketResult(
        ok: false,
        code: 'unknown',
        message: 'Could not reach our staff.',
      );
    }
  }

  /// The user closes their own ticket.
  static Future<TicketResult> close(String ticketNo) async {
    try {
      final res = await http
          .post(
            ApiConfig.api('/api/tickets/$ticketNo/close/'),
            headers: AuthSession.authHeaders,
          )
          .timeout(ApiConfig.timeout);

      final body = RegistrationApi._decodeJson(res.bodyBytes);
      if (res.statusCode == 200 && body is Map && body['ok'] == true) {
        return TicketResult(ok: true, ticketNo: ticketNo);
      }
      return _failure(res, body);
    } on TimeoutException {
      return _timeout;
    } on SocketException {
      return _offline;
    } catch (e) {
      if (kDebugMode) debugPrint('ticket close failed: $e');
      return const TicketResult(
        ok: false,
        code: 'unknown',
        message: 'Could not close the ticket.',
      );
    }
  }
}