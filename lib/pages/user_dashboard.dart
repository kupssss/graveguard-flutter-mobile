// ============================================================================
// user_dashboard.dart
// ============================================================================
import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../components/data.dart' show MemorialRepository;
import '../components/pathfinder.dart';
import '../components/route_search.dart';
import '../theme/app_theme.dart';
import 'grave_list.dart';
import 'history.dart';
import 'maps.dart';
import 'media.dart';
import 'vacancy.dart';

const String _kOfficePhone = '+63 (2) 8888 1234';
const String _kLeaseFee = '₱5,000.00';
const int _kLeaseYears = 5;
const String _kStaffNote =
    "Our staff isn't available right now, but they will surely answer your "
    "concern once they're available.";

enum _Role { visitor, reserve, manage }

_Role _roleFrom(String? raw) {
  final s = (raw ?? '').toLowerCase();
  if (s.contains('manage')) return _Role.manage;
  if (s.contains('reserve')) return _Role.reserve;
  return _Role.visitor;
}

// ----------------------------------------------------------------------------
// Models
// ----------------------------------------------------------------------------
class _Ev {
  const _Ev(this.day, this.month, this.year, this.title, this.time);
  final String day;
  final String month;
  final String year;
  final String title;
  final String time;

  static const Map<String, int> _m = {
    'JAN': 1,
    'FEB': 2,
    'MAR': 3,
    'APR': 4,
    'MAY': 5,
    'JUN': 6,
    'JUL': 7,
    'AUG': 8,
    'SEP': 9,
    'OCT': 10,
    'NOV': 11,
    'DEC': 12,
  };

  DateTime get date =>
      DateTime(int.parse(year), _m[month] ?? 1, int.parse(day));
}

class _Notable {
  const _Notable(this.name, this.years, this.role, this.image);
  final String name;
  final String years;
  final String role;
  final String image;
}

class _Step {
  const _Step(this.title, this.note);
  final String title;
  final String note;
}

/// A notification built from real data (events, lease, vacancies, request).
class _Notif {
  const _Notif({
    required this.id,
    required this.icon,
    required this.color,
    required this.title,
    required this.body,
    required this.time,
    this.info = false,
    this.action,
  });
  final String id;
  final IconData icon;
  final Color color;
  final String title;
  final String body;
  final String time;

  /// Info items are already "read" (status updates, not alerts).
  final bool info;
  final VoidCallback? action;
}

/// A vacant niche parsed from the plot key (CL1-C2-R3).
class _Vac {
  const _Vac(this.key, this.cluster, this.column, this.row);
  final String key;
  final int cluster;
  final int column;
  final int row;
  String get label => 'Cluster $cluster · Column $column · Row $row';
}

class _RepoStats {
  _RepoStats(this.occupied, this.vacant, this.clusters, this.byCluster);
  final int occupied;
  final List<_Vac> vacant;
  final Set<int> clusters;
  final Map<int, int> byCluster;
}

class _ChatMsg {
  const _ChatMsg(this.text, {this.mine = false, this.staffNote = false});
  final String text;
  final bool mine;
  final bool staffNote;
}

class _Faq {
  const _Faq(this.keys, this.answer);
  final List<String> keys;
  final String Function() answer;
}

// ----------------------------------------------------------------------------
// Shared content (same data the Home page shows)
// ----------------------------------------------------------------------------
const List<String> _announcements = [
  'Simbang Gabi masses begin Dec 16 at the Main Chapel, 5:00 AM. Families and visitors are welcome.',
  'Candlelight Remembrance for families: Dec 20, 5:30 PM at the North Grounds. Please bring your own candles.',
  'Heritage Walking Tour: Dec 12, 9:00 AM at Gate 2. Open to all visitors.',
  'Extended visiting hours on Dec 24 and Dec 31: 6 AM to 8 PM. Gates close promptly at closing time.',
  'Map updated: new columns registered in Cluster G. Open the Map to see the latest layout.',
];

const List<_Ev> _events = [
  _Ev('01', 'DEC', '2026', 'Advent Memorial Mass', '6:00 AM · Main Chapel'),
  _Ev('06', 'DEC', '2026', 'Volunteer Grounds Cleanup', '8:00 AM · Cluster A'),
  _Ev('08', 'DEC', '2026', 'Immaculate Conception Mass',
      '6:30 AM · Main Chapel'),
  _Ev('12', 'DEC', '2026', 'Heritage Walking Tour', '9:00 AM · Gate 2'),
  _Ev('16', 'DEC', '2026', 'Simbang Gabi Opening Mass',
      '5:00 AM · Main Chapel'),
  _Ev('20', 'DEC', '2026', 'Candlelight Remembrance',
      '5:30 PM · North Grounds'),
  _Ev('24', 'DEC', '2026', 'Christmas Eve Blessing of Graves',
      '4:00 PM · Main Chapel'),
  _Ev('30', 'DEC', '2026', 'Rizal Day Wreath-Laying',
      '8:00 AM · Heroes\' Section'),
  _Ev('31', 'DEC', '2026', 'Year-End Thanksgiving Prayer',
      '5:00 PM · Main Chapel'),
  _Ev('10', 'JAN', '2027', 'Heritage Photo Exhibit',
      '9:00 AM · Main Chapel Hall'),
];

const List<_Notable> _notables = [
  _Notable('Elpidio Quirino', '1890 – 1956', '6th President of the Philippines',
      'assets/images/notable_1.jpg'),
  _Notable('Lope K. Santos', '1879 – 1963',
      'Novelist · Father of Filipino Grammar', 'assets/images/notable_2.jpg'),
  _Notable('Lucrecia Kasilag', '1918 – 2008', 'National Artist for Music',
      'assets/images/notable_3.jpg'),
  _Notable('Espiridiona Bonifacio', '1875 – 1956',
      'Revolutionary · Sister of Andrés Bonifacio',
      'assets/images/notable_4.jpg'),
  _Notable('Ramon Bagatsing', '1916 – 2006', 'Longest-serving Mayor of Manila',
      'assets/images/notable_5.jpg'),
  _Notable('Paraluman', '1923 – 2009', 'Actress of the 1950s',
      'assets/images/notable_6.jpg'),
];

// ----------------------------------------------------------------------------
// Page
// ----------------------------------------------------------------------------
class UserDashboardPage extends StatefulWidget {
  const UserDashboardPage({super.key, this.user, this.purpose});

  /// LoginResult.user
  final Map<String, dynamic>? user;

  /// Optional override ('visitor' | 'reserve' | 'manage').
  final String? purpose;

  @override
  State<UserDashboardPage> createState() => _UserDashboardPageState();
}

class _UserDashboardPageState extends State<UserDashboardPage>
    with TickerProviderStateMixin {
  late final _Role _role =
      _roleFrom(widget.purpose ?? widget.user?['purpose']?.toString());

  late final AnimationController _entrance;
  late final Animation<double> _fade;
  late final Animation<Offset> _slide;
  late final AnimationController _flame;

  final DateTime _now = DateTime.now();

  bool _candleLit = false;
  int _candlesLit = 0;
  bool _showAllAnnouncements = false;

  // notifications
  final Set<String> _readNotifs = {};

  // vacant plots (reserve)
  final GlobalKey _vacKey = GlobalKey();
  int? _vacFilter;
  bool _vacFilterTouched = false;
  int _vacShown = 6;

  // chat
  final List<_ChatMsg> _chat = [];
  final ValueNotifier<int> _chatTick = ValueNotifier<int>(0);
  bool _typing = false;
  Timer? _replyTimer;

  // cached repository numbers
  int _statsVersion = -1;
  _RepoStats _statsCache =
      _RepoStats(0, const [], const <int>{}, const <int, int>{});

  // ---- identity -------------------------------------------------------------
  String? _str(String key) {
    final v = widget.user?[key]?.toString().trim();
    return (v == null || v.isEmpty || v == 'null') ? null : v;
  }

  Map<String, dynamic>? _map(String key) {
    final v = widget.user?[key];
    if (v is Map) return Map<String, dynamic>.from(v);
    return null;
  }

  String? get _email => _str('email');
  String? get _mobile => _str('mobile');

  String get _userName {
    final full = _str('full_name');
    if (full != null) return full;

    final first = _str('first_name');
    final last = _str('last_name');
    final joined = [if (first != null) first, if (last != null) last].join(' ');
    if (joined.isNotEmpty) return joined;

    final plain = _str('name');
    if (plain != null) return plain;

    final mail = _email;
    if (mail != null && mail.contains('@')) {
      final local = mail.split('@').first;
      final words = local
          .split(RegExp(r'[._\-+]+'))
          .where((w) => w.isNotEmpty)
          .map((w) => w[0].toUpperCase() + w.substring(1))
          .toList();
      if (words.isNotEmpty) return words.join(' ');
    }
    return 'Guest';
  }

  bool get _isGuest => _userName == 'Guest';

  List<String> get _nameParts =>
      _userName.split(RegExp(r'\s+')).where((s) => s.isNotEmpty).toList();
  String get _firstName => _str('first_name') ?? _nameParts.first;
  String get _lastName =>
      _str('last_name') ?? (_nameParts.length > 1 ? _nameParts.last : '');
  String get _family => _lastName.isEmpty ? 'Your family' : '$_lastName Family';
  String get _initials {
    final a = _firstName.isEmpty ? '?' : _firstName[0];
    final b = _lastName.isEmpty ? '' : _lastName[0];
    return (a + b).toUpperCase();
  }

  String get _roleLabel {
    switch (_role) {
      case _Role.visitor:
        return 'Visitor';
      case _Role.reserve:
        return 'Plot reservation';
      case _Role.manage:
        return 'Family grave manager';
    }
  }

  String? get _reference => _str('reference_no');
  bool get _isVisitor => _role == _Role.visitor;

  // ---- real linked records (from login response) -------------------------------
  Map<String, dynamic>? get _grave => _map('grave');
  Map<String, dynamic>? get _deceased => _map('deceased');

  String? _g(Map<String, dynamic>? m, String key) {
    final v = m?[key]?.toString().trim();
    return (v == null || v.isEmpty || v == 'null') ? null : v;
  }

  String? _yearOf(String? s) {
    if (s == null) return null;
    final m = RegExp(r'(\d{4})').firstMatch(s);
    return m?.group(1);
  }

  String _yearsOf(Map<String, dynamic> rec) {
    final b = _yearOf(_g(rec, 'birth_date'));
    final d = _yearOf(_g(rec, 'death_date'));
    if (b == null && d == null) return '';
    return '${b ?? '?'} – ${d ?? '?'}';
  }

  String _locationOf(Map<String, dynamic> rec) {
    final cl = _g(rec, 'cluster');
    final col = _g(rec, 'column');
    final row = _g(rec, 'row');
    final parts = <String>[
      if (cl != null)
        (cl.toLowerCase().startsWith('cluster') ? cl : 'Cluster $cl'),
      if (col != null) 'Column $col',
      if (row != null) 'Row $row',
    ];
    return parts.isEmpty ? 'Location not recorded' : parts.join(' · ');
  }

  String _title(String s) => s
      .replaceAll('_', ' ')
      .split(' ')
      .where((w) => w.isNotEmpty)
      .map((w) => w[0].toUpperCase() + w.substring(1).toLowerCase())
      .join(' ');

  /// Model values: active | expiring | critical | vacant
  Color _leaseColor(String? status) {
    switch ((status ?? '').toLowerCase()) {
      case 'active':
        return const Color(0xFF2E9E6B);
      case 'expiring':
        return const Color(0xFFE0A100);
      case 'critical':
        return AppColors.accentRed;
      default:
        return AppColors.navy;
    }
  }

  String? _niceDate(String? iso) {
    if (iso == null) return null;
    final d = DateTime.tryParse(iso);
    if (d == null) return null;
    const m = [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec'
    ];
    final l = d.toLocal();
    return '${m[l.month - 1]} ${l.day}, ${l.year}';
  }

  // ---- lifecycle --------------------------------------------------------------
  @override
  void initState() {
    super.initState();

    if (kDebugMode) {
      debugPrint('UserDashboard user=${widget.user} purpose=${widget.purpose}');
      if (widget.user == null) {
        debugPrint('UserDashboard: no user was passed in. Navigate with '
            'UserDashboardPage(user: result.user).');
      } else if (_role == _Role.manage && _grave == null) {
        debugPrint('UserDashboard: manage account but no "grave" in user map.');
      }
    }

    _entrance = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 800),
    );
    _fade = CurvedAnimation(parent: _entrance, curve: Curves.easeOut);
    _slide = Tween<Offset>(
      begin: const Offset(0, 0.05),
      end: Offset.zero,
    ).animate(CurvedAnimation(parent: _entrance, curve: Curves.easeOutCubic));
    _entrance.forward();

    _flame = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1800),
    )..repeat();

    _chat.add(_ChatMsg(
      'Hi $_firstName! I\'m the GraveGuard assistant. I can answer common '
      'questions about visiting hours, leases, payments, reservations and '
      'finding a grave. Pick a question below or type your own.',
    ));

    MemorialRepository.version.addListener(_onData);
    MemorialRepository.loading.addListener(_onData);
    _syncRecords();
  }

  /// Show the cached copy first, then always refresh from the server so the
  /// vacant plot list is complete and current.
  Future<void> _syncRecords() async {
    if (!MemorialRepository.hasData) {
      await MemorialRepository.loadFromCache();
    }
    await MemorialRepository.load();
  }

  void _onData() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    MemorialRepository.version.removeListener(_onData);
    MemorialRepository.loading.removeListener(_onData);
    _replyTimer?.cancel();
    _chatTick.dispose();
    _entrance.dispose();
    _flame.dispose();
    super.dispose();
  }

  // ---- repository numbers (cached per data version) ------------------------------
  _RepoStats get _stats {
    final v = MemorialRepository.version.value;
    if (v == _statsVersion) return _statsCache;

    final re = RegExp(r'^CL(\d+)-C(\d+)-R(\d+)$');
    var occupied = 0;
    final vacant = <_Vac>[];
    final clusters = <int>{};
    final by = <int, int>{};

    for (final r in MemorialRepository.allRecords) {
      final k = r.key;
      final m = k == null ? null : re.firstMatch(k);
      final c = m == null ? 0 : int.parse(m.group(1)!);
      if (c > 0) clusters.add(c);

      if (r.isOccupied) {
        occupied++;
        continue;
      }
      if (r.isReserved || m == null) continue;

      vacant.add(_Vac(
          k!, c, int.parse(m.group(2)!), int.parse(m.group(3)!)));
      by[c] = (by[c] ?? 0) + 1;
    }

    vacant.sort((a, b) {
      final c = a.cluster.compareTo(b.cluster);
      if (c != 0) return c;
      final col = a.column.compareTo(b.column);
      if (col != 0) return col;
      return a.row.compareTo(b.row);
    });

    _statsCache = _RepoStats(occupied, vacant, clusters, by);
    _statsVersion = v;
    return _statsCache;
  }

  int? get _prefCluster {
    final s = _str('preferred_cluster');
    return s == null ? null : int.tryParse(s);
  }

  int? get _activeVacFilter {
    if (_vacFilterTouched) return _vacFilter;
    final p = _prefCluster;
    if (p != null && (_stats.byCluster[p] ?? 0) > 0) return p;
    return null;
  }

  bool get _isOpenNow => _now.hour >= 6 && _now.hour < 20;

  List<_Ev> get _upcoming {
    final today = DateTime(_now.year, _now.month, _now.day);
    return _events.where((e) => !e.date.isBefore(today)).toList();
  }

  String _fmt(int n) => n >= 1000 ? '${(n / 1000).toStringAsFixed(1)}k' : '$n';

  String _greeting() {
    final h = _now.hour;
    if (h < 12) return 'Good morning';
    if (h < 18) return 'Good afternoon';
    return 'Good evening';
  }

  // ---- notifications (all computed from real data) --------------------------------
  List<_Notif> get _notifs {
    if (_isVisitor) return const [];

    final today = DateTime(_now.year, _now.month, _now.day);
    final urgent = <_Notif>[];
    final actions = <_Notif>[];
    final events = <_Notif>[];
    final info = <_Notif>[];

    if (_role == _Role.manage) {
      final g = _grave;
      if (g == null) {
        urgent.add(_Notif(
          id: 'no-grave',
          icon: Icons.link_off_rounded,
          color: AppColors.accentRed,
          title: 'No grave linked yet',
          body: 'Your account is approved but no grave record is connected '
              'to it. Contact the Records Office.',
          time: 'Account',
          action: _showContact,
        ));
      } else {
        final name = _g(g, 'name') ?? 'your family grave';
        final lease = _g(g, 'lease_status');
        final left = _g(g, 'time_left_label');
        final termLabel = _g(g, 'lease_term_label');
        final renewalDue = g['renewal_due'] == true;
        final end = DateTime.tryParse(_g(g, 'lease_end_date') ?? '');
        final endNice = _niceDate(_g(g, 'lease_end_date'));
        final daysLeft = end?.difference(today).inDays;

        if (renewalDue) {
          urgent.add(_Notif(
            id: 'lease-renewal-due',
            icon: Icons.event_repeat_rounded,
            color: AppColors.accentRed,
            title: 'Renewal payment is due',
            body: '$name · ${termLabel ?? 'Current lease'} has no payment '
                'recorded yet. Contact the Records Office to renew.',
            time: left ?? 'Now',
            action: _showRenewHelp,
          ));
        } else if (lease == 'critical') {
          urgent.add(_Notif(
            id: 'lease-critical',
            icon: Icons.warning_amber_rounded,
            color: AppColors.accentRed,
            title: 'Lease is critical',
            body: '$name · ${left ?? 'Lease is ending soon'}. Contact the '
                'Records Office to renew.',
            time: left ?? 'Now',
            action: _showRenewHelp,
          ));
        } else if (lease == 'expiring') {
          urgent.add(_Notif(
            id: 'lease-expiring',
            icon: Icons.hourglass_bottom_rounded,
            color: const Color(0xFFE0A100),
            title: 'Lease is expiring',
            body: '$name · ${left ?? 'Lease is running low'}. Plan your '
                'renewal with the Records Office.',
            time: left ?? 'Soon',
            action: _showRenewHelp,
          ));
        }

        if (!renewalDue &&
            lease != 'critical' &&
            daysLeft != null &&
            daysLeft >= 0 &&
            daysLeft <= 90) {
          actions.add(_Notif(
            id: 'lease-window-${_g(g, 'lease_end_date')}',
            icon: Icons.event_available_outlined,
            color: AppColors.navy,
            title: 'Renewal window is open',
            body: 'Lease ends ${endNice ?? 'soon'}. A payment made now counts '
                'for the next term.',
            time: '$daysLeft days left',
            action: _showRenewHelp,
          ));
        }

        if (lease == 'active') {
          info.add(_Notif(
            id: 'lease-ok-${_g(g, 'lease_end_date')}',
            icon: Icons.check_circle_outline_rounded,
            color: const Color(0xFF2E9E6B),
            title: 'Lease is active',
            body: '$name${endNice == null ? '' : ' · ends $endNice'}'
                '${left == null ? '' : ' · $left'}.',
            time: 'Lease',
            info: true,
          ));
        }
      }
    }

    if (_role == _Role.reserve) {
      final s = _stats;
      final has = MemorialRepository.hasData;
      final pref = _prefCluster;
      final payLabel = _g(widget.user, 'payment_method_label');

      if (has) {
        if (pref != null) {
          final n = s.byCluster[pref] ?? 0;
          if (n > 0) {
            actions.add(_Notif(
              id: 'vac-pref-$pref-$n',
              icon: Icons.add_location_alt_outlined,
              color: const Color(0xFF2E9E6B),
              title: '$n vacant niches in Cluster $pref',
              body: 'Your preferred cluster has available plots. Tap to browse.',
              time: 'Available',
              action: () => _push(const VacancyPage()),
            ));
          } else {
            actions.add(_Notif(
              id: 'vac-pref-$pref-none-${s.vacant.length}',
              icon: Icons.add_location_alt_outlined,
              color: AppColors.accentRed,
              title: 'No vacant niches in Cluster $pref',
              body: 'Other clusters have ${s.vacant.length} vacant niches. '
                  'Tap to browse them.',
              time: 'Available',
              action: () => _push(const VacancyPage()),
            ));
          }
        } else if (s.vacant.isNotEmpty) {
          actions.add(_Notif(
            id: 'vac-total-${s.vacant.length}',
            icon: Icons.add_location_alt_outlined,
            color: const Color(0xFF2E9E6B),
            title: '${s.vacant.length} vacant niches available',
            body: 'Browse the available plots and note the one you prefer.',
            time: 'Available',
            action: () => _push(const VacancyPage()),
          ));
        }
      }

      urgent.add(_Notif(
        id: 'payment-next',
        icon: Icons.payments_outlined,
        color: AppColors.accentRed,
        title: 'Next step: payment and plot assignment',
        body: 'The Records Office confirms payment'
            '${payLabel == null ? '' : ' ($payLabel)'} and assigns your plot. '
            'Call $_kOfficePhone.',
        time: 'Request',
        action: _showContact,
      ));

      final submitted = _niceDate(_str('created_at'));
      info.add(_Notif(
        id: 'req-submitted',
        icon: Icons.assignment_turned_in_outlined,
        color: AppColors.navy,
        title: 'Request submitted',
        body: '${_reference ?? 'Your request'}'
            '${submitted == null ? '' : ' · $submitted'}',
        time: 'Request',
        info: true,
      ));
      info.add(const _Notif(
        id: 'docs-verified',
        icon: Icons.verified_outlined,
        color: Color(0xFF2E9E6B),
        title: 'Documents verified',
        body: 'Your ID and request were approved by the Records Office.',
        time: 'Request',
        info: true,
      ));
    }

    for (final e in _upcoming) {
      final d = e.date.difference(today).inDays;
      if (d > 14) break;
      events.add(_Notif(
        id: 'ev-${e.year}-${e.month}-${e.day}-${e.title}',
        icon: Icons.event_rounded,
        color: d <= 1 ? AppColors.accentRed : AppColors.navy,
        title: d == 0
            ? 'Today: ${e.title}'
            : d == 1
                ? 'Tomorrow: ${e.title}'
                : '${e.title} · in $d days',
        body: '${e.month} ${e.day}, ${e.year} · ${e.time}',
        time: d == 0
            ? 'Today'
            : d == 1
                ? 'Tomorrow'
                : 'In $d days',
        action: () => _showEvent(e),
      ));
    }

    return [...urgent, ...actions, ...events, ...info];
  }

  bool _isUnread(_Notif n) => !n.info && !_readNotifs.contains(n.id);
  int get _unreadNotifs => _notifs.where(_isUnread).length;

  void _openNotif(_Notif n) {
    setState(() => _readNotifs.add(n.id));
    n.action?.call();
  }

  // ---- helpers ------------------------------------------------------------------
  void _toast(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          backgroundColor: AppColors.navy,
          content: Text(msg),
        ),
      );
  }

  void _push(Widget page) {
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => page));
  }

  void _openMapsWithHit(SearchHit hit) {
    FocusManager.instance.primaryFocus?.unfocus();
    _push(MapsPage(initialHit: hit));
  }

  Future<void> _refresh() async {
    await MemorialRepository.load();
    if (!mounted) return;
    final err = MemorialRepository.error.value;
    _toast(err ?? 'You are up to date.');
  }

  void _signOut() {
    Navigator.of(context).popUntil((r) => r.isFirst);
  }

  void _scrollToVacancy() {
    final ctx = _vacKey.currentContext;
    if (ctx == null) return;
    Scrollable.ensureVisible(
      ctx,
      duration: const Duration(milliseconds: 450),
      curve: Curves.easeOutCubic,
      alignment: 0.15,
    );
  }

  Widget _grabber() => Container(
        width: 40,
        height: 4,
        decoration: BoxDecoration(
          color: AppColors.navy.withOpacity(0.2),
          borderRadius: BorderRadius.circular(2),
        ),
      );

  Widget _panel({
    required Widget child,
    EdgeInsets padding = const EdgeInsets.all(16),
  }) {
    return Container(
      width: double.infinity,
      padding: padding,
      decoration: BoxDecoration(
        color: AppColors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.navy.withOpacity(0.08)),
      ),
      child: child,
    );
  }

  Widget _section(String title, Widget child, {double top = 26}) {
    return Padding(
      padding: EdgeInsets.fromLTRB(20, top, 20, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _SectionTitle(title),
          const SizedBox(height: 12),
          child,
        ],
      ),
    );
  }

  Widget _infoNote(String text) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.navy.withOpacity(0.05),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(Icons.info_outline_rounded,
              size: 16, color: AppColors.navy),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              text,
              style: const TextStyle(
                  color: AppColors.navy,
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  height: 1.4),
            ),
          ),
        ],
      ),
    );
  }

  void _showInfo({
    required IconData icon,
    required String title,
    required List<String> points,
  }) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (sheetCtx) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(24, 14, 24, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(child: _grabber()),
              const SizedBox(height: 20),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: AppColors.navy.withOpacity(0.08),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Icon(icon, color: AppColors.navy, size: 26),
              ),
              const SizedBox(height: 16),
              Text(title,
                  style: const TextStyle(
                      color: AppColors.navy,
                      fontSize: 21,
                      fontWeight: FontWeight.w900)),
              const SizedBox(height: 12),
              for (int i = 0; i < points.length; i++)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('0${i + 1}',
                          style: const TextStyle(
                              color: AppColors.accentRed,
                              fontSize: 11,
                              fontWeight: FontWeight.w900,
                              letterSpacing: 1.5)),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(points[i],
                            style: const TextStyle(
                                color: AppColors.textDark,
                                fontSize: 13.5,
                                height: 1.45)),
                      ),
                    ],
                  ),
                ),
              const SizedBox(height: 12),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: () => Navigator.of(sheetCtx).pop(),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.navy,
                    foregroundColor: AppColors.white,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  child: const Text('Got it',
                      style: TextStyle(fontWeight: FontWeight.w800)),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // --------------------------------------------------------------------------
  // Actions
  // --------------------------------------------------------------------------
  void _showContact() {
    final plot = _g(_grave, 'key');
    _showInfo(
      icon: Icons.headset_mic_outlined,
      title: 'Contact the Records Office',
      points: [
        'Call $_kOfficePhone, daily 6 AM – 8 PM.',
        if (_reference != null) 'Quote your reference number: $_reference.',
        if (plot != null) 'Mention your plot key: $plot.',
      ],
    );
  }

  void _showRenewHelp() {
    final plot = _g(_grave, 'key');
    _showInfo(
      icon: Icons.event_repeat_rounded,
      title: 'Renew a lease',
      points: [
        'Call the Records Office at $_kOfficePhone, daily 6 AM – 8 PM.',
        'Give your reference number${_reference == null ? '' : ' ($_reference)'}'
            '${plot == null ? '' : ' and plot key $plot'}.',
        'The office confirms the renewal fee ($_kLeaseFee per '
            '$_kLeaseYears-year term) and how you can pay.',
      ],
    );
  }

  void _lightCandle() {
    final g = _grave;
    if (_candleLit || g == null) return;
    setState(() {
      _candleLit = true;
      _candlesLit++;
    });
    _toast('Candle lit for ${_g(g, 'name') ?? 'your loved one'}.');
  }

  void _showVacantDetails(_Vac v) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (sheetCtx) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(24, 14, 24, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(child: _grabber()),
              const SizedBox(height: 20),
              const Text('VACANT NICHE',
                  style: TextStyle(
                      color: Color(0xFF2E9E6B),
                      fontSize: 11.5,
                      fontWeight: FontWeight.w900,
                      letterSpacing: 2)),
              const SizedBox(height: 6),
              Text(v.key,
                  style: const TextStyle(
                      color: AppColors.navy,
                      fontSize: 24,
                      fontWeight: FontWeight.w900)),
              const SizedBox(height: 14),
              _detailRow(Icons.layers_outlined, 'Cluster', '${v.cluster}'),
              _detailRow(Icons.view_column_outlined, 'Column', '${v.column}'),
              _detailRow(Icons.table_rows_outlined, 'Row', '${v.row}'),
              _detailRow(Icons.verified_outlined, 'Status', 'Vacant'),
              _detailRow(Icons.sell_outlined, 'Lease fee',
                  '$_kLeaseFee · $_kLeaseYears years'),
              const SizedBox(height: 12),
              _infoNote('The Records Office confirms availability and assigns '
                  'your plot. Quote this plot key when you call.'),
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: ElevatedButton.icon(
                      onPressed: () {
                        Navigator.of(sheetCtx).pop();
                        _push(const MapsPage());
                      },
                      icon: const Icon(Icons.near_me_outlined, size: 18),
                      label: const Text('Find on map',
                          style: TextStyle(fontWeight: FontWeight.w800)),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.navy,
                        foregroundColor: AppColors.white,
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  OutlinedButton(
                    onPressed: () {
                      Navigator.of(sheetCtx).pop();
                      _showInfo(
                        icon: Icons.add_location_alt_outlined,
                        title: 'Reserve ${v.key}',
                        points: [
                          'Note this plot key: ${v.key} (${v.label}).',
                          'Call the Records Office at $_kOfficePhone'
                              '${_reference == null ? '' : ' and quote $_reference'}.',
                          'Staff confirm availability, then tell you how to '
                              'pay the lease fee of $_kLeaseFee per '
                              '$_kLeaseYears-year term.',
                        ],
                      );
                    },
                    style: OutlinedButton.styleFrom(
                      foregroundColor: AppColors.navy,
                      side: BorderSide(color: AppColors.navy.withOpacity(0.2)),
                      padding: const EdgeInsets.symmetric(
                          vertical: 14, horizontal: 16),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    child: const Text('How to reserve',
                        style: TextStyle(fontWeight: FontWeight.w800)),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _showRecordDetails(Map<String, dynamic> rec) {
    final name = _g(rec, 'name') ?? 'Unnamed record';
    final years = _yearsOf(rec);
    final quote = _g(rec, 'quote');
    final birth = _g(rec, 'birth_date');
    final death = _g(rec, 'death_date');
    final leaseStatus = _g(rec, 'lease_status');
    final leaseYears = _g(rec, 'lease_years');
    final key = _g(rec, 'key');

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (sheetCtx) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(24, 14, 24, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(child: _grabber()),
              const SizedBox(height: 20),
              Text(name,
                  style: const TextStyle(
                      color: AppColors.navy,
                      fontSize: 22,
                      fontWeight: FontWeight.w900)),
              if (years.isNotEmpty) ...[
                const SizedBox(height: 4),
                Text(years,
                    style: const TextStyle(
                        color: AppColors.textMuted, fontSize: 13)),
              ],
              const SizedBox(height: 18),
              if (key != null) _detailRow(Icons.tag_rounded, 'Plot key', key),
              _detailRow(Icons.place_outlined, 'Location', _locationOf(rec)),
              if (birth != null) _detailRow(Icons.cake_outlined, 'Born', birth),
              if (death != null) _detailRow(Icons.event_outlined, 'Died', death),
              if (leaseStatus != null)
                _detailRow(
                    Icons.verified_outlined, 'Lease', _title(leaseStatus)),
              if (leaseYears != null)
                _detailRow(Icons.timelapse_rounded, 'Lease term',
                    '$leaseYears years'),
              if (quote != null) ...[
                const SizedBox(height: 10),
                Text('“$quote”',
                    style: const TextStyle(
                        color: AppColors.textDark,
                        fontSize: 13.5,
                        fontStyle: FontStyle.italic,
                        height: 1.5)),
              ],
              const SizedBox(height: 16),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton.icon(
                  onPressed: () {
                    Navigator.of(sheetCtx).pop();
                    _push(const MapsPage());
                  },
                  icon: const Icon(Icons.near_me_outlined, size: 18),
                  label: const Text('Find on map',
                      style: TextStyle(fontWeight: FontWeight.w800)),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.navy,
                    foregroundColor: AppColors.white,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _showNotable(_Notable n) {
    showModalBottomSheet(
      context: context,
      backgroundColor: AppColors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (sheetCtx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 14, 24, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(child: _grabber()),
              const SizedBox(height: 20),
              Row(
                children: [
                  Container(
                    width: 64,
                    height: 64,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: AppColors.lightBlueGray,
                      border: Border.all(color: AppColors.accentRed, width: 2),
                    ),
                    child: ClipOval(
                      child: Image.asset(
                        n.image,
                        fit: BoxFit.cover,
                        errorBuilder: (_, __, ___) => Icon(
                          Icons.person_outline,
                          color: AppColors.navy.withOpacity(0.4),
                          size: 30,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(n.name,
                            style: const TextStyle(
                                color: AppColors.navy,
                                fontSize: 19,
                                fontWeight: FontWeight.w900)),
                        const SizedBox(height: 2),
                        Text(n.years,
                            style: const TextStyle(
                                color: AppColors.textMuted, fontSize: 12.5)),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              Text(n.role,
                  style: const TextStyle(
                      color: AppColors.accentRed,
                      fontSize: 13,
                      fontWeight: FontWeight.w800)),
              const SizedBox(height: 18),
              Row(
                children: [
                  Expanded(
                    child: ElevatedButton.icon(
                      onPressed: () {
                        Navigator.of(sheetCtx).pop();
                        _push(const MapsPage());
                      },
                      icon: const Icon(Icons.near_me_outlined, size: 18),
                      label: const Text('Find on map',
                          style: TextStyle(fontWeight: FontWeight.w800)),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.navy,
                        foregroundColor: AppColors.white,
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  OutlinedButton(
                    onPressed: () {
                      Navigator.of(sheetCtx).pop();
                      _push(const HistoryPage());
                    },
                    style: OutlinedButton.styleFrom(
                      foregroundColor: AppColors.navy,
                      side: BorderSide(color: AppColors.navy.withOpacity(0.2)),
                      padding: const EdgeInsets.symmetric(
                          vertical: 14, horizontal: 16),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    child: const Text('History',
                        style: TextStyle(fontWeight: FontWeight.w800)),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _showEvent(_Ev e) {
    showModalBottomSheet(
      context: context,
      backgroundColor: AppColors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (sheetCtx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 14, 24, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(child: _grabber()),
              const SizedBox(height: 20),
              Text('${e.month} ${e.day}, ${e.year}',
                  style: const TextStyle(
                      color: AppColors.accentRed,
                      fontSize: 12,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 2)),
              const SizedBox(height: 6),
              Text(e.title,
                  style: const TextStyle(
                      color: AppColors.navy,
                      fontSize: 22,
                      fontWeight: FontWeight.w900)),
              const SizedBox(height: 10),
              Row(
                children: [
                  const Icon(Icons.schedule,
                      size: 16, color: AppColors.textMuted),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(e.time,
                        style: const TextStyle(
                            color: AppColors.textMuted, fontSize: 14)),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              const Text(
                'All are welcome. Please arrive 15 minutes early for seating.',
                style: TextStyle(
                    color: AppColors.textDark, fontSize: 13.5, height: 1.5),
              ),
              const SizedBox(height: 22),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: () => Navigator.of(sheetCtx).pop(),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.navy,
                    foregroundColor: AppColors.white,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  child: const Text('Got it',
                      style: TextStyle(fontWeight: FontWeight.w800)),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _showAllEvents() {
    final events = _upcoming;
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (sheetCtx) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.85,
        minChildSize: 0.5,
        maxChildSize: 0.95,
        builder: (_, scroll) => Column(
          children: [
            const SizedBox(height: 12),
            _grabber(),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 8, 8),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const _SectionTitle('UPCOMING EVENTS'),
                        const SizedBox(height: 4),
                        Padding(
                          padding: const EdgeInsets.only(left: 12),
                          child: Text('${events.length} events scheduled',
                              style: const TextStyle(
                                  color: AppColors.textMuted,
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w600)),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.of(sheetCtx).pop(),
                    icon: const Icon(Icons.close, color: AppColors.navy),
                  ),
                ],
              ),
            ),
            Expanded(
              child: events.isEmpty
                  ? const Center(
                      child: Text('No upcoming events right now.',
                          style: TextStyle(
                              color: AppColors.textMuted, fontSize: 13)))
                  : ListView.separated(
                      controller: scroll,
                      padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
                      itemCount: events.length,
                      separatorBuilder: (_, __) => const SizedBox(height: 10),
                      itemBuilder: (_, i) => _EventTile(
                        event: events[i],
                        onTap: () => _showEvent(events[i]),
                      ),
                    ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _detailRow(IconData icon, String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        children: [
          Icon(icon, size: 18, color: AppColors.navy),
          const SizedBox(width: 12),
          Text(label,
              style: const TextStyle(
                  color: AppColors.textMuted,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600)),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              value,
              textAlign: TextAlign.right,
              style: const TextStyle(
                color: AppColors.textDark,
                fontSize: 13,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
  }

  // --------------------------------------------------------------------------
  // Notifications sheet
  // --------------------------------------------------------------------------
  void _showNotifications() {
    if (_isVisitor) return;
    bool onlyUnread = false;
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (sheetCtx) => StatefulBuilder(
        builder: (ctx, setSheet) {
          final all = _notifs;
          final list = all.where((n) => !onlyUnread || _isUnread(n)).toList();
          final unread = all.where(_isUnread).length;
          return DraggableScrollableSheet(
            expand: false,
            initialChildSize: 0.85,
            minChildSize: 0.5,
            maxChildSize: 0.95,
            builder: (_, scroll) => Column(
              children: [
                const SizedBox(height: 12),
                _grabber(),
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 14, 8, 4),
                  child: Row(
                    children: [
                      const Expanded(child: _SectionTitle('NOTIFICATIONS')),
                      TextButton(
                        onPressed: unread == 0
                            ? null
                            : () {
                                setState(() => _readNotifs
                                    .addAll(all.map((n) => n.id)));
                                setSheet(() {});
                              },
                        child: const Text('Mark all read',
                            style: TextStyle(
                                fontSize: 12, fontWeight: FontWeight.w800)),
                      ),
                      IconButton(
                        onPressed: () => Navigator.of(sheetCtx).pop(),
                        icon: const Icon(Icons.close, color: AppColors.navy),
                      ),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 4, 20, 10),
                  child: Row(
                    children: [
                      _FilterPill(
                        label: 'All',
                        selected: !onlyUnread,
                        onTap: () => setSheet(() => onlyUnread = false),
                      ),
                      const SizedBox(width: 8),
                      _FilterPill(
                        label: 'Unread ($unread)',
                        selected: onlyUnread,
                        onTap: () => setSheet(() => onlyUnread = true),
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: list.isEmpty
                      ? const Center(
                          child: Text('You are all caught up.',
                              style: TextStyle(
                                  color: AppColors.textMuted, fontSize: 13)),
                        )
                      : ListView.separated(
                          controller: scroll,
                          padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
                          itemCount: list.length,
                          separatorBuilder: (_, __) =>
                              const SizedBox(height: 10),
                          itemBuilder: (_, i) {
                            final n = list[i];
                            return _NotifTile(
                              n: n,
                              unread: _isUnread(n),
                              onTap: () {
                                setState(() => _readNotifs.add(n.id));
                                setSheet(() {});
                                final a = n.action;
                                if (a != null) {
                                  Navigator.of(sheetCtx).pop();
                                  a();
                                }
                              },
                            );
                          },
                        ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  // --------------------------------------------------------------------------
  // Chat (FAQ assistant)
  // --------------------------------------------------------------------------
  List<String> get _suggestions {
    switch (_role) {
      case _Role.visitor:
        return const [
          'Visiting hours',
          'How do I find a grave?',
          'Where is the cemetery?',
          'Upcoming events',
          'How do I create an account?',
        ];
      case _Role.reserve:
        return const [
          'Available plots',
          'Lease fee',
          'Payment methods',
          'Reservation status',
          'Required documents',
        ];
      case _Role.manage:
        return const [
          'My lease',
          'How do I renew?',
          'Lease fee',
          'Payment methods',
          'Update a record',
        ];
    }
  }

  void _openChat() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (_) => _ChatSheet(
        messages: _chat,
        tick: _chatTick,
        isTyping: () => _typing,
        onSend: _ask,
        suggestions: _suggestions,
      ),
    );
  }

  void _openChatWith(String question) {
    _ask(question);
    _openChat();
  }

  void _ask(String raw) {
    final q = raw.trim();
    if (q.isEmpty || _typing) return;

    _chat.add(_ChatMsg(q, mine: true));
    _typing = true;
    _chatTick.value++;

    _replyTimer?.cancel();
    _replyTimer = Timer(const Duration(milliseconds: 900), () {
      if (!mounted) return;
      _chat.add(_ChatMsg(_answer(q)));
      _chat.add(const _ChatMsg(_kStaffNote, staffNote: true));
      _typing = false;
      _chatTick.value++;
    });
  }

  String _answer(String q) {
    final text = q.toLowerCase().replaceAll(RegExp(r"[^a-z0-9\s']"), ' ');
    final tokens =
        text.split(RegExp(r'\s+')).where((t) => t.isNotEmpty).toList();

    const fallback = "I couldn't find an answer to that in our FAQs. You can "
        'ask about visiting hours, lease fees, payments, reservations, '
        'documents or finding a grave.';
    if (tokens.isEmpty) return fallback;

    const greetings = {
      'hi',
      'hello',
      'hey',
      'good',
      'morning',
      'afternoon',
      'evening',
      'kumusta',
    };
    if (tokens.length <= 3 && tokens.every(greetings.contains)) {
      return 'Hello $_firstName! What would you like to know?';
    }
    const thanks = {'thanks', 'thank', 'salamat'};
    if (tokens.length <= 4 && tokens.any(thanks.contains)) {
      return "You're welcome!";
    }

    _Faq? best;
    var bestScore = 0;
    for (final f in _faqs) {
      var s = 0;
      for (final k in f.keys) {
        if (k.contains(' ')) {
          if (text.contains(k)) s += 2;
        } else if (k.length <= 3) {
          if (tokens.contains(k)) s += 1;
        } else if (tokens.any((t) => t.startsWith(k))) {
          s += 1;
        }
      }
      if (s > bestScore) {
        bestScore = s;
        best = f;
      }
    }
    return best == null ? fallback : best.answer();
  }

  List<_Faq> get _faqs => [
        _Faq(['password', 'forgot', 'reset'], _aPassword),
        _Faq([
          'register',
          'sign up',
          'signup',
          'create',
          'account',
          'verification',
          'verify'
        ], _aAccount),
        _Faq(['hour', 'open', 'close', 'closing', 'visiting', 'what time'],
            _aHours),
        _Faq([
          'where is my',
          'find',
          'locate',
          'search',
          'grave',
          'map',
          'loved one'
        ], _aFind),
        _Faq([
          'where',
          'location',
          'address',
          'direction',
          'get there',
          'getting here',
          'commute',
          'lrt',
          'jeep',
          'cemetery'
        ], _aLocation),
        _Faq([
          'contact',
          'phone',
          'call',
          'number',
          'office',
          'reach',
          'staff',
          'human',
          'agent',
          'talk'
        ], _aContact),
        _Faq(['lease fee', 'fee', 'cost', 'price', 'how much', 'rate', 'amount'],
            _aFee),
        _Faq([
          'payment method',
          'method',
          'gcash',
          'bank',
          'cash',
          'check',
          'at the office'
        ], _aMethods),
        _Faq(['renew', 'renewal', 'due', 'extend', 'overdue'], _aRenew),
        _Faq(['lease', 'term', 'expire', 'expiry', 'how long', 'years'],
            _aLease),
        _Faq([
          'reserve',
          'reservation',
          'vacant',
          'available',
          'plot',
          'niche',
          'book',
          'slot'
        ], _aReserve),
        _Faq([
          'reservation status',
          'status',
          'approved',
          'approval',
          'review',
          'pending'
        ], _aStatus),
        _Faq([
          'document',
          'requirement',
          'required',
          'id',
          'selfie',
          'proof',
          'relationship'
        ], _aDocs),
        _Faq([
          'event',
          'upcoming',
          'mass',
          'simbang',
          'tour',
          'candlelight',
          'activities'
        ], _aEvents),
        _Faq(['candle', 'flower', 'offering'], _aCandle),
        _Faq([
          'update',
          'correct',
          'change',
          'wrong',
          'mistake',
          'error',
          'edit',
          'record'
        ], _aUpdate),
      ];

  // ---- FAQ answers (real values from the model / dashboard) -------------------
  String _aHours() {
    final now = _isOpenNow ? 'It is open right now.' : 'It is closed right now.';
    return 'The cemetery is open daily from 6:00 AM to 8:00 PM. Gates close '
        'promptly at closing time. $now';
  }

  String _aLocation() =>
      'The cemetery is in Makati City, Metro Manila. By public transport, '
      'take LRT-1 to Quirino, then a jeep to South Gate.';

  String _aContact() =>
      'You can call the Records Office at $_kOfficePhone, daily 6 AM – 8 PM.'
      '${_reference == null ? '' : ' Quote your reference number $_reference.'}';

  String _aFind() =>
      'Tap "Find a grave" or "Open map" on your dashboard and search by name '
      'or plot key (for example CL1-C2-R3). The map can guide you to the '
      'plot.';

  String _aFee() =>
      'The standard lease fee is $_kLeaseFee per $_kLeaseYears-year term, '
      'renewable.';

  String _aMethods() =>
      'You can pay by cash at the office, bank transfer, check or GCash / '
      'e-wallet. Bank transfer, check and GCash need a reference number. '
      'The Records Office records your payment.';

  String _aLease() {
    final base = 'A lease runs $_kLeaseYears years. It starts 5 days after '
        'the date of death and can be renewed for another $_kLeaseYears-year '
        'term each time. The standard fee is $_kLeaseFee per term.';
    final g = _grave;
    if (_role != _Role.manage || g == null) return base;

    final parts = <String>[
      if (_g(g, 'lease_status') != null)
        'status ${_title(_g(g, 'lease_status')!).toLowerCase()}',
      if (_g(g, 'lease_term_label') != null) _g(g, 'lease_term_label')!,
      if (_niceDate(_g(g, 'lease_end_date')) != null)
        'ends ${_niceDate(_g(g, 'lease_end_date'))}',
      if (_g(g, 'time_left_label') != null) _g(g, 'time_left_label')!,
    ];
    if (parts.isEmpty) return base;
    final who = _g(g, 'name') ?? _g(g, 'key') ?? 'record';
    return '$base\n\nYour linked grave ($who): ${parts.join(' · ')}.';
  }

  String _aRenew() {
    final base = 'Renewals are recorded by the Records Office. Call '
        '$_kOfficePhone and give your reference number and plot key. The fee '
        'is $_kLeaseFee per $_kLeaseYears-year term, and a payment made up to '
        '90 days before a new term starts counts for that term.';
    final g = _grave;
    if (_role != _Role.manage || g == null) return base;
    if (g['renewal_due'] == true) {
      return '$base\n\nYour linked grave currently has a renewal payment due.';
    }
    final end = _niceDate(_g(g, 'lease_end_date'));
    if (end == null) return base;
    return '$base\n\nYour current lease ends $end.';
  }

  String _aReserve() {
    if (_isVisitor) {
      return 'Visitors can open the Vacant plots page to see what is '
          'available. To reserve one, create an account with the "reserve a '
          'plot" purpose and a valid ID. The Records Office confirms '
          'availability and assigns your plot.';
    }
    if (!MemorialRepository.hasData) {
      return 'The vacancy numbers are still loading. Pull down on the '
          'dashboard to refresh, or open the Vacant plots page.';
    }
    final s = _stats;
    final pref = _prefCluster;
    final buf = StringBuffer(
        '${s.vacant.length} niches are vacant across ${s.byCluster.length} '
        'clusters.');
    if (pref != null) {
      buf.write(' Your preferred Cluster $pref has '
          '${s.byCluster[pref] ?? 0}.');
    }
    buf.write(' See the "Available plots now" section on your dashboard. The '
        'Records Office confirms availability and assigns your plot.');
    return buf.toString();
  }

  String _aStatus() {
    if (_role == _Role.reserve) {
      return 'Your request${_reference == null ? '' : ' ($_reference)'} is '
          'approved and your documents are verified. Next, the Records '
          'Office confirms payment and assigns your plot.';
    }
    if (_role == _Role.manage) {
      return 'Your family grave manager account is approved'
          '${_reference == null ? '' : ' ($_reference)'}.';
    }
    return 'Visitor accounts are approved automatically. Reservation and '
        'family grave accounts are reviewed by the Records Office within 1-3 '
        'business days, and you get an email with the result.';
  }

  String _aDocs() =>
      'You need a valid government ID and a selfie holding it. To manage a '
      'family grave you also submit proof of relationship, such as a PSA '
      'marriage or birth certificate, a death certificate (as informant), a '
      'notarized affidavit of kinship, a barangay certificate, a special '
      'power of attorney, a court order, or a lease receipt in your name.';

  String _aAccount() =>
      'On the sign-in screen tap "Create free account" and choose your '
      'purpose: visitor, reserve a plot, or manage a family grave. Visitor '
      'accounts are approved automatically. The other two are reviewed by '
      'the Records Office within 1-3 business days.';

  String _aEvents() {
    final up = _upcoming.take(3).toList();
    if (up.isEmpty) {
      return 'There are no upcoming events scheduled right now. Check back '
          'soon.';
    }
    return 'Coming up:\n${up.map((e) => '• ${e.month} ${e.day} – ${e.title} (${e.time})').join('\n')}';
  }

  String _aCandle() {
    const bring = 'For the Candlelight Remembrance on Dec 20, 5:30 PM at the '
        'North Grounds, please bring your own candles.';
    final g = _grave;
    if (_role == _Role.manage && g != null) {
      return 'Use the "Light a candle" card on your dashboard to light a '
          'virtual candle for ${_g(g, 'name') ?? 'your loved one'}. $bring';
    }
    return bring;
  }

  String _aUpdate() =>
      'To correct a name, date or contact detail, contact the Records Office '
      'at $_kOfficePhone with your reference number and the correct '
      'information.';

  String _aPassword() =>
      'Password recovery is coming soon in the app. For now, call the '
      'Records Office at $_kOfficePhone and tell them your registered email.';

  // --------------------------------------------------------------------------
  // Build
  // --------------------------------------------------------------------------
  List<Widget> _body() {
    switch (_role) {
      case _Role.visitor:
        return [
          _buildToday(),
          _buildStats(),
          _buildQuickLinks([
            (Icons.map_outlined, 'Open map', () => _push(const MapsPage())),
            (
              Icons.search_rounded,
              'Find a grave',
              () => _push(const GraveListPage())
            ),
            (
              Icons.history_edu_outlined,
              'History',
              () => _push(const HistoryPage())
            ),
            (
              Icons.perm_media_outlined,
              'Media',
              () => _push(const MediaPage())
            ),
          ]),
          _buildSearch(),
          _buildAnnouncements(),
          _buildEvents(title: 'UPCOMING EVENTS', take: 3),
          _buildNotables(),
          _buildUpsell(),
          _buildChatCard(),
          _buildVisitInfo(),
          _buildFooter(),
        ];
      case _Role.reserve:
        return [
          _buildAttentionReserve(),
          _buildStats(),
          _buildQuickLinks([
            (Icons.map_outlined, 'Open map', () => _push(const MapsPage())),
            (
              Icons.add_location_alt_outlined,
              'Vacant plots',
              () => _push(const VacancyPage())
            ),
            (
              Icons.search_rounded,
              'Find a grave',
              () => _push(const GraveListPage())
            ),
          ]),
          _buildAvailablePlots(),
          _buildReservation(),
          _buildRequestSummary(),
          _buildLinkedRecord(),
          _buildNotifSection(),
          _buildChecklist(),
          _buildChatCard(),
          _buildEvents(title: 'UPCOMING EVENTS', take: 3),
          _buildFooter(),
        ];
      case _Role.manage:
        return [
          _buildAttentionManage(),
          _buildStats(),
          _buildQuickLinks([
            (Icons.map_outlined, 'Open map', () => _push(const MapsPage())),
            (
              Icons.search_rounded,
              'Find a grave',
              () => _push(const GraveListPage())
            ),
            (
              Icons.history_edu_outlined,
              'History',
              () => _push(const HistoryPage())
            ),
          ]),
          _buildCandle(),
          _buildLinkedGrave(),
          _buildLease(),
          _buildNotifSection(),
          _buildChatCard(),
          _buildEvents(title: 'EVENTS FOR YOUR FAMILY', take: 4),
          _buildFooter(),
        ];
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.offWhite,
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _openChat,
        backgroundColor: AppColors.accentRed,
        foregroundColor: AppColors.white,
        icon: const Icon(Icons.chat_bubble_outline_rounded, size: 20),
        label: const Text('Ask',
            style: TextStyle(fontWeight: FontWeight.w800, letterSpacing: 0.4)),
      ),
      body: RefreshIndicator(
        color: AppColors.navy,
        onRefresh: _refresh,
        child: CustomScrollView(
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          physics: const AlwaysScrollableScrollPhysics(
            parent: BouncingScrollPhysics(),
          ),
          slivers: [
            _buildHero(),
            SliverToBoxAdapter(
              child: FadeTransition(
                opacity: _fade,
                child: SlideTransition(
                  position: _slide,
                  child: Column(children: _body()),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ---- Hero ----------------------------------------------------------------
  Widget _buildHero() {
    final title = switch (_role) {
      _Role.visitor => 'EXPLORE',
      _Role.reserve => 'MY RESERVATION',
      _Role.manage => 'MY DASHBOARD',
    };
    final chip = switch (_role) {
      _Role.visitor => 'Visitor · Free access',
      _Role.reserve => 'Plot reservation · ID verified',
      _Role.manage => '$_family · Grave manager',
    };
    final marks = switch (_role) {
      _Role.visitor => const [
          [2, 3]
        ],
      _Role.reserve => const [
          [1, 2],
          [3, 4],
          [2, 7]
        ],
      _Role.manage => const [
          [2, 3],
          [4, 6],
          [1, 8]
        ],
    };

    return SliverAppBar(
      pinned: true,
      automaticallyImplyLeading: false,
      expandedHeight: 250,
      backgroundColor: AppColors.navy,
      foregroundColor: AppColors.white,
      elevation: 0,
      actions: [
        if (!_isVisitor)
          _BadgeIcon(
            icon: Icons.notifications_none_rounded,
            count: _unreadNotifs,
            onTap: _showNotifications,
          ),
        IconButton(
          tooltip: 'Sign out',
          onPressed: _signOut,
          icon: const Icon(Icons.logout_rounded, size: 21),
        ),
        const SizedBox(width: 4),
      ],
      flexibleSpace: FlexibleSpaceBar(
        titlePadding: const EdgeInsets.only(left: 20, bottom: 16),
        centerTitle: false,
        title: Text(
          title,
          style: const TextStyle(
            color: AppColors.white,
            fontSize: 14,
            fontWeight: FontWeight.w800,
            letterSpacing: 2,
          ),
        ),
        background: Stack(
          fit: StackFit.expand,
          children: [
            Container(
              decoration: const BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [AppColors.navyDark, AppColors.navy],
                ),
              ),
            ),
            RepaintBoundary(
              child: CustomPaint(painter: _DashGridPainter(marks: marks)),
            ),
            SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 56, 20, 60),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Container(
                      width: 68,
                      height: 68,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: AppColors.white,
                        border:
                            Border.all(color: AppColors.accentRed, width: 3),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withOpacity(0.3),
                            blurRadius: 16,
                            offset: const Offset(0, 6),
                          ),
                        ],
                      ),
                      alignment: Alignment.center,
                      child: Text(
                        _initials,
                        style: const TextStyle(
                          color: AppColors.navy,
                          fontSize: 22,
                          fontWeight: FontWeight.w900,
                          letterSpacing: 1,
                        ),
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            '${_greeting()},',
                            style: TextStyle(
                              color: Colors.white.withOpacity(0.7),
                              fontSize: 13.5,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            _firstName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: AppColors.white,
                              fontSize: 32,
                              fontWeight: FontWeight.w900,
                              height: 1.05,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 10, vertical: 4),
                            decoration: BoxDecoration(
                              color: Colors.white.withOpacity(0.14),
                              borderRadius: BorderRadius.circular(20),
                            ),
                            child: Text(
                              chip,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: AppColors.white,
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ---- Visitor: today card -----------------------------------------------------
  Widget _buildToday() {
    final next = _upcoming.isEmpty ? null : _upcoming.first;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 0),
      child: Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(22),
          gradient: const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [AppColors.navyDark, AppColors.navy],
          ),
          boxShadow: [
            BoxShadow(
              color: AppColors.navy.withOpacity(0.35),
              blurRadius: 24,
              offset: const Offset(0, 12),
            ),
          ],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(22),
          child: Stack(
            children: [
              const Positioned.fill(
                child: RepaintBoundary(
                  child: CustomPaint(
                    painter: _DashGridPainter(marks: [
                      [2, 3]
                    ]),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(22, 22, 22, 20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Container(
                            width: 24, height: 2, color: AppColors.accentRed),
                        const SizedBox(width: 8),
                        Text('TODAY AT THE CEMETERY',
                            style: TextStyle(
                                color: Colors.white.withOpacity(0.7),
                                fontSize: 10.5,
                                fontWeight: FontWeight.w800,
                                letterSpacing: 2.2)),
                      ],
                    ),
                    const SizedBox(height: 14),
                    Row(
                      children: [
                        Container(
                          width: 10,
                          height: 10,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: _isOpenNow
                                ? const Color(0xFF46D39A)
                                : AppColors.accentRed,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Text(
                          _isOpenNow ? 'Open now' : 'Closed right now',
                          style: const TextStyle(
                            color: AppColors.white,
                            fontSize: 26,
                            fontWeight: FontWeight.w900,
                            height: 1.1,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'Daily 6:00 AM – 8:00 PM · Makati City, Metro Manila',
                      style: TextStyle(
                        color: Colors.white.withOpacity(0.7),
                        fontSize: 12.5,
                        height: 1.4,
                      ),
                    ),
                    if (next != null) ...[
                      const SizedBox(height: 14),
                      GestureDetector(
                        onTap: () => _showEvent(next),
                        child: Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: Colors.white.withOpacity(0.1),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Row(
                            children: [
                              const Icon(Icons.event_rounded,
                                  color: AppColors.white, size: 18),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                        'NEXT EVENT · ${next.month} ${next.day}',
                                        style: TextStyle(
                                            color:
                                                Colors.white.withOpacity(0.6),
                                            fontSize: 9.5,
                                            fontWeight: FontWeight.w800,
                                            letterSpacing: 1.2)),
                                    const SizedBox(height: 2),
                                    Text(next.title,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                            color: AppColors.white,
                                            fontSize: 13.5,
                                            fontWeight: FontWeight.w800)),
                                  ],
                                ),
                              ),
                              const Icon(Icons.chevron_right,
                                  color: AppColors.white, size: 20),
                            ],
                          ),
                        ),
                      ),
                    ],
                    const SizedBox(height: 16),
                    GestureDetector(
                      onTap: () => _push(const MapsPage()),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 16, vertical: 12),
                        decoration: BoxDecoration(
                          color: AppColors.accentRed,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: const Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.near_me_outlined,
                                color: AppColors.white, size: 18),
                            SizedBox(width: 8),
                            Text('Open the map',
                                style: TextStyle(
                                    color: AppColors.white,
                                    fontSize: 13,
                                    fontWeight: FontWeight.w900,
                                    letterSpacing: 0.4)),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ---- Attention cards -----------------------------------------------------------
  Widget _attentionCard({
    required bool done,
    required String label,
    required String title,
    required String body,
    String? primaryLabel,
    VoidCallback? onPrimary,
    String? secondaryLabel,
    VoidCallback? onSecondary,
  }) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 0),
      child: Container(
        padding: const EdgeInsets.fromLTRB(20, 18, 20, 18),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(20),
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: done
                ? [const Color(0xFF1F7F57), const Color(0xFF2E9E6B)]
                : [AppColors.accentRed, AppColors.accentRed.withOpacity(0.8)],
          ),
          boxShadow: [
            BoxShadow(
              color: (done ? const Color(0xFF2E9E6B) : AppColors.accentRed)
                  .withOpacity(0.35),
              blurRadius: 22,
              offset: const Offset(0, 10),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  done
                      ? Icons.check_circle_outline_rounded
                      : Icons.hourglass_bottom_rounded,
                  color: AppColors.white,
                  size: 18,
                ),
                const SizedBox(width: 8),
                Flexible(
                  child: Text(
                    label,
                    style: TextStyle(
                      color: Colors.white.withOpacity(0.85),
                      fontSize: 10.5,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 1.8,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Text(
              title,
              style: const TextStyle(
                color: AppColors.white,
                fontSize: 22,
                fontWeight: FontWeight.w900,
                height: 1.15,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              body,
              style: TextStyle(
                color: Colors.white.withOpacity(0.9),
                fontSize: 13,
                height: 1.4,
              ),
            ),
            if (primaryLabel != null && onPrimary != null) ...[
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: ElevatedButton(
                      onPressed: onPrimary,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.white,
                        foregroundColor: done
                            ? const Color(0xFF1F7F57)
                            : AppColors.accentRed,
                        elevation: 0,
                        padding: const EdgeInsets.symmetric(vertical: 13),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      child: Text(primaryLabel,
                          style: const TextStyle(
                              fontWeight: FontWeight.w900, letterSpacing: 0.4)),
                    ),
                  ),
                  if (secondaryLabel != null && onSecondary != null) ...[
                    const SizedBox(width: 10),
                    TextButton(
                      onPressed: onSecondary,
                      style: TextButton.styleFrom(
                          foregroundColor: AppColors.white),
                      child: Text(secondaryLabel,
                          style: const TextStyle(fontWeight: FontWeight.w700)),
                    ),
                  ],
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildAttentionManage() {
    final g = _grave;
    if (g == null) {
      return _attentionCard(
        done: false,
        label: 'ACCOUNT LINK',
        title: 'No grave linked yet',
        body: 'Your manager account is approved, but no grave record is '
            'connected to it. Contact the Records Office'
            '${_reference == null ? '' : ' with reference $_reference'}.',
        primaryLabel: 'Contact office',
        onPrimary: _showContact,
      );
    }
    final name = _g(g, 'name') ?? 'your family grave';
    final lease = _g(g, 'lease_status');
    final left = _g(g, 'time_left_label');
    final renewalDue = g['renewal_due'] == true;

    if (renewalDue || lease == 'critical' || lease == 'expiring') {
      final critical = renewalDue || lease == 'critical';
      return _attentionCard(
        done: false,
        label: critical ? 'CRITICAL · NEEDS ACTION' : 'NEEDS YOUR ATTENTION',
        title: renewalDue
            ? 'Renewal payment is due'
            : critical
                ? 'Lease is critical'
                : 'Lease is expiring',
        body: '$name · ${_locationOf(g)}${left == null ? '' : ' · $left'}. '
            'Contact the Records Office to renew so the lease stays active.',
        primaryLabel: 'How to renew',
        onPrimary: _showRenewHelp,
        secondaryLabel: 'Contact',
        onSecondary: _showContact,
      );
    }

    return _attentionCard(
      done: true,
      label: 'ALL GOOD',
      title: lease == null
          ? 'Your family grave is linked'
          : 'Lease is ${_title(lease).toLowerCase()}',
      body: '$name · ${_locationOf(g)}'
          '${left == null ? '' : ' · $left'}.',
      primaryLabel: 'View details',
      onPrimary: () => _showRecordDetails(g),
    );
  }

  Widget _buildAttentionReserve() {
    final has = MemorialRepository.hasData;
    final s = _stats;
    final n = s.vacant.length;
    final pref = _prefCluster;

    final prefText = (has && pref != null)
        ? 'Cluster $pref has ${s.byCluster[pref] ?? 0} vacant. '
        : '';

    return _attentionCard(
      done: has && n > 0,
      label: 'AVAILABLE NOW',
      title: !has
          ? 'Loading available plots'
          : n > 0
              ? '$n vacant niches available'
              : 'No vacant niches right now',
      body: 'Your documents are verified. $prefText'
          'The Records Office confirms availability and assigns your plot.',
      primaryLabel: 'See available plots',
      onPrimary: _scrollToVacancy,
      secondaryLabel: 'Contact',
      onSecondary: _showContact,
    );
  }

  // ---- Stats -----------------------------------------------------------------
  Widget _buildStats() {
    final has = MemorialRepository.hasData;
    final s = _stats;
    final List<(IconData, String, String)> items;
    switch (_role) {
      case _Role.visitor:
        items = [
          (
            Icons.person_pin_circle_outlined,
            'GRAVES',
            has ? _fmt(s.occupied) : '—'
          ),
          (
            Icons.crop_square_rounded,
            'VACANT',
            has ? _fmt(s.vacant.length) : '—'
          ),
          (
            Icons.grid_view_rounded,
            'CLUSTERS',
            has && s.clusters.isNotEmpty ? '${s.clusters.length}' : '—'
          ),
          (Icons.event_rounded, 'EVENTS', '${_upcoming.length}'),
        ];
        break;
      case _Role.reserve:
        final pref = _prefCluster;
        items = [
          (
            Icons.crop_square_rounded,
            'VACANT',
            has ? _fmt(s.vacant.length) : '—'
          ),
          if (pref != null)
            (
              Icons.layers_outlined,
              'IN CLUSTER $pref',
              has ? '${s.byCluster[pref] ?? 0}' : '—'
            )
          else
            (
              Icons.grid_view_rounded,
              'CLUSTERS',
              has && s.clusters.isNotEmpty ? '${s.clusters.length}' : '—'
            ),
          (
            Icons.add_location_alt_outlined,
            'PLOTS ASKED',
            _str('num_plots') ?? '1'
          ),
          (Icons.notifications_none_rounded, 'UNREAD', '$_unreadNotifs'),
        ];
        break;
      case _Role.manage:
        final lease = _g(_grave, 'lease_status');
        items = [
          (
            Icons.person_pin_circle_outlined,
            'LINKED GRAVES',
            _grave == null ? '0' : '1'
          ),
          (
            Icons.verified_outlined,
            'LEASE',
            lease == null ? '—' : _title(lease)
          ),
          (Icons.notifications_none_rounded, 'UNREAD', '$_unreadNotifs'),
          (Icons.local_fire_department_outlined, 'CANDLES', '$_candlesLit'),
        ];
        break;
    }
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
      child: Row(
        children: [
          for (final it in items)
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(vertical: 12, horizontal: 4),
                  decoration: BoxDecoration(
                    color: AppColors.white,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: AppColors.navy.withOpacity(0.08)),
                  ),
                  child: Column(
                    children: [
                      Icon(it.$1, color: AppColors.navy, size: 20),
                      const SizedBox(height: 6),
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          it.$3,
                          maxLines: 1,
                          style: const TextStyle(
                            color: AppColors.navy,
                            fontSize: 18,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                      ),
                      const SizedBox(height: 2),
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          it.$2,
                          maxLines: 1,
                          style: const TextStyle(
                            color: AppColors.textMuted,
                            fontSize: 9,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 0.5,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  // ---- Quick links -----------------------------------------------------------
  Widget _buildQuickLinks(List<(IconData, String, VoidCallback)> links) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 0),
      child: Row(
        children: [
          for (final l in links)
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: Material(
                  color: AppColors.navy,
                  borderRadius: BorderRadius.circular(14),
                  child: InkWell(
                    onTap: l.$3,
                    borderRadius: BorderRadius.circular(14),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                          vertical: 14, horizontal: 4),
                      child: Column(
                        children: [
                          Icon(l.$1, color: AppColors.white, size: 22),
                          const SizedBox(height: 6),
                          FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(
                              l.$2,
                              maxLines: 1,
                              style: const TextStyle(
                                color: AppColors.white,
                                fontSize: 11.5,
                                fontWeight: FontWeight.w800,
                                letterSpacing: 0.4,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  // ---- Reserve: AVAILABLE PLOTS (main section) ---------------------------------
  Widget _buildAvailablePlots() {
    final has = MemorialRepository.hasData;
    final loading = MemorialRepository.loading.value;
    final s = _stats;
    final pref = _prefCluster;
    final filter = _activeVacFilter;
    final clusters = s.byCluster.keys.toList()..sort();

    final list = filter == null
        ? s.vacant
        : s.vacant.where((v) => v.cluster == filter).toList();
    final shown = list.take(_vacShown).toList();

    Widget content;
    if (!has) {
      content = loading
          ? const Padding(
              padding: EdgeInsets.symmetric(vertical: 10),
              child: Row(
                children: [
                  SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(
                        strokeWidth: 2.2, color: AppColors.navy),
                  ),
                  SizedBox(width: 12),
                  Expanded(
                    child: Text('Loading available plots…',
                        style: TextStyle(
                            color: AppColors.textMuted, fontSize: 12.5)),
                  ),
                ],
              ),
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  MemorialRepository.error.value ??
                      'The plot list could not be loaded yet.',
                  style: const TextStyle(
                      color: AppColors.textMuted, fontSize: 12.5, height: 1.45),
                ),
                const SizedBox(height: 10),
                OutlinedButton.icon(
                  onPressed: () => MemorialRepository.load(),
                  icon: const Icon(Icons.refresh_rounded, size: 18),
                  label: const Text('Try again',
                      style: TextStyle(fontWeight: FontWeight.w800)),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppColors.navy,
                    side: BorderSide(color: AppColors.navy.withOpacity(0.2)),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                ),
              ],
            );
    } else {
      content = Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text('${s.vacant.length}',
                  style: const TextStyle(
                      color: AppColors.navy,
                      fontSize: 34,
                      fontWeight: FontWeight.w900,
                      height: 1)),
              const SizedBox(width: 10),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.only(bottom: 3),
                  child: Text(
                    'vacant niches across ${clusters.length} '
                    '${clusters.length == 1 ? 'cluster' : 'clusters'}',
                    style: const TextStyle(
                        color: AppColors.textMuted,
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          if (s.vacant.isEmpty)
            const Text(
              'No vacant niches right now. Check again later or ask the '
              'Records Office.',
              style: TextStyle(
                  color: AppColors.textMuted, fontSize: 12.5, height: 1.45),
            )
          else ...[
            SizedBox(
              height: 36,
              child: ListView(
                scrollDirection: Axis.horizontal,
                physics: const BouncingScrollPhysics(),
                children: [
                  _FilterPill(
                    label: 'All (${s.vacant.length})',
                    selected: filter == null,
                    onTap: () => setState(() {
                      _vacFilterTouched = true;
                      _vacFilter = null;
                      _vacShown = 6;
                    }),
                  ),
                  for (final c in clusters) ...[
                    const SizedBox(width: 8),
                    _FilterPill(
                      label:
                          '${c == pref ? '★ ' : ''}Cluster $c (${s.byCluster[c]})',
                      selected: filter == c,
                      onTap: () => setState(() {
                        _vacFilterTouched = true;
                        _vacFilter = c;
                        _vacShown = 6;
                      }),
                    ),
                  ],
                ],
              ),
            ),
            if (pref != null)
              const Padding(
                padding: EdgeInsets.only(top: 8),
                child: Text('★ marks your preferred cluster.',
                    style:
                        TextStyle(color: AppColors.textMuted, fontSize: 11)),
              ),
            const SizedBox(height: 6),
            if (shown.isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 10),
                child: Text('No vacant niches in this cluster right now.',
                    style:
                        TextStyle(color: AppColors.textMuted, fontSize: 12.5)),
              )
            else
              for (int i = 0; i < shown.length; i++) ...[
                if (i != 0)
                  Container(
                      height: 1, color: AppColors.navy.withOpacity(0.06)),
                InkWell(
                  onTap: () => _showVacantDetails(shown[i]),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 10),
                    child: Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(8),
                          decoration: BoxDecoration(
                            color: const Color(0xFF2E9E6B).withOpacity(0.12),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: const Icon(Icons.add_location_alt_outlined,
                              color: Color(0xFF2E9E6B), size: 18),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(shown[i].label,
                                  style: const TextStyle(
                                      color: AppColors.navy,
                                      fontSize: 13,
                                      fontWeight: FontWeight.w800)),
                              const SizedBox(height: 2),
                              Text(shown[i].key,
                                  style: const TextStyle(
                                      color: AppColors.textMuted,
                                      fontSize: 11.5,
                                      letterSpacing: 0.4)),
                            ],
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 8, vertical: 3),
                          decoration: BoxDecoration(
                            color: const Color(0xFF2E9E6B).withOpacity(0.14),
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: const Text('Vacant',
                              style: TextStyle(
                                  color: Color(0xFF2E9E6B),
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w800)),
                        ),
                        const SizedBox(width: 4),
                        const Icon(Icons.chevron_right,
                            color: AppColors.textMuted, size: 20),
                      ],
                    ),
                  ),
                ),
              ],
            if (list.length > shown.length)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Center(
                  child: TextButton(
                    onPressed: () => setState(() => _vacShown += 6),
                    child: Text('Show more (${list.length - shown.length} left)',
                        style: const TextStyle(fontWeight: FontWeight.w800)),
                  ),
                ),
              ),
          ],
          const SizedBox(height: 10),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton.icon(
              onPressed: () => _push(const VacancyPage()),
              icon: const Icon(Icons.add_location_alt_outlined, size: 18),
              label: const Text('See all available plots',
                  style: TextStyle(fontWeight: FontWeight.w800)),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.navy,
                foregroundColor: AppColors.white,
                elevation: 0,
                padding: const EdgeInsets.symmetric(vertical: 13),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
            ),
          ),
        ],
      );
    }

    return KeyedSubtree(
      key: _vacKey,
      child: _section('AVAILABLE PLOTS NOW', _panel(child: content)),
    );
  }

  // ---- Visitor: search -----------------------------------------------------------
  Widget _buildSearch() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 18, 20, 0),
      child: RouteSearchBar(onHit: _openMapsWithHit),
    );
  }

  // ---- Visitor: announcements ----------------------------------------------------
  Widget _buildAnnouncements() {
    final list = _showAllAnnouncements
        ? _announcements
        : _announcements.take(3).toList();
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 26, 20, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Expanded(child: _SectionTitle('WHAT’S HAPPENING')),
              TextButton(
                onPressed: () => setState(
                    () => _showAllAnnouncements = !_showAllAnnouncements),
                style: TextButton.styleFrom(
                  foregroundColor: AppColors.navy,
                  padding: EdgeInsets.zero,
                  minimumSize: const Size(0, 0),
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                child: Text(_showAllAnnouncements ? 'Show less' : 'See all',
                    style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.5)),
              ),
            ],
          ),
          const SizedBox(height: 12),
          for (final a in list)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: AppColors.white,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: AppColors.navy.withOpacity(0.08)),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      padding: const EdgeInsets.all(7),
                      decoration: BoxDecoration(
                        color: AppColors.accentRed.withOpacity(0.12),
                        borderRadius: BorderRadius.circular(9),
                      ),
                      child: const Icon(Icons.campaign_outlined,
                          color: AppColors.accentRed, size: 18),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(a,
                          style: const TextStyle(
                              color: AppColors.textDark,
                              fontSize: 12.5,
                              height: 1.45)),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }

  // ---- Events --------------------------------------------------------------------
  Widget _buildEvents({required String title, required int take}) {
    final upcoming = _upcoming;
    final list = upcoming.take(take).toList();
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 26, 20, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(child: _SectionTitle(title)),
              if (upcoming.length > take)
                TextButton(
                  onPressed: _showAllEvents,
                  style: TextButton.styleFrom(
                    foregroundColor: AppColors.navy,
                    padding: EdgeInsets.zero,
                    minimumSize: const Size(0, 0),
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  child: const Text('See all',
                      style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 0.5)),
                ),
            ],
          ),
          const SizedBox(height: 12),
          if (list.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 8),
              child: Text('No upcoming events right now. Check back soon.',
                  style: TextStyle(color: AppColors.textMuted, fontSize: 12.5)),
            )
          else
            for (final e in list)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: _EventTile(event: e, onTap: () => _showEvent(e)),
              ),
        ],
      ),
    );
  }

  // ---- Visitor: notables -----------------------------------------------------------
  Widget _buildNotables() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(0, 26, 0, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 20),
            child: _SectionTitle('NOTABLE GRAVES'),
          ),
          const Padding(
            padding: EdgeInsets.fromLTRB(32, 4, 20, 0),
            child: Text(
              'Public figures buried at Manila South Cemetery.',
              style: TextStyle(color: AppColors.textMuted, fontSize: 11.5),
            ),
          ),
          const SizedBox(height: 12),
          SizedBox(
            height: 220,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              physics: const BouncingScrollPhysics(),
              padding: const EdgeInsets.symmetric(horizontal: 20),
              itemCount: _notables.length,
              separatorBuilder: (_, __) => const SizedBox(width: 12),
              itemBuilder: (_, i) => _NotableCard(
                notable: _notables[i],
                onTap: () => _showNotable(_notables[i]),
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ---- Visitor: upsell -------------------------------------------------------------
  Widget _buildUpsell() {
    final vacant = _stats.vacant.length;
    final has = MemorialRepository.hasData && vacant > 0;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 26, 20, 0),
      child: Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(22),
          gradient: const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [AppColors.navyDark, AppColors.navy],
          ),
          border: Border.all(
              color: AppColors.accentRed.withOpacity(0.6), width: 1.4),
          boxShadow: [
            BoxShadow(
              color: AppColors.accentRed.withOpacity(0.22),
              blurRadius: 24,
              offset: const Offset(0, 8),
            ),
          ],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(20.6),
          child: Stack(
            children: [
              const Positioned.fill(
                child: RepaintBoundary(
                  child: CustomPaint(
                    painter: _DashGridPainter(marks: [
                      [1, 2],
                      [3, 4],
                      [2, 7]
                    ]),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(22, 20, 22, 18),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 10, vertical: 5),
                      decoration: BoxDecoration(
                        color: AppColors.accentRed,
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Text(
                        has ? '$vacant VACANT NICHES' : 'WANT TO DO MORE?',
                        style: const TextStyle(
                          color: AppColors.white,
                          fontSize: 10,
                          fontWeight: FontWeight.w900,
                          letterSpacing: 1.6,
                        ),
                      ),
                    ),
                    const SizedBox(height: 14),
                    const Text(
                      'Looking for a plot?',
                      style: TextStyle(
                        color: AppColors.white,
                        fontSize: 26,
                        fontWeight: FontWeight.w900,
                        height: 1.05,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'As a visitor you can browse the map, records and events. '
                      'To reserve a plot or manage a family grave, create a '
                      'verified account with a valid ID.',
                      style: TextStyle(
                        color: Colors.white.withOpacity(0.78),
                        fontSize: 13,
                        height: 1.45,
                      ),
                    ),
                    const SizedBox(height: 16),
                    Row(
                      children: [
                        Expanded(
                          child: ElevatedButton(
                            onPressed: () => _push(const VacancyPage()),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: AppColors.accentRed,
                              foregroundColor: AppColors.white,
                              elevation: 0,
                              padding: const EdgeInsets.symmetric(vertical: 14),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                            ),
                            child: const FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text('BROWSE VACANT PLOTS',
                                  style: TextStyle(
                                      fontWeight: FontWeight.w900,
                                      letterSpacing: 1.2)),
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        TextButton(
                          onPressed: () => _showInfo(
                            icon: Icons.verified_user_outlined,
                            title: 'How verification works',
                            points: const [
                              'Create a new account and pick “I want to reserve a plot” or “I manage a family grave”.',
                              'Add your legal name, a valid government ID and a selfie holding it.',
                              'The Records Office reviews your request. You can sign in once it is approved.',
                            ],
                          ),
                          style: TextButton.styleFrom(
                              foregroundColor: AppColors.white),
                          child: const Text('How it works',
                              style: TextStyle(fontWeight: FontWeight.w700)),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ---- Visitor: visit info ------------------------------------------------------------
  Widget _buildVisitInfo() {
    Widget row(IconData icon, String title, String value, {bool last = false}) {
      return Column(
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 10),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: AppColors.navy.withOpacity(0.08),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Icon(icon, color: AppColors.navy, size: 18),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(title,
                          style: const TextStyle(
                              color: AppColors.textMuted,
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                              letterSpacing: 0.5)),
                      const SizedBox(height: 2),
                      Text(value,
                          style: const TextStyle(
                              color: AppColors.textDark,
                              fontSize: 13.5,
                              fontWeight: FontWeight.w700)),
                    ],
                  ),
                ),
              ],
            ),
          ),
          if (!last)
            Container(height: 1, color: AppColors.navy.withOpacity(0.06)),
        ],
      );
    }

    return _section(
      'PLAN YOUR VISIT',
      _panel(
        child: Column(
          children: [
            row(Icons.access_time, 'Visiting Hours',
                'Daily · 6:00 AM – 8:00 PM'),
            row(Icons.location_on_outlined, 'Location',
                'Makati City, Metro Manila'),
            row(Icons.phone_outlined, 'Contact', _kOfficePhone),
            row(Icons.directions_bus_outlined, 'Getting Here',
                'LRT-1 Quirino · Jeep to South Gate',
                last: true),
          ],
        ),
      ),
    );
  }

  // ---- Notifications section (reserve + manage) ------------------------------------
  Widget _buildNotifSection() {
    final list = _notifs;
    final unread = list.where(_isUnread).length;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 26, 20, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Expanded(child: _SectionTitle('NOTIFICATIONS')),
              if (unread > 0)
                Container(
                  margin: const EdgeInsets.only(right: 8),
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: AppColors.accentRed,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text('$unread new',
                      style: const TextStyle(
                        color: AppColors.white,
                        fontSize: 10.5,
                        fontWeight: FontWeight.w800,
                      )),
                ),
              TextButton(
                onPressed: _showNotifications,
                style: TextButton.styleFrom(
                  foregroundColor: AppColors.navy,
                  padding: EdgeInsets.zero,
                  minimumSize: const Size(0, 0),
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                child: const Text('See all',
                    style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.5)),
              ),
            ],
          ),
          const SizedBox(height: 12),
          if (list.isEmpty)
            _panel(
              child: const Text('You are all caught up.',
                  style: TextStyle(color: AppColors.textMuted, fontSize: 12.5)),
            )
          else
            for (final n in list.take(3))
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: _NotifTile(
                  n: n,
                  unread: _isUnread(n),
                  onTap: () => _openNotif(n),
                ),
              ),
        ],
      ),
    );
  }

  // ---- Chat card (all roles) ---------------------------------------------------------
  Widget _buildChatCard() {
    final tips = _suggestions.take(3).toList();
    return _section(
      'ASK A QUESTION',
      _panel(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: const BoxDecoration(
                    color: AppColors.navy,
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(Icons.support_agent_outlined,
                      color: AppColors.white, size: 20),
                ),
                const SizedBox(width: 12),
                const Expanded(
                  child: Text(
                    'Get quick answers about hours, leases, payments and '
                    "plots. Our staff isn't available right now, but they "
                    "will surely answer your concern once they're available.",
                    style: TextStyle(
                        color: AppColors.textDark, fontSize: 12.5, height: 1.45),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final t in tips)
                  _FilterPill(
                    label: t,
                    selected: false,
                    onTap: () => _openChatWith(t),
                  ),
              ],
            ),
            const SizedBox(height: 14),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                onPressed: _openChat,
                icon: const Icon(Icons.chat_bubble_outline_rounded, size: 18),
                label: const Text('Open chat',
                    style: TextStyle(fontWeight: FontWeight.w800)),
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.navy,
                  foregroundColor: AppColors.white,
                  elevation: 0,
                  padding: const EdgeInsets.symmetric(vertical: 13),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 8),
            Center(
              child: Text('Or call the Records Office: $_kOfficePhone',
                  style: const TextStyle(
                      color: AppColors.textMuted, fontSize: 11.5)),
            ),
          ],
        ),
      ),
    );
  }

  // ---- Candle (manage) ---------------------------------------------------------------
  Widget _buildCandle() {
    final g = _grave;
    if (g == null) return const SizedBox.shrink();
    final name = _g(g, 'name') ?? 'your loved one';
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 24, 20, 0),
      child: Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(22),
          gradient: const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [AppColors.navyDark, AppColors.navy],
          ),
          boxShadow: [
            BoxShadow(
              color: AppColors.navy.withOpacity(0.35),
              blurRadius: 24,
              offset: const Offset(0, 12),
            ),
          ],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(22),
          child: Stack(
            children: [
              const Positioned.fill(
                child: RepaintBoundary(
                  child: CustomPaint(painter: _DashGridPainter(marks: [])),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(22, 22, 22, 20),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Container(
                                  width: 24,
                                  height: 2,
                                  color: AppColors.accentRed),
                              const SizedBox(width: 8),
                              Text(
                                'REMEMBRANCE',
                                style: TextStyle(
                                  color: Colors.white.withOpacity(0.7),
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: 2.2,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 12),
                          Text(
                            _candleLit
                                ? 'Your candle is lit'
                                : 'Light a candle today',
                            style: const TextStyle(
                              color: AppColors.white,
                              fontSize: 24,
                              fontWeight: FontWeight.w900,
                              height: 1.1,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            _candleLit
                                ? 'Burning for $name.'
                                : 'A virtual candle for $name.',
                            style: TextStyle(
                              color: Colors.white.withOpacity(0.7),
                              fontSize: 12.5,
                              height: 1.45,
                            ),
                          ),
                          const SizedBox(height: 14),
                          GestureDetector(
                            onTap: _lightCandle,
                            child: AnimatedContainer(
                              duration: const Duration(milliseconds: 250),
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 16, vertical: 12),
                              decoration: BoxDecoration(
                                color: _candleLit
                                    ? Colors.white.withOpacity(0.12)
                                    : AppColors.accentRed,
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    _candleLit
                                        ? Icons.check_rounded
                                        : Icons.local_fire_department_rounded,
                                    color: AppColors.white,
                                    size: 18,
                                  ),
                                  const SizedBox(width: 8),
                                  Text(
                                    _candleLit ? 'Candle lit' : 'Light candle',
                                    style: const TextStyle(
                                      color: AppColors.white,
                                      fontSize: 13,
                                      fontWeight: FontWeight.w900,
                                      letterSpacing: 0.4,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 12),
                    SizedBox(
                      width: 92,
                      height: 150,
                      child: TweenAnimationBuilder<double>(
                        tween: Tween(end: _candleLit ? 1.0 : 0.0),
                        duration: const Duration(milliseconds: 700),
                        curve: Curves.easeOut,
                        builder: (_, lit, __) => CustomPaint(
                          painter: _CandlePainter(_flame, lit),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ---- Linked grave (manage) ---------------------------------------------------------
  Widget _buildLinkedGrave() {
    final g = _grave;
    return _section(
      'MY FAMILY GRAVE',
      g == null
          ? _panel(
              child: const Text(
                'No grave record is linked to your account yet. Once the '
                'Records Office links it, it appears here.',
                style: TextStyle(
                    color: AppColors.textMuted, fontSize: 12.5, height: 1.45),
              ),
            )
          : _RecordCard(
              name: _g(g, 'name') ?? 'Unnamed record',
              years: _yearsOf(g),
              location: _locationOf(g),
              status: _g(g, 'lease_status') == null
                  ? null
                  : _title(_g(g, 'lease_status')!),
              statusColor: _leaseColor(_g(g, 'lease_status')),
              onMap: () => _push(const MapsPage()),
              onDetails: () => _showRecordDetails(g),
            ),
    );
  }

  // ---- Linked record (reserve) -------------------------------------------------------
  Widget _buildLinkedRecord() {
    final d = _deceased;
    if (d == null) return const SizedBox.shrink();
    return _section(
      'LINKED RECORD',
      _RecordCard(
        name: _g(d, 'name') ?? 'Unnamed record',
        years: _yearsOf(d),
        location: _locationOf(d),
        status: _g(d, 'lease_status') == null
            ? null
            : _title(_g(d, 'lease_status')!),
        statusColor: _leaseColor(_g(d, 'lease_status')),
        onMap: () => _push(const MapsPage()),
        onDetails: () => _showRecordDetails(d),
      ),
    );
  }

  // ---- Lease (manage) ----------------------------------------------------------------
  Widget _buildLease() {
    final g = _grave;
    if (g == null) return const SizedBox.shrink();
    final lease = _g(g, 'lease_status');
    final years = _g(g, 'lease_years');
    final rel = _g(widget.user, 'relationship_label');
    final endNice = _niceDate(_g(g, 'lease_end_date'));
    return _section(
      'LEASE OVERVIEW',
      _panel(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 14),
        child: Column(
          children: [
            if (_g(g, 'key') != null)
              _detailRow(Icons.tag_rounded, 'Plot key', _g(g, 'key')!),
            _detailRow(Icons.verified_outlined, 'Lease status',
                lease == null ? 'Not recorded' : _title(lease)),
            if (_g(g, 'lease_term_label') != null)
              _detailRow(Icons.layers_outlined, 'Current term',
                  _g(g, 'lease_term_label')!),
            if (endNice != null)
              _detailRow(Icons.event_available_outlined, 'Lease ends', endNice),
            if (_g(g, 'time_left_label') != null)
              _detailRow(Icons.timelapse_rounded, 'Time left',
                  _g(g, 'time_left_label')!),
            if (_g(g, 'payment_status_label') != null)
              _detailRow(Icons.payments_outlined, 'Payment',
                  _g(g, 'payment_status_label')!),
            _detailRow(Icons.hourglass_empty_rounded, 'Years left',
                years == null ? 'Not recorded' : '$years'),
            if (rel != null)
              _detailRow(Icons.groups_2_outlined, 'Your relationship', rel),
            const SizedBox(height: 6),
            _infoNote('Standard lease: $_kLeaseFee per $_kLeaseYears-year '
                'term, renewable. To renew, contact the Records Office.'),
            const SizedBox(height: 10),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                onPressed: _showRenewHelp,
                icon: const Icon(Icons.event_repeat_rounded, size: 18),
                label: const Text('How to renew',
                    style: TextStyle(fontWeight: FontWeight.w800)),
                style: OutlinedButton.styleFrom(
                  foregroundColor: AppColors.navy,
                  side: BorderSide(color: AppColors.navy.withOpacity(0.2)),
                  padding: const EdgeInsets.symmetric(vertical: 13),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ---- Reservation status (reserve) ---------------------------------------------------
  Widget _buildReservation() {
    final submitted = _niceDate(_str('created_at'));
    final steps = <_Step>[
      _Step('Request submitted',
          '${_reference ?? 'Your request'}${submitted == null ? '' : ' · $submitted'}'),
      const _Step('Documents verified', 'Approved by the Records Office'),
      const _Step('Payment and plot assignment',
          'The Records Office confirms payment and assigns your plot'),
      const _Step('Certificate released', 'Issued by the Records Office'),
    ];
    const currentStep = 2;
    final progress = currentStep / steps.length;

    return _section(
      'RESERVATION STATUS',
      _panel(
        padding: const EdgeInsets.fromLTRB(18, 18, 18, 14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    _reference ?? 'Plot reservation',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: AppColors.navy,
                      fontSize: 13.5,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                Text(
                  '$currentStep of ${steps.length} done',
                  style: const TextStyle(
                    color: AppColors.textMuted,
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: TweenAnimationBuilder<double>(
                tween: Tween(begin: 0, end: progress),
                duration: const Duration(milliseconds: 900),
                curve: Curves.easeOutCubic,
                builder: (_, v, __) => LinearProgressIndicator(
                  value: v,
                  minHeight: 6,
                  backgroundColor: AppColors.navy.withOpacity(0.08),
                  valueColor:
                      const AlwaysStoppedAnimation(AppColors.accentRed),
                ),
              ),
            ),
            const SizedBox(height: 18),
            for (int i = 0; i < steps.length; i++)
              _StepRow(
                step: steps[i],
                state: i < currentStep
                    ? _StepState.done
                    : i == currentStep
                        ? _StepState.current
                        : _StepState.todo,
                isLast: i == steps.length - 1,
              ),
          ],
        ),
      ),
    );
  }

  // ---- Request summary (reserve) ------------------------------------------------------
  Widget _buildRequestSummary() {
    final forLabel = _g(widget.user, 'reserve_for_label');
    final rel = _g(widget.user, 'relationship_label');
    final cluster = _g(widget.user, 'preferred_cluster');
    final plots = _g(widget.user, 'num_plots');
    final pay = _g(widget.user, 'payment_method_label');
    return _section(
      'YOUR REQUEST',
      _panel(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 14),
        child: Column(
          children: [
            if (forLabel != null)
              _detailRow(Icons.groups_2_outlined, 'Reserved for', forLabel),
            if (rel != null)
              _detailRow(Icons.favorite_border_rounded, 'Relationship', rel),
            _detailRow(
                Icons.layers_outlined,
                'Preferred cluster',
                cluster == null || cluster == 'none'
                    ? 'No preference'
                    : 'Cluster $cluster'),
            _detailRow(Icons.dashboard_customize_outlined, 'Plots requested',
                plots ?? '1'),
            if (pay != null)
              _detailRow(Icons.payments_outlined, 'Payment method', pay),
            if (_mobile != null)
              _detailRow(Icons.phone_iphone_rounded, 'Mobile', _mobile!),
            const SizedBox(height: 6),
            _infoNote('Staff confirm availability first. Payment details are '
                'given by the Records Office.'),
          ],
        ),
      ),
    );
  }

  // ---- Checklist (reserve) -----------------------------------------------------------
  Widget _buildChecklist() {
    final submitted = _niceDate(_str('created_at'));
    final items = <(String, String, bool)>[
      ('Valid ID', 'Verified by the Records Office', true),
      ('Selfie with ID', 'Verified by the Records Office', true),
      (
        'Reservation request',
        submitted == null ? 'Submitted' : 'Submitted $submitted',
        true
      ),
      ('Payment', 'Confirmed by the Records Office', false),
      ('Plot assignment', 'Done after payment is confirmed', false),
    ];
    return _section(
      'REQUIREMENTS',
      _panel(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
        child: Column(
          children: [
            for (int i = 0; i < items.length; i++) ...[
              if (i != 0)
                Container(height: 1, color: AppColors.navy.withOpacity(0.06)),
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 11),
                child: Row(
                  children: [
                    Icon(
                      items[i].$3
                          ? Icons.check_circle_rounded
                          : Icons.radio_button_unchecked_rounded,
                      size: 20,
                      color: items[i].$3
                          ? const Color(0xFF2E9E6B)
                          : AppColors.navy.withOpacity(0.3),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(items[i].$1,
                              style: const TextStyle(
                                  color: AppColors.navy,
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w800)),
                          const SizedBox(height: 2),
                          Text(items[i].$2,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                  color: AppColors.textMuted, fontSize: 11.5)),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  // ---- Footer ---------------------------------------------------------------------------------------------------
  Widget _buildFooter() {
    final text = _isVisitor
        ? 'Looking for a loved one? Use the search above or the Map to locate '
            'clusters, columns and individual graves. Questions? Call '
            '$_kOfficePhone, daily 6 AM – 8 PM.'
        : 'Need help with a record or a reservation? Ask in the chat or call '
            'the Records Office at $_kOfficePhone, daily 6 AM – 8 PM.';
    final signedIn = _isGuest
        ? 'Browsing as Guest · $_roleLabel'
        : 'Signed in as $_userName · $_roleLabel';
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 26, 20, 96),
      child: Column(
        children: [
          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              color: AppColors.lightBlueGray,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: AppColors.navy.withOpacity(0.08)),
            ),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: const BoxDecoration(
                    color: AppColors.navy,
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    _isVisitor
                        ? Icons.info_outline
                        : Icons.headset_mic_outlined,
                    color: AppColors.white,
                    size: 20,
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Text(
                    text,
                    style: const TextStyle(
                      color: AppColors.textDark,
                      fontSize: 13,
                      height: 1.45,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              onPressed: _signOut,
              icon: const Icon(Icons.logout_rounded, size: 18),
              label: const Text('Sign out',
                  style: TextStyle(fontWeight: FontWeight.w800)),
              style: OutlinedButton.styleFrom(
                foregroundColor: AppColors.navy,
                side: BorderSide(color: AppColors.navy.withOpacity(0.2)),
                padding: const EdgeInsets.symmetric(vertical: 14),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
            ),
          ),
          const SizedBox(height: 10),
          Text(
            signedIn,
            textAlign: TextAlign.center,
            style: const TextStyle(color: AppColors.textMuted, fontSize: 11),
          ),
          if (_email != null) ...[
            const SizedBox(height: 2),
            Text(
              _email!,
              textAlign: TextAlign.center,
              style: const TextStyle(color: AppColors.textMuted, fontSize: 11),
            ),
          ],
          if (_reference != null) ...[
            const SizedBox(height: 2),
            Text(
              'Ref $_reference',
              textAlign: TextAlign.center,
              style: const TextStyle(color: AppColors.textMuted, fontSize: 11),
            ),
          ],
        ],
      ),
    );
  }
}

// ----------------------------------------------------------------------------
// Small widgets
// ----------------------------------------------------------------------------
class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.text);
  final String text;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 4,
          height: 16,
          decoration: BoxDecoration(
            color: AppColors.accentRed,
            borderRadius: BorderRadius.circular(2),
          ),
        ),
        const SizedBox(width: 8),
        Flexible(
          child: Text(
            text,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              color: AppColors.navy,
              fontSize: 13,
              fontWeight: FontWeight.w800,
              letterSpacing: 1.8,
            ),
          ),
        ),
      ],
    );
  }
}

class _BadgeIcon extends StatelessWidget {
  const _BadgeIcon({
    required this.icon,
    required this.count,
    required this.onTap,
  });
  final IconData icon;
  final int count;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Stack(
      alignment: Alignment.center,
      children: [
        IconButton(onPressed: onTap, icon: Icon(icon, size: 23)),
        if (count > 0)
          Positioned(
            right: 6,
            top: 8,
            child: IgnorePointer(
              child: Container(
                constraints: const BoxConstraints(minWidth: 16),
                padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
                decoration: BoxDecoration(
                  color: AppColors.accentRed,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: AppColors.navy, width: 1.5),
                ),
                child: Text(
                  '$count',
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    color: AppColors.white,
                    fontSize: 9,
                    fontWeight: FontWeight.w900,
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

class _FilterPill extends StatelessWidget {
  const _FilterPill({
    required this.label,
    required this.selected,
    required this.onTap,
  });
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
        decoration: BoxDecoration(
          color: selected ? AppColors.navy : AppColors.offWhite,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: AppColors.navy.withOpacity(0.12)),
        ),
        child: Text(
          label,
          style: TextStyle(
            color: selected ? AppColors.white : AppColors.navy,
            fontSize: 12,
            fontWeight: FontWeight.w800,
          ),
        ),
      ),
    );
  }
}

class _EventTile extends StatelessWidget {
  const _EventTile({required this.event, required this.onTap});
  final _Ev event;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.white,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: AppColors.navy.withOpacity(0.08)),
          ),
          child: Row(
            children: [
              Container(
                width: 48,
                padding: const EdgeInsets.symmetric(vertical: 8),
                decoration: BoxDecoration(
                  color: AppColors.navy,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Column(
                  children: [
                    Text(event.day,
                        style: const TextStyle(
                            color: AppColors.white,
                            fontSize: 18,
                            fontWeight: FontWeight.w900,
                            height: 1)),
                    const SizedBox(height: 2),
                    Text(event.month,
                        style: const TextStyle(
                            color: AppColors.white,
                            fontSize: 9,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 1.2)),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(event.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                            color: AppColors.navy,
                            fontSize: 13.5,
                            fontWeight: FontWeight.w800)),
                    const SizedBox(height: 4),
                    Row(
                      children: [
                        const Icon(Icons.schedule,
                            size: 12, color: AppColors.textMuted),
                        const SizedBox(width: 4),
                        Expanded(
                          child: Text(event.time,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                  color: AppColors.textMuted, fontSize: 11.5)),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const Icon(Icons.chevron_right,
                  color: AppColors.textMuted, size: 20),
            ],
          ),
        ),
      ),
    );
  }
}

class _NotifTile extends StatelessWidget {
  const _NotifTile({
    required this.n,
    required this.unread,
    required this.onTap,
  });
  final _Notif n;
  final bool unread;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: unread ? AppColors.white : AppColors.white.withOpacity(0.7),
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: unread
                  ? AppColors.accentRed.withOpacity(0.35)
                  : AppColors.navy.withOpacity(0.08),
            ),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: n.color.withOpacity(0.12),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(n.icon, color: n.color, size: 18),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      n.title,
                      style: TextStyle(
                        color: AppColors.navy,
                        fontSize: 13.5,
                        fontWeight: unread ? FontWeight.w800 : FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      n.body,
                      style: const TextStyle(
                        color: AppColors.textMuted,
                        fontSize: 12,
                        height: 1.35,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 74),
                    child: Text(
                      n.time,
                      textAlign: TextAlign.right,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: AppColors.textMuted,
                        fontSize: 10.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  const SizedBox(height: 6),
                  if (unread)
                    Container(
                      width: 8,
                      height: 8,
                      decoration: const BoxDecoration(
                        color: AppColors.accentRed,
                        shape: BoxShape.circle,
                      ),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _NotableCard extends StatelessWidget {
  const _NotableCard({required this.notable, required this.onTap});
  final _Notable notable;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 150,
        decoration: BoxDecoration(
          color: AppColors.white,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: AppColors.navy.withOpacity(0.08)),
          boxShadow: [
            BoxShadow(
              color: AppColors.navy.withOpacity(0.06),
              blurRadius: 8,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        clipBehavior: Clip.antiAlias,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              child: Stack(
                fit: StackFit.expand,
                children: [
                  Container(color: AppColors.lightBlueGray),
                  Image.asset(
                    notable.image,
                    fit: BoxFit.cover,
                    errorBuilder: (_, __, ___) => Center(
                      child: Icon(Icons.person_outline,
                          color: AppColors.navy.withOpacity(0.4), size: 42),
                    ),
                  ),
                  Positioned(
                    top: 8,
                    right: 8,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 6, vertical: 2),
                      decoration: BoxDecoration(
                        color: AppColors.accentRed,
                        borderRadius: BorderRadius.circular(4),
                      ),
                      child: const Text('HERO',
                          style: TextStyle(
                              color: AppColors.white,
                              fontSize: 8,
                              fontWeight: FontWeight.w900,
                              letterSpacing: 1)),
                    ),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(notable.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                          color: AppColors.navy,
                          fontSize: 12.5,
                          fontWeight: FontWeight.w800)),
                  const SizedBox(height: 2),
                  Text(notable.years,
                      style: const TextStyle(
                          color: AppColors.textMuted,
                          fontSize: 10.5,
                          fontWeight: FontWeight.w600)),
                  const SizedBox(height: 4),
                  Text(notable.role,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                          color: AppColors.accentRed,
                          fontSize: 10,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 0.3)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// A grave / interment record from the database. Sizes to its content, so it
/// cannot overflow.
class _RecordCard extends StatelessWidget {
  const _RecordCard({
    required this.name,
    required this.years,
    required this.location,
    required this.statusColor,
    required this.onMap,
    required this.onDetails,
    this.status,
  });
  final String name;
  final String years;
  final String location;
  final String? status;
  final Color statusColor;
  final VoidCallback onMap;
  final VoidCallback onDetails;

  String get _initials {
    final parts =
        name.trim().split(RegExp(r'\s+')).where((s) => s.isNotEmpty).toList();
    if (parts.isEmpty) return '?';
    final a = parts.first[0];
    final b = parts.length > 1 ? parts.last[0] : '';
    return (a + b).toUpperCase();
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.navy.withOpacity(0.08)),
        boxShadow: [
          BoxShadow(
            color: AppColors.navy.withOpacity(0.06),
            blurRadius: 10,
            offset: const Offset(0, 5),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              CircleAvatar(
                radius: 22,
                backgroundColor: AppColors.navy,
                child: Text(
                  _initials,
                  style: const TextStyle(
                    color: AppColors.white,
                    fontSize: 14,
                    fontWeight: FontWeight.w900,
                  ),
                ),
              ),
              const Spacer(),
              if (status != null)
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                  decoration: BoxDecoration(
                    color: statusColor.withOpacity(0.14),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 6,
                        height: 6,
                        decoration: BoxDecoration(
                          color: statusColor,
                          shape: BoxShape.circle,
                        ),
                      ),
                      const SizedBox(width: 6),
                      Text(
                        'Lease ${status!.toLowerCase()}',
                        style: TextStyle(
                          color: statusColor,
                          fontSize: 10.5,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            name,
            style: const TextStyle(
              color: AppColors.navy,
              fontSize: 18,
              fontWeight: FontWeight.w900,
            ),
          ),
          if (years.isNotEmpty) ...[
            const SizedBox(height: 2),
            Text(
              years,
              style: const TextStyle(
                color: AppColors.textMuted,
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
          const SizedBox(height: 10),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Padding(
                padding: EdgeInsets.only(top: 1),
                child: Icon(Icons.place_outlined,
                    size: 15, color: AppColors.accentRed),
              ),
              const SizedBox(width: 4),
              Expanded(
                child: Text(
                  location,
                  style: const TextStyle(
                    color: AppColors.textDark,
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: ElevatedButton(
                  onPressed: onMap,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.navy,
                    foregroundColor: AppColors.white,
                    elevation: 0,
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                  child: const Text('Find on map',
                      style: TextStyle(
                          fontSize: 12.5, fontWeight: FontWeight.w800)),
                ),
              ),
              const SizedBox(width: 8),
              OutlinedButton(
                onPressed: onDetails,
                style: OutlinedButton.styleFrom(
                  foregroundColor: AppColors.navy,
                  side: BorderSide(color: AppColors.navy.withOpacity(0.2)),
                  padding:
                      const EdgeInsets.symmetric(vertical: 12, horizontal: 16),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
                child: const Text('Details',
                    style:
                        TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800)),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

enum _StepState { done, current, todo }

class _StepRow extends StatelessWidget {
  const _StepRow({
    required this.step,
    required this.state,
    required this.isLast,
  });
  final _Step step;
  final _StepState state;
  final bool isLast;

  @override
  Widget build(BuildContext context) {
    final done = state == _StepState.done;
    final current = state == _StepState.current;
    final color = done
        ? const Color(0xFF2E9E6B)
        : current
            ? AppColors.accentRed
            : AppColors.navy.withOpacity(0.2);

    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            width: 26,
            child: Column(
              children: [
                Container(
                  width: 20,
                  height: 20,
                  decoration: BoxDecoration(
                    color: done || current ? color : AppColors.white,
                    shape: BoxShape.circle,
                    border: Border.all(color: color, width: 2),
                  ),
                  child: done
                      ? const Icon(Icons.check_rounded,
                          size: 12, color: AppColors.white)
                      : current
                          ? const Center(
                              child: Icon(Icons.circle,
                                  size: 6, color: AppColors.white))
                          : null,
                ),
                if (!isLast)
                  Expanded(
                    child: Container(
                      width: 2,
                      margin: const EdgeInsets.symmetric(vertical: 2),
                      color: done
                          ? const Color(0xFF2E9E6B).withOpacity(0.5)
                          : AppColors.navy.withOpacity(0.1),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Padding(
              padding: EdgeInsets.only(bottom: isLast ? 6 : 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    step.title,
                    style: TextStyle(
                      color: state == _StepState.todo
                          ? AppColors.textMuted
                          : AppColors.navy,
                      fontSize: 13.5,
                      fontWeight: current ? FontWeight.w900 : FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    step.note,
                    style: TextStyle(
                      color:
                          current ? AppColors.accentRed : AppColors.textMuted,
                      fontSize: 11.5,
                      fontWeight: current ? FontWeight.w700 : FontWeight.w500,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ----------------------------------------------------------------------------
// Chat sheet
// ----------------------------------------------------------------------------
class _ChatSheet extends StatefulWidget {
  const _ChatSheet({
    required this.messages,
    required this.tick,
    required this.isTyping,
    required this.onSend,
    required this.suggestions,
  });

  final List<_ChatMsg> messages;
  final ValueNotifier<int> tick;
  final bool Function() isTyping;
  final void Function(String) onSend;
  final List<String> suggestions;

  @override
  State<_ChatSheet> createState() => _ChatSheetState();
}

class _ChatSheetState extends State<_ChatSheet> {
  final _ctrl = TextEditingController();

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  void _send() {
    final t = _ctrl.text.trim();
    if (t.isEmpty || widget.isTyping()) return;
    widget.onSend(t);
    _ctrl.clear();
  }

  Widget _bubble(BuildContext context, _ChatMsg b) {
    final maxW = MediaQuery.of(context).size.width * 0.76;

    if (b.staffNote) {
      return Align(
        alignment: Alignment.centerLeft,
        child: Container(
          margin: const EdgeInsets.symmetric(vertical: 4),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          constraints: BoxConstraints(maxWidth: maxW),
          decoration: BoxDecoration(
            color: const Color(0xFFE0A100).withOpacity(0.12),
            borderRadius: BorderRadius.circular(14),
            border:
                Border.all(color: const Color(0xFFE0A100).withOpacity(0.35)),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              const Padding(
                padding: EdgeInsets.only(top: 1),
                child: Icon(Icons.schedule_rounded,
                    size: 15, color: Color(0xFFB07F00)),
              ),
              const SizedBox(width: 8),
              Flexible(
                child: Text(
                  b.text,
                  style: const TextStyle(
                    color: AppColors.textDark,
                    fontSize: 12.5,
                    height: 1.4,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    }

    return Align(
      alignment: b.mine ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.symmetric(vertical: 4),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        constraints: BoxConstraints(maxWidth: maxW),
        decoration: BoxDecoration(
          color: b.mine ? AppColors.navy : AppColors.offWhite,
          borderRadius: BorderRadius.only(
            topLeft: const Radius.circular(16),
            topRight: const Radius.circular(16),
            bottomLeft: Radius.circular(b.mine ? 16 : 4),
            bottomRight: Radius.circular(b.mine ? 4 : 16),
          ),
        ),
        child: Text(
          b.text,
          style: TextStyle(
            color: b.mine ? AppColors.white : AppColors.textDark,
            fontSize: 13.5,
            height: 1.4,
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final mq = MediaQuery.of(context);
    final bottom = mq.viewInsets.bottom;
    final height = math.min(
      mq.size.height * 0.85,
      mq.size.height - bottom - mq.padding.top - 12,
    );

    return Padding(
      padding: EdgeInsets.only(bottom: bottom),
      child: SizedBox(
        height: height,
        child: ValueListenableBuilder<int>(
          valueListenable: widget.tick,
          builder: (context, _, __) {
            final items = widget.messages.reversed.toList();
            final typing = widget.isTyping();

            return Column(
              children: [
                const SizedBox(height: 12),
                Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: AppColors.navy.withOpacity(0.2),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 14, 8, 10),
                  child: Row(
                    children: [
                      const CircleAvatar(
                        radius: 20,
                        backgroundColor: AppColors.navy,
                        child: Icon(Icons.support_agent_outlined,
                            color: AppColors.white, size: 21),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text('GraveGuard Assistant',
                                style: TextStyle(
                                    color: AppColors.navy,
                                    fontSize: 15,
                                    fontWeight: FontWeight.w900)),
                            const SizedBox(height: 2),
                            Row(
                              children: [
                                Container(
                                  width: 7,
                                  height: 7,
                                  decoration: const BoxDecoration(
                                    color: Color(0xFFE0A100),
                                    shape: BoxShape.circle,
                                  ),
                                ),
                                const SizedBox(width: 6),
                                const Expanded(
                                  child: Text('FAQ answers · Staff offline',
                                      style: TextStyle(
                                          color: AppColors.textMuted,
                                          fontSize: 11.5)),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        onPressed: () => Navigator.of(context).pop(),
                        icon: const Icon(Icons.close, color: AppColors.navy),
                      ),
                    ],
                  ),
                ),
                Divider(height: 1, color: AppColors.navy.withOpacity(0.08)),
                Expanded(
                  child: ListView.builder(
                    reverse: true,
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                    itemCount: items.length + (typing ? 1 : 0),
                    itemBuilder: (_, i) {
                      if (typing && i == 0) {
                        return Align(
                          alignment: Alignment.centerLeft,
                          child: Container(
                            margin: const EdgeInsets.symmetric(vertical: 4),
                            padding: const EdgeInsets.symmetric(
                                horizontal: 14, vertical: 10),
                            decoration: const BoxDecoration(
                              color: AppColors.offWhite,
                              borderRadius: BorderRadius.only(
                                topLeft: Radius.circular(16),
                                topRight: Radius.circular(16),
                                bottomLeft: Radius.circular(4),
                                bottomRight: Radius.circular(16),
                              ),
                            ),
                            child: const Text('Typing…',
                                style: TextStyle(
                                    color: AppColors.textMuted,
                                    fontSize: 12.5,
                                    fontStyle: FontStyle.italic)),
                          ),
                        );
                      }
                      final idx = typing ? i - 1 : i;
                      return _bubble(context, items[idx]);
                    },
                  ),
                ),
                SizedBox(
                  height: 40,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    physics: const BouncingScrollPhysics(),
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    itemCount: widget.suggestions.length,
                    separatorBuilder: (_, __) => const SizedBox(width: 8),
                    itemBuilder: (_, i) => Center(
                      child: _FilterPill(
                        label: widget.suggestions[i],
                        selected: false,
                        onTap: () {
                          if (!widget.isTyping()) {
                            widget.onSend(widget.suggestions[i]);
                          }
                        },
                      ),
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 6, 16, 16),
                  child: Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _ctrl,
                          textInputAction: TextInputAction.send,
                          onSubmitted: (_) => _send(),
                          decoration: InputDecoration(
                            hintText: 'Ask a question',
                            hintStyle: const TextStyle(
                                color: AppColors.textMuted, fontSize: 13.5),
                            filled: true,
                            fillColor: AppColors.offWhite,
                            contentPadding: const EdgeInsets.symmetric(
                                horizontal: 16, vertical: 12),
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(24),
                              borderSide: BorderSide.none,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Material(
                        color: AppColors.accentRed,
                        shape: const CircleBorder(),
                        child: InkWell(
                          customBorder: const CircleBorder(),
                          onTap: _send,
                          child: const Padding(
                            padding: EdgeInsets.all(12),
                            child: Icon(Icons.send_rounded,
                                color: AppColors.white, size: 20),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

// ----------------------------------------------------------------------------
// Painters
// ----------------------------------------------------------------------------

/// Plot-grid backdrop (same language as the home page). Marks are
/// [columnsFromRightEdge, row] and render as red plots.
class _DashGridPainter extends CustomPainter {
  const _DashGridPainter({required this.marks});
  final List<List<int>> marks;

  @override
  void paint(Canvas canvas, Size size) {
    const gap = 15.0;
    final paint = Paint();
    final cols = ((size.width - 20) / gap).floor();

    for (int c = 0; c <= cols; c++) {
      for (int r = 0; r * gap < size.height; r++) {
        final x = 10 + c * gap;
        final y = 10 + r * gap;
        final fromRight = cols - c;
        final isMark = marks.any((m) => m[0] == fromRight && m[1] == r);

        if (isMark) {
          paint.color = AppColors.accentRed.withOpacity(0.85);
          canvas.drawCircle(Offset(x, y), 3.2, paint);
          paint.color = AppColors.accentRed.withOpacity(0.14);
          canvas.drawCircle(Offset(x, y), 9, paint);
          continue;
        }

        final side = (x / size.width).clamp(0.0, 1.0);
        final wave = (math.sin((x * 0.9 + y) / 70) + 1) / 2;
        final a = (0.04 + 0.26 * math.pow(wave, 3)) * (0.25 + 0.75 * side);
        paint.color = Colors.white.withOpacity(a.toDouble());
        canvas.drawCircle(Offset(x, y), 1.3, paint);
      }
    }
  }

  @override
  bool shouldRepaint(covariant _DashGridPainter old) => old.marks != marks;
}

/// A candle with a flickering flame and soft glow. [lit] goes 0 → 1.
class _CandlePainter extends CustomPainter {
  _CandlePainter(this.anim, this.lit) : super(repaint: anim);
  final Animation<double> anim;
  final double lit;

  @override
  void paint(Canvas canvas, Size size) {
    final cx = size.width / 2;
    const bodyW = 34.0;
    final bodyTop = size.height * 0.46;
    final bodyBottom = size.height - 6;

    if (lit > 0) {
      final glow = Paint()
        ..shader = RadialGradient(
          colors: [
            const Color(0xFFFFC857).withOpacity(0.35 * lit),
            const Color(0xFFFFC857).withOpacity(0),
          ],
        ).createShader(
          Rect.fromCircle(center: Offset(cx, bodyTop - 14), radius: 70),
        );
      canvas.drawCircle(Offset(cx, bodyTop - 14), 70, glow);
    }

    final body = RRect.fromRectAndRadius(
      Rect.fromLTRB(cx - bodyW / 2, bodyTop, cx + bodyW / 2, bodyBottom),
      const Radius.circular(6),
    );
    canvas.drawRRect(
      body,
      Paint()
        ..shader = LinearGradient(
          colors: [
            Colors.white.withOpacity(0.92),
            Colors.white.withOpacity(0.68),
          ],
        ).createShader(body.outerRect),
    );

    canvas.drawOval(
      Rect.fromLTWH(cx - bodyW / 2, bodyTop - 4, bodyW, 8),
      Paint()..color = Colors.white.withOpacity(0.95),
    );

    final wickTop = bodyTop - 12;
    canvas.drawLine(
      Offset(cx, bodyTop),
      Offset(cx, wickTop),
      Paint()
        ..color = Colors.black.withOpacity(0.6)
        ..strokeWidth = 2
        ..strokeCap = StrokeCap.round,
    );

    if (lit <= 0.02) return;

    final t = anim.value * 2 * math.pi;
    final flicker = (math.sin(t * 2) + math.sin(t * 5 + 1)) / 2;
    final h = (30 + 4 * flicker) * lit;
    final w = (10 + 1.2 * math.sin(t * 3)) * lit;
    final sway = flicker * 2.2;
    final base = wickTop + 2;

    final path = Path()
      ..moveTo(cx + sway, base - h)
      ..cubicTo(cx + w, base - h * 0.45, cx + w * 0.9, base, cx, base)
      ..cubicTo(
          cx - w * 0.9, base, cx - w, base - h * 0.45, cx + sway, base - h)
      ..close();

    canvas.drawPath(
      path,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFFFFE08A), Color(0xFFFF8A3D)],
        ).createShader(Rect.fromLTWH(cx - w, base - h, w * 2, h)),
    );

    final inner = Path()
      ..moveTo(cx + sway * 0.6, base - h * 0.55)
      ..cubicTo(cx + w * 0.5, base - h * 0.25, cx + w * 0.4, base, cx, base)
      ..cubicTo(cx - w * 0.4, base, cx - w * 0.5, base - h * 0.25,
          cx + sway * 0.6, base - h * 0.55)
      ..close();
    canvas.drawPath(
      inner,
      Paint()..color = Colors.white.withOpacity(0.85 * lit),
    );
  }

  @override
  bool shouldRepaint(covariant _CandlePainter old) => old.lit != lit;
}