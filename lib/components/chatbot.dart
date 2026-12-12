// ============================================================================
// user_dashboard.dart
// ============================================================================

import 'package:flutter/material.dart';

import '../theme/app_theme.dart';
import 'data.dart' show TicketApi;

const String kStaffNote =
    "Our staff isn't available right now, but they will surely answer your "
    "concern once they're available.";

const String kLiveAgentHint =
    'Need more help? Type LIVE AGENT to save this chat and talk to our staff.';

const String kFallbackText =
    "I don't have an answer to that question. For further inquiries, type "
    'LIVE AGENT to save this chat and talk to our staff.';

// ----------------------------------------------------------------------------
// Data passed in by the dashboard
// ----------------------------------------------------------------------------
class BotEvent {
  const BotEvent(this.title, this.date, this.time);
  final String title;
  final String date; // e.g. "DEC 20, 2026"
  final String time; // e.g. "5:30 PM · North Grounds"
}

class BotContext {
  const BotContext({
    required this.firstName,
    required this.role,
    required this.officePhone,
    required this.leaseFee,
    required this.leaseYears,
    this.reference,
    this.isOpenNow = true,
    this.events = const [],
    this.notables = const [],
    this.hasVacancyData = false,
    this.vacantCount = 0,
    this.totalClusters = 0,
    this.vacantClusters = 0,
    this.preferredCluster,
    this.vacantInPreferred = 0,
    this.grave,
    this.plotStatus,
  });

  final String firstName;

  /// 'visitor' | 'reserve' | 'manage'
  final String role;
  final String officePhone;
  final String leaseFee;
  final int leaseYears;
  final String? reference;
  final bool isOpenNow;
  final List<BotEvent> events;
  final List<String> notables;
  final bool hasVacancyData;
  final int vacantCount;
  final int totalClusters;
  final int vacantClusters;
  final int? preferredCluster;
  final int vacantInPreferred;
  final Map<String, dynamic>? grave;

  /// Returns 'vacant' | 'reserved' | 'occupied' or null if the key is unknown.
  final String? Function(String key)? plotStatus;

  bool get isVisitor => role == 'visitor';
  bool get isReserve => role == 'reserve';
  bool get isManage => role == 'manage';

  String get roleLabel => switch (role) {
        'reserve' => 'Plot reservation',
        'manage' => 'Family grave manager',
        _ => 'Visitor',
      };

  String? get graveLine {
    final g = grave;
    if (g == null) return null;
    final who = _s(g, 'name') ?? _s(g, 'key') ?? 'your family grave';
    final end = _nice(_s(g, 'lease_end_date'));
    final status = _s(g, 'lease_status');
    final term = _s(g, 'lease_term_label');
    final left = _s(g, 'time_left_label');
    final parts = <String>[
      if (status != null) 'lease ${_cap(status).toLowerCase()}',
      if (term != null) term,
      if (end != null) 'ends $end',
      if (left != null) left,
      if (g['renewal_due'] == true) 'renewal payment is due',
    ];
    return parts.isEmpty ? who : '$who: ${parts.join(' · ')}';
  }
}

String? _s(Map<String, dynamic>? m, String key) {
  final v = m?[key]?.toString().trim();
  return (v == null || v.isEmpty || v == 'null') ? null : v;
}

String _cap(String s) => s
    .replaceAll('_', ' ')
    .split(' ')
    .where((w) => w.isNotEmpty)
    .map((w) => w[0].toUpperCase() + w.substring(1).toLowerCase())
    .join(' ');

String? _nice(String? iso) {
  if (iso == null) return null;
  final d = DateTime.tryParse(iso);
  if (d == null) return null;
  const m = [
    'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
    'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
  ];
  final l = d.toLocal();
  return '${m[l.month - 1]} ${l.day}, ${l.year}';
}

String _norm(String s) => s
    .toLowerCase()
    .replaceAll(RegExp(r"[^a-z0-9\s']"), ' ')
    .replaceAll(RegExp(r'\s+'), ' ')
    .trim();

// ----------------------------------------------------------------------------
// Bot brain
// ----------------------------------------------------------------------------
class BotReply {
  const BotReply(this.text,
      {this.followUps = const <String>[], this.showHint = true});
  final String text;

  /// Tappable "next questions" shown under the reply.
  final List<String> followUps;

  /// Adds the "type LIVE AGENT" line under the reply.
  final bool showHint;
}

BotReply _r(String text,
        [List<String> followUps = const <String>[], bool hint = true]) =>
    BotReply(text, followUps: followUps, showHint: hint);

class _Topic {
  _Topic(this.keys, this.reply);

  /// Lower-case. Phrases (with a space) score 3, whole words 2, prefixes 1.5,
  /// one-letter typos 1.
  final List<String> keys;
  final BotReply Function(BotContext c) reply;
}

class GraveGuardBot {
  GraveGuardBot._();

  static List<String> suggestionsFor(String role) => switch (role) {
        'reserve' => const [
            'Available plots',
            'Lease fee',
            'Payment methods',
            'Reservation status',
            'Required documents',
          ],
        'manage' => const [
            'My lease',
            'How do I renew?',
            'Lease fee',
            'Payment methods',
            'Update a record',
          ],
        _ => const [
            'Visiting hours',
            'How do I find a grave?',
            'Where is the cemetery?',
            'Upcoming events',
            'How do I create an account?',
          ],
      };

  /// True when the user typed LIVE AGENT (any case / spacing / dash),
  /// but not when they are only asking *about* it ("what is live agent").
  static bool isLiveAgentRequest(String q) {
    final n = _norm(q);
    if (!RegExp(r'\blive ?agent\b').hasMatch(n)) return false;
    return !RegExp(r'^(what|how|ano|paano|why|is|does|can)\b').hasMatch(n);
  }

  static BotReply answer(String raw, BotContext c) {
    final n = _norm(raw);
    if (n.isEmpty) return _fallback(c);
    final tokens = n.split(' ');
    final padded = ' $n ';

    // ---- small talk --------------------------------------------------------
    const greetings = {
      'hi', 'hello', 'hey', 'good', 'morning', 'afternoon', 'evening',
      'kumusta', 'kamusta', 'musta', 'po', 'yo',
    };
    if (tokens.length <= 3 && tokens.every(greetings.contains)) {
      return _r('Hello ${c.firstName}! What would you like to know?',
          suggestionsFor(c.role), false);
    }
    const thanks = {'thanks', 'thank', 'salamat', 'ty', 'thx'};
    if (tokens.length <= 5 && tokens.any(thanks.contains)) {
      return _r("You're welcome! Anything else I can help with?",
          suggestionsFor(c.role), false);
    }
    const byes = {'bye', 'goodbye', 'paalam'};
    if (tokens.length <= 3 && tokens.any(byes.contains)) {
      return _r('Take care, ${c.firstName}. I am here whenever you need me.',
          const [], false);
    }
    if (padded.contains(' how are you ') || padded.contains(' kumusta ka ')) {
      return _r("I'm doing well, thank you for asking! How can I help you?",
          suggestionsFor(c.role), false);
    }
    const acks = {'ok', 'okay', 'sige', 'yes', 'no', 'opo', 'oo', 'cool'};
    if (tokens.length <= 2 && tokens.every(acks.contains)) {
      return _r('Alright! Is there anything else you would like to know?',
          suggestionsFor(c.role), false);
    }

    // ---- "Is CL1-C2-R3 available?" -----------------------------------------
    final pk = RegExp(r'\bcl(\d+) c(\d+) r(\d+)\b').firstMatch(n);
    if (pk != null && !n.contains(' mean') && !n.contains('format')) {
      return _plotLookup(
          'CL${pk.group(1)}-C${pk.group(2)}-R${pk.group(3)}', c);
    }

    // ---- a specific event ("candlelight", "simbang gabi") -------------------
    final ev = _eventAnswer(tokens, c);
    if (ev != null) return ev;

    // ---- topic scoring -----------------------------------------------------
    _Topic? best;
    var bestScore = 0.0;
    for (final t in _topics) {
      final s = _score(t, padded, tokens);
      if (s > bestScore) {
        bestScore = s;
        best = t;
      }
    }
    if (best == null || bestScore < 1.5) return _fallback(c);
    return best.reply(c);
  }

  static BotReply _fallback(BotContext c) =>
      _r(kFallbackText, suggestionsFor(c.role), false);

  static double _score(_Topic t, String padded, List<String> tokens) {
    var s = 0.0;
    for (final k in t.keys) {
      if (k.contains(' ')) {
        if (padded.contains(' $k ')) s += 3;
      } else if (tokens.contains(k)) {
        s += 2;
      } else if (k.length >= 4 && tokens.any((w) => w.startsWith(k))) {
        s += 1.5;
      } else if (k.length >= 5 &&
          tokens.any((w) => w.length >= 5 && _near(w, k))) {
        s += 1;
      }
    }
    return s;
  }

  /// True when [a] and [b] differ by at most one insertion, deletion or
  /// substitution (so "recieve" and "renwal" still find their topic).
  static bool _near(String a, String b) {
    if ((a.length - b.length).abs() > 1) return false;
    var i = 0, j = 0, edits = 0;
    while (i < a.length && j < b.length) {
      if (a[i] == b[j]) {
        i++;
        j++;
        continue;
      }
      if (++edits > 1) return false;
      if (a.length > b.length) {
        i++;
      } else if (a.length < b.length) {
        j++;
      } else {
        i++;
        j++;
      }
    }
    edits += (a.length - i) + (b.length - j);
    return edits <= 1;
  }

  static BotReply _plotLookup(String key, BotContext c) {
    final st = c.plotStatus?.call(key);
    final m = RegExp(r'CL(\d+)-C(\d+)-R(\d+)').firstMatch(key)!;
    final where =
        'Cluster ${m.group(1)} · Column ${m.group(2)} · Row ${m.group(3)}';
    switch (st) {
      case null:
        return _r(
            "I couldn't find $key in the records loaded on this device. "
            'Double-check the plot key, pull down on the dashboard to refresh, '
            'or search on the Map.',
            const ['What is a plot key?', 'How do I use the map?']);
      case 'vacant':
        return _r(
            '$key ($where) is currently vacant. ${c.isReserve ? 'Open it under "Available plots now" for details, then the Records Office confirms availability and assigns your plot. Call ${c.officePhone}.' : c.isVisitor ? 'To reserve a plot you need an account created with the "reserve a plot" purpose and a valid ID.' : 'Plot reservations are handled through a "reserve a plot" account.'}',
            const ['What are the steps to reserve?', 'Lease fee']);
      case 'reserved':
        return _r('$key ($where) is already reserved.',
            const ['Available plots', 'How do I use the map?']);
      default:
        return _r(
            '$key ($where) is occupied. Use "Find a grave" or the Map and '
            'tap "Find on map" to be guided to it.',
            const ['How do I use the map?', 'How do I find a grave?']);
    }
  }

  static BotReply? _eventAnswer(List<String> tokens, BotContext c) {
    const stop = {
      'mass', 'chapel', 'grounds', 'opening', 'section', 'graves',
      'heroes', 'prayer', 'exhibit', 'photo', 'memorial',
    };
    BotEvent? best;
    var bestHits = 0;
    for (final e in c.events) {
      final words = _norm(e.title)
          .split(' ')
          .where((w) => w.length >= 5 && !stop.contains(w));
      final hits = words.where(tokens.contains).length;
      if (hits > bestHits) {
        best = e;
        bestHits = hits;
      }
    }
    if (best == null) return null;
    final b = StringBuffer('${best.title}: ${best.date} · ${best.time}. '
        'All are welcome. Please arrive 15 minutes early for seating.');
    if (best.title.toLowerCase().contains('candlelight')) {
      b.write(' Please bring your own candles.');
    }
    return _r(b.toString(), const ['Upcoming events', 'Visiting hours']);
  }

  // --------------------------------------------------------------------------
  // Knowledge base. ORDER MATTERS: on a tie the earlier topic wins, so
  // specific topics sit above generic ones.
  // --------------------------------------------------------------------------
  static final List<_Topic> _topics = [
    // --- plot keys -----------------------------------------------------------
    _Topic([
      'plot key', 'plot keys', 'what is a plot key', 'plot number',
      'niche number', 'key format', 'cl1', 'cl2', 'cl3',
    ], (c) => _r(
        'A plot key is the code of one niche. CL1-C2-R3 means Cluster 1, '
        'Column 2, Row 3. Type a plot key in the search, or ask me '
        '"Is CL1-C2-R3 available?" and I will check.',
        const ['How do I use the map?', 'Available plots'])),

    // --- the assistant itself / live agent -----------------------------------
    _Topic([
      'live agent', 'what is live agent', 'how does live agent work',
      'real person', 'talk to a person', 'speak to a person',
      'talk to a human', 'speak to a human',
    ], (c) => _r(
        'LIVE AGENT saves this whole chat, my answers included, as a ticket '
        'so our staff can read the problem from the start. Their replies '
        'appear in your Messages (the envelope icon at the top). Type LIVE '
        'AGENT any time you want a person.',
        const ['How do I check my messages?', 'Visiting hours'], false)),

    // --- reservation flow ----------------------------------------------------
    _Topic([
      'what are the steps to reserve', 'steps to reserve', 'steps', 'step',
      'process', 'procedure', 'how does it work', 'how it works',
      'how does reservation work', 'flow',
    ], (c) => _r(
        '1) Create an account with the "reserve a plot" purpose and submit a '
        'valid ID and a selfie holding it. 2) The Records Office reviews it '
        'within 1-3 business days. 3) Browse the available plots and note '
        'the plot key you prefer. 4) The Records Office confirms payment '
        'and assigns your plot. 5) The certificate is released by the '
        'office. The lease fee is ${c.leaseFee} per ${c.leaseYears}-year '
        'term.',
        const ['Required documents', 'Payment methods', 'Available plots'])),

    // --- lease ---------------------------------------------------------------
    _Topic([
      'when does the lease start', 'lease start', 'lease starts',
      'lease begin', 'lease begins', 'start of the lease', 'after death',
    ], (c) => _r(
        'A lease starts 5 days after the date of death and runs '
        '${c.leaseYears} years. It can be renewed for another '
        '${c.leaseYears}-year term each time.',
        const ['How do I renew?', 'Lease fee'])),

    _Topic([
      'how do i renew', 'how to renew', 'renew', 'renewal', 'extend',
      'extension', 'overdue', 'due', 'expiring', 'expired', 'renewal due',
      'mag renew', 'renewed',
    ], (c) {
      final base = 'Renewals are recorded by the Records Office. Call '
          '${c.officePhone} and give your reference number and plot key. The '
          'fee is ${c.leaseFee} per ${c.leaseYears}-year term, and a payment '
          'made up to 90 days before a new term starts counts for that '
          'term.';
      final g = c.grave;
      if (c.isManage && g != null) {
        if (g['renewal_due'] == true) {
          return _r('$base\n\nYour linked grave currently has a renewal '
              'payment due.', const ['Payment methods', 'Lease fee']);
        }
        final end = _nice(_s(g, 'lease_end_date'));
        if (end != null) {
          return _r('$base\n\nYour current lease ends $end.',
              const ['Payment methods', 'Lease fee']);
        }
      }
      return _r(base, const ['Payment methods', 'Lease fee']);
    }),

    _Topic([
      'lease', 'leases', 'lease term', 'term', 'expire', 'expires', 'expiry',
      'expiration', 'how long', 'validity', 'tagal', 'my lease',
      'lease status', 'lease ends', 'time left',
    ], (c) {
      final base = 'A lease runs ${c.leaseYears} years. It starts 5 days '
          'after the date of death and can be renewed for another '
          '${c.leaseYears}-year term each time. The standard fee is '
          '${c.leaseFee} per term.';
      final line = c.isManage ? c.graveLine : null;
      return _r(line == null ? base : '$base\n\nYour linked grave — $line.',
          const ['How do I renew?', 'Lease fee', 'Payment methods']);
    }),

    // --- money ---------------------------------------------------------------
    _Topic([
      'lease fee', 'fee', 'fees', 'cost', 'price', 'how much', 'rate',
      'amount', 'magkano', 'presyo',
    ], (c) => _r(
        'The standard lease fee is ${c.leaseFee} per ${c.leaseYears}-year '
        'term, renewable.',
        const ['Payment methods', 'How do I renew?'])),

    _Topic([
      'payment', 'payments', 'payment method', 'payment methods', 'pay',
      'how to pay', 'where to pay', 'gcash', 'bank transfer', 'bank', 'cash',
      'cheque', 'e wallet', 'ewallet', 'bayad', 'magbayad',
    ], (c) => _r(
        'You can pay by cash at the office, bank transfer, check or GCash / '
        'e-wallet. Bank transfer, check and GCash need a reference number. '
        'The Records Office records your payment.',
        const ['Lease fee', 'How do I renew?'])),

    // --- documents / status --------------------------------------------------
    _Topic([
      'documents', 'document', 'requirements', 'requirement', 'required',
      'valid id', 'selfie', 'proof of relationship', 'what do i need',
      'needed', 'papers', 'kailangan', 'dokumento', 'id',
    ], (c) => _r(
        'You need a valid government ID and a selfie holding it. To manage a '
        'family grave you also submit proof of relationship, such as a PSA '
        'marriage or birth certificate, a death certificate (as informant), '
        'a notarized affidavit of kinship, a barangay certificate, a special '
        'power of attorney, a court order, or a lease receipt in your name.',
        const ['How do I create an account?', 'Reservation status'])),

    _Topic([
      'reservation status', 'status', 'approved', 'approval', 'pending',
      'review', 'verification', 'verify', 'verified', 'waiting', 'rejected',
      'how long will approval take',
    ], (c) {
      if (c.isReserve) {
        return _r(
            'Your request${c.reference == null ? '' : ' (${c.reference})'} is '
            'approved and your documents are verified. Next, the Records '
            'Office confirms payment and assigns your plot.',
            const ['Payment methods', 'Available plots']);
      }
      if (c.isManage) {
        return _r(
            'Your family grave manager account is approved'
            '${c.reference == null ? '' : ' (${c.reference})'}.',
            const ['My lease', 'How do I renew?']);
      }
      return _r(
          'Visitor accounts are approved automatically. Reservation and '
          'family grave accounts are reviewed by the Records Office within '
          '1-3 business days, and you get an email with the result.',
          const ['Required documents', 'How do I create an account?']);
    }),

    _Topic([
      'reference', 'reference number', 'reference no', 'ref no',
      'my reservation', 'my request', 'tracking',
    ], (c) => c.reference == null
        ? _r("I don't see a reference number on your account. Please call "
            'the Records Office at ${c.officePhone}.')
        : _r('Your reference number is ${c.reference}. Quote it whenever you '
            'call the Records Office at ${c.officePhone}.',
            const ['Reservation status', 'Contact the office'])),

    // --- plots ---------------------------------------------------------------
    _Topic([
      'reserve', 'reservation', 'how to reserve', 'how do i reserve', 'book',
      'vacant', 'vacancy', 'available plot', 'available plots', 'available',
      'plot', 'plots', 'niche', 'niches', 'slot', 'mag reserve', 'bakante',
    ], (c) {
      const next = ['What are the steps to reserve?', 'Lease fee',
          'Payment methods'];
      if (c.isManage) {
        return _r(
            'Plot reservations are handled through a "reserve a plot" '
            'account. For your family grave, contact the Records Office at '
            '${c.officePhone}.',
            const ['My lease', 'Contact the office']);
      }
      if (c.isVisitor) {
        final count = c.hasVacancyData
            ? ' Right now ${c.vacantCount} niches are vacant.'
            : '';
        return _r(
            'Visitors can open the Vacant plots page to see what is '
            'available.$count To reserve one, create an account with the '
            '"reserve a plot" purpose and a valid ID. The Records Office '
            'confirms availability and assigns your plot.',
            const ['What are the steps to reserve?', 'Required documents',
                'How do I create an account?']);
      }
      if (!c.hasVacancyData) {
        return _r(
            'The vacancy numbers are still loading. Pull down on the '
            'dashboard to refresh, or open the Vacant plots page.', next);
      }
      final b = StringBuffer('${c.vacantCount} niches are vacant across '
          '${c.vacantClusters} clusters.');
      if (c.preferredCluster != null) {
        b.write(' Your preferred Cluster ${c.preferredCluster} has '
            '${c.vacantInPreferred}.');
      }
      b.write(' See "Available plots now" on your dashboard. The Records '
          'Office confirms availability and assigns your plot.');
      return _r(b.toString(), next);
    }),

    _Topic([
      'cluster', 'clusters', 'preferred cluster', 'which cluster',
      'vacant in cluster',
    ], (c) {
      final b = StringBuffer('The cemetery is organised into numbered '
          'clusters, each with columns and rows. A plot key like CL1-C2-R3 '
          'is Cluster 1, Column 2, Row 3.');
      if (c.hasVacancyData) {
        b.write(' Right now ${c.vacantCount} niches are vacant across '
            '${c.vacantClusters} of ${c.totalClusters} clusters.');
      }
      if (c.isReserve && c.preferredCluster != null) {
        b.write(' Your preferred Cluster ${c.preferredCluster} has '
            '${c.vacantInPreferred} vacant.');
      }
      return _r(b.toString(),
          const ['What is a plot key?', 'How do I use the map?']);
    }),

    // --- finding things / visiting ---------------------------------------------
    _Topic([
      'find a grave', 'find grave', 'find', 'locate', 'look for', 'search',
      'where is my', 'loved one', 'relative', 'hanapin', 'nitso', 'puntod',
      'how do i find',
    ], (c) => _r(
        'Tap "Find a grave" or "Open map" on your dashboard and search by '
        'name or plot key (for example CL1-C2-R3). Open the result and tap '
        '"Find on map" to be guided to the plot.',
        const ['What is a plot key?', 'How do I use the map?'])),

    _Topic([
      'map', 'how do i use the map', 'open the map', 'open map', 'navigate',
      'route', 'columns', 'column', 'layout', 'guide me',
    ], (c) => _r(
        'Open the Map from your dashboard. The cemetery is divided into '
        'clusters, then columns and rows. Search a name or plot key, or open '
        'a record and tap "Find on map" and the map guides you to the niche. '
        'Pull down on the dashboard first so the latest plots are loaded.',
        const ['What is a plot key?', 'How do I find a grave?'])),

    _Topic([
      'how do i get there', 'get there', 'getting here', 'how to get there',
      'commute', 'lrt', 'jeep', 'jeepney', 'bus', 'public transport',
      'directions', 'direction', 'sakay', 'taxi', 'grab',
    ], (c) => _r(
        'By public transport, take LRT-1 to Quirino, then a jeep to South '
        'Gate. The cemetery is in Makati City. For driving, parking or other '
        'transport details I have no confirmed information; please ask our '
        'staff.',
        const ['Visiting hours', 'Where is the cemetery?'])),

    _Topic([
      'where is the cemetery', 'location', 'located', 'address',
      'where are you', 'sementeryo', 'makati',
    ], (c) => _r(
        'The cemetery is in Makati City, Metro Manila, open daily '
        '6:00 AM – 8:00 PM. By public transport, take LRT-1 to Quirino, then '
        'a jeep to South Gate.',
        const ['Visiting hours', 'How do I get there?'])),

    _Topic([
      'visiting hours', 'hours', 'opening hours', 'is it open',
      'are you open', 'open now', 'open today', 'closing time', 'closing',
      'closes', 'gate', 'gates', 'what time', 'oras', 'bukas', 'sarado',
      'anong oras', 'schedule of visit',
    ], (c) => _r(
        'The cemetery is open daily from 6:00 AM to 8:00 PM. Gates close '
        'promptly at closing time. '
        '${c.isOpenNow ? 'It is open right now.' : 'It is closed right now.'}',
        const ['Where is the cemetery?', 'How do I get there?',
            'Upcoming events'])),

    _Topic([
      'contact', 'contact the office', 'phone', 'call', 'number',
      'telephone', 'office', 'records office', 'reach', 'hotline', 'tawag',
      'staff', 'human', 'agent', 'talk to staff', 'speak to staff',
    ], (c) => _r(
        'You can call the Records Office at ${c.officePhone}, daily '
        '6 AM – 8 PM.${c.reference == null ? '' : ' Quote your reference number ${c.reference}.'} '
        'For a written conversation, type LIVE AGENT: the chat is saved and '
        'our staff reply in your Messages.',
        const ['What is LIVE AGENT?', 'Visiting hours'], false)),

    // --- account / login -------------------------------------------------------
    _Topic([
      'cant login', "can't login", 'cannot login', 'login', 'log in',
      'sign in', 'signin', 'unable to sign in', 'wrong password',
      'invalid credentials', 'incorrect password', 'locked out',
    ], (c) => _r(
        "If you can't sign in: 1) check that your email and password are "
        'typed correctly, 2) make sure your account was approved (reservation '
        'and family grave accounts are reviewed in 1-3 business days and you '
        'get an email with the result), 3) check your internet connection. '
        'Still stuck? Call ${c.officePhone}.',
        const ['Forgot password', 'Reservation status'])),

    _Topic([
      'password', 'forgot password', 'reset password', 'change password',
      'nakalimutan', 'forgot',
    ], (c) => _r(
        'Password recovery is coming soon in the app. For now, call the '
        'Records Office at ${c.officePhone} and tell them your registered '
        'email.',
        const ['Contact the office'])),

    _Topic([
      'logout', 'log out', 'sign out', 'signout',
    ], (c) => _r(
        'Tap the logout icon at the top right of the dashboard, or the '
        '"Sign out" button at the bottom. You will return to the sign-in '
        'screen and must sign in again to open the dashboard.')),

    _Topic([
      'register', 'registration', 'sign up', 'signup', 'create account',
      'create an account', 'new account', 'account', 'create',
      'mag register', 'gumawa ng account',
    ], (c) => _r(
        'On the sign-in screen tap "Create free account" and choose your '
        'purpose: visitor, reserve a plot, or manage a family grave. Visitor '
        'accounts are approved automatically. The other two are reviewed by '
        'the Records Office within 1-3 business days.',
        const ['Required documents', 'What can a visitor do?'])),

    _Topic([
      'visitor', 'visitors', 'roles', 'role', 'account types',
      'account type', 'purpose', 'difference', 'manage a family grave',
      'grave manager', 'family grave manager', 'reserver',
      'what can a visitor do',
    ], (c) => _r(
        'You are signed in as ${c.roleLabel}. There are three account '
        'types. Visitor: browse the map, records, history, media and events '
        '(free, approved automatically). Reserve a plot: browse vacant plots '
        'and follow your reservation until the Records Office confirms '
        'payment and assigns a plot. Manage a family grave: see your linked '
        'grave and lease, get renewal help and light a virtual candle. '
        'Reservation and grave-manager accounts need a valid ID and are '
        'reviewed in 1-3 business days.',
        const ['Required documents', 'How do I create an account?'])),

    _Topic([
      'my grave', 'my family grave', 'linked grave', 'not linked',
      'no grave linked', 'my loved one', 'my record',
    ], (c) {
      if (!c.isManage) {
        return _r(
            'Linked grave details are shown on Family grave manager '
            'accounts. You can still search any record with "Find a grave".',
            const ['How do I find a grave?']);
      }
      final line = c.graveLine;
      return line == null
          ? _r('No grave record is linked to your account yet. Please call '
              'the Records Office at ${c.officePhone}'
              '${c.reference == null ? '' : ' and quote ${c.reference}'}.',
              const ['Contact the office'])
          : _r('Your linked grave — $line.',
              const ['My lease', 'How do I renew?']);
    }),

    _Topic([
      'update record', 'update a record', 'update', 'correct', 'correction',
      'wrong', 'mistake', 'typo', 'incorrect', 'misspelled', 'edit',
    ], (c) => _r(
        'To correct a name, date or contact detail, contact the Records '
        'Office at ${c.officePhone} with your reference number and the '
        'correct information. You can also type LIVE AGENT to send the '
        'correction to staff in writing.',
        const ['Contact the office'])),

    // --- events / culture ------------------------------------------------------
    _Topic([
      'events', 'event', 'upcoming', 'upcoming events', "what's happening",
      'whats happening', 'happening', 'activities', 'calendar', 'mass',
      'masses', 'announcements', 'announcement',
    ], (c) {
      if (c.events.isEmpty) {
        return _r('There are no upcoming events scheduled right now. Check '
            'back soon.');
      }
      final up = c.events.take(4).toList();
      return _r(
          'Coming up:\n${up.map((e) => '• ${e.date} – ${e.title} (${e.time})').join('\n')}',
          [for (final e in up.take(3)) e.title]);
    }),

    _Topic([
      'candle', 'candles', 'light a candle', 'virtual candle', 'kandila',
    ], (c) => _r(
        c.isManage && c.grave != null
            ? 'Use the "Light a candle" card on your dashboard to light a '
                'virtual candle for ${_s(c.grave, 'name') ?? 'your loved one'}. '
                'For the Candlelight Remembrance event, please bring your own '
                'candles.'
            : 'For the Candlelight Remembrance event, please bring your own '
                'candles. Ask me about "Candlelight" for the date and place.',
        const ['Upcoming events'])),

    _Topic([
      'history', 'story', 'founded', 'about the cemetery', 'background',
      'kasaysayan',
    ], (c) => _r(
        'The History page tells the story of the cemetery. Open it from the '
        'History shortcut on your dashboard.',
        const ['Notable graves', 'Upcoming events'])),

    _Topic([
      'media', 'photos', 'videos', 'gallery', 'pictures', 'photo',
    ], (c) => _r('Open the Media shortcut on your dashboard to see photos '
        'and videos of the cemetery.',
        const ['History'])),

    _Topic([
      'notable', 'notable graves', 'famous', 'who is buried', 'buried here',
      'president', 'hero', 'heroes', 'quirino', 'kasilag', 'bagatsing',
      'paraluman', 'lope santos', 'bonifacio',
    ], (c) => _r(
        c.notables.isEmpty
            ? 'Notable graves are listed on the Visitor dashboard.'
            : 'Notable graves include ${c.notables.join(', ')}. On the '
                'Visitor dashboard tap a card, then "Find on map".',
        const ['How do I use the map?', 'History'])),

    // --- using the app ---------------------------------------------------------
    _Topic([
      'notification', 'notifications', 'alerts', 'alert', 'bell', 'unread',
      'mark all read', 'notify',
    ], (c) => _r(
        'The bell icon at the top right shows your notifications: lease and '
        'renewal alerts, reservation steps and upcoming events. A '
        'notification you have read stays read, even after you sign out and '
        'back in. Tap one to open it, or use "Mark all read".',
        const ['How do I check my messages?'])),

    _Topic([
      'message', 'messages', 'inbox', 'ticket', 'tickets', 'reply',
      'replies', 'envelope', 'my messages', 'ticket number', 'track',
      'how do i check my messages',
    ], (c) => _r(
        'The envelope icon next to the bell opens your Messages: every '
        'conversation with our staff, with the newest activity on top. A '
        'ticket jumps to the top when staff reply. Tap one to read the '
        'thread and reply; your replies are saved for the staff. A closed '
        'ticket cannot be replied to; type LIVE AGENT to open a new one.',
        const ['What is LIVE AGENT?', 'Contact the office'])),

    _Topic([
      'refresh', 'update the app', 'not loading', 'not updating', 'loading',
      'offline', 'no internet', 'sync', 'outdated', 'stuck', 'slow', 'crash',
      'not working', 'blank',
    ], (c) => _r(
        'Pull down on the dashboard to refresh. The app keeps a saved copy '
        'of the records, so it still works offline with the last data it '
        'downloaded. Check your internet connection, then try again. If it '
        'keeps happening, type LIVE AGENT and describe what you see.',
        const ['Contact the office'])),

    // --- feedback and things only staff can answer --------------------------------
    _Topic([
      'feedback', 'suggestion', 'suggest', 'complaint', 'complain',
      'report', 'problem', 'issue', 'bug', 'concern', 'reklamo',
    ], (c) => _r(
        'Thank you for telling us. Type LIVE AGENT, then write your feedback '
        'or concern in your next message. It is saved as a ticket for our '
        'staff.',
        const ['What is LIVE AGENT?'], false)),

    _Topic([
      'parking', 'park', 'refund', 'exhume', 'exhumation', 'transfer',
      'transfer remains', 'cremation', 'burial', 'schedule a burial',
      'interment', 'dress code', 'pets', 'photography', 'drone', 'vendors',
      'flower', 'flowers', 'bulaklak', 'cancel', 'cancel reservation',
      'cancellation', "if i don't renew", 'if i dont renew', 'lapse',
      'not renewed', 'after the lease ends', 'discount', 'senior',
      'installment', 'installments', 'receipt', 'wake',
    ], (c) => _r(
        "I can't confirm that one and I don't want to give you wrong "
        'information. The Records Office can answer it: call '
        '${c.officePhone} (daily 6 AM – 8 PM), or type LIVE AGENT to save '
        'this chat and send your question to our staff.',
        const ['Contact the office', 'What is LIVE AGENT?'], false)),

    // --- about me / help -----------------------------------------------------------
    _Topic([
      'who are you', 'what are you', 'are you a bot', 'are you real',
      'your name', 'chatbot', 'bot', 'robot', 'ai',
    ], (c) => _r(
        "I'm the GraveGuard assistant, an automated helper that answers "
        'common questions. I am not a person. For a real person, type LIVE '
        'AGENT and our staff will read this conversation.',
        const ['What can you do?'], false)),

    _Topic([
      'help', 'menu', 'what can you do', 'what can i ask', 'options',
      'commands', 'tulong', 'questions',
    ], (c) => _r(
        'I can help with: visiting hours and location, finding a grave and '
        'using the map, accounts and documents, plot reservations, lease '
        'fee, payment methods and renewals, events, notifications and '
        'messages. Pick a question below or type your own. For anything '
        'else, type LIVE AGENT.',
        suggestionsFor(c.role), false)),
  ];
}

// ----------------------------------------------------------------------------
// Controller (chat state + LIVE AGENT handoff)
// ----------------------------------------------------------------------------
enum ChatFrom { user, bot, note }

class ChatMsg {
  const ChatMsg(this.text, this.from,
      {this.followUps = const <String>[], this.showHint = false});
  final String text;
  final ChatFrom from;
  final List<String> followUps;
  final bool showHint;
  bool get mine => from == ChatFrom.user;
}

class ChatBotController extends ChangeNotifier {
  ChatBotController({required this.contextBuilder}) {
    _messages.add(ChatMsg(
      "Hi ${contextBuilder().firstName}! I'm the GraveGuard assistant. I can "
      'answer common questions about visiting hours, leases, payments, '
      'reservations and finding a grave. Pick a question below or type your '
      'own. To talk to our staff, type LIVE AGENT.',
      ChatFrom.bot,
    ));
  }

  final BotContext Function() contextBuilder;
  final List<ChatMsg> _messages = [];
  bool _typing = false;
  bool _disposed = false;

  /// Set once the chat was handed to staff; later messages go to that ticket.
  String? _ticketNo;

  /// Index of the first message that is not yet saved on the server.
  int _savedUpTo = 0;

  List<ChatMsg> get messages => List.unmodifiable(_messages);
  bool get typing => _typing;
  String? get ticketNo => _ticketNo;
  bool get connectedToStaff => _ticketNo != null;

  static List<String> suggestionsFor(String role) =>
      GraveGuardBot.suggestionsFor(role);

  /// Follow-up chips of the latest bot reply, or the role's default questions.
  List<String> get suggestions {
    for (var i = _messages.length - 1; i >= 0; i--) {
      final m = _messages[i];
      if (m.from == ChatFrom.user) break;
      if (m.from == ChatFrom.bot && m.followUps.isNotEmpty) return m.followUps;
    }
    return GraveGuardBot.suggestionsFor(contextBuilder().role);
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  Future<void> send(String raw) async {
    final q = raw.trim();
    if (q.isEmpty || _typing) return;

    _messages.add(ChatMsg(q, ChatFrom.user));
    _typing = true;
    _notify();

    try {
      if (GraveGuardBot.isLiveAgentRequest(q)) {
        await _handoff();
      } else if (_ticketNo != null) {
        if (_norm(q) == 'bot') {
          _ticketNo = null;
          _savedUpTo = _messages.length;
          _messages.add(const ChatMsg(
            'Back to the assistant. What would you like to know?',
            ChatFrom.bot,
          ));
        } else {
          await _forward(q);
        }
      } else {
        await Future<void>.delayed(const Duration(milliseconds: 650));
        final r = GraveGuardBot.answer(q, contextBuilder());
        _messages.add(ChatMsg(r.text, ChatFrom.bot,
            followUps: r.followUps, showHint: r.showHint));
      }
    } finally {
      _typing = false;
      _notify();
    }
  }

  /// Saves the whole conversation (user messages AND bot replies) as a
  /// ticket so staff can read it from the start.
  Future<void> _handoff() async {
    if (_ticketNo != null) {
      _messages.add(ChatMsg(
        'You are already connected to staff on ticket $_ticketNo. Keep '
        'typing and your messages are added to it. Type BOT to go back to '
        'the assistant.',
        ChatFrom.bot,
      ));
      return;
    }

    final transcript = [
      for (final m in _messages.sublist(_savedUpTo))
        if (m.from != ChatFrom.note)
          {'from': m.mine ? 'user' : 'bot', 'text': m.text},
    ];

    final r = await TicketApi.liveAgent(transcript);
    if (r.ok) {
      _ticketNo = r.ticketNo;
      _messages.add(ChatMsg(
        'Done! I saved this conversation as ticket ${r.ticketNo}. Our staff '
        'can read everything we discussed. Their reply will appear in your '
        'Messages (the envelope icon at the top). You can keep typing here '
        'to add details, or type BOT to go back to the assistant.',
        ChatFrom.bot,
      ));
      _messages.add(const ChatMsg(kStaffNote, ChatFrom.note));
      _savedUpTo = _messages.length;
    } else if (r.isUnauthorized) {
      _messages.add(const ChatMsg(
        'Your session has expired. Please sign in again, then type LIVE '
        'AGENT.',
        ChatFrom.bot,
      ));
    } else {
      _messages.add(ChatMsg(
        '${r.message ?? 'I could not reach the server.'} Please try typing '
        'LIVE AGENT again in a moment.',
        ChatFrom.bot,
      ));
    }
  }

  /// After the handoff, what the user types is added to the same ticket.
  Future<void> _forward(String text) async {
    final r = await TicketApi.reply(_ticketNo!, text);
    if (r.ok) {
      _messages.add(ChatMsg(
        'Sent to staff on ticket $_ticketNo. They will answer in your '
        'Messages.',
        ChatFrom.note,
      ));
      _savedUpTo = _messages.length;
    } else if (r.isClosed) {
      _ticketNo = null;
      _savedUpTo = _messages.length - 1; // keep this message for the next ticket
      _messages.add(const ChatMsg(
        'That ticket was closed. Type LIVE AGENT to open a new one and I '
        'will include your last message.',
        ChatFrom.bot,
      ));
    } else {
      _messages.add(ChatMsg(
        r.message ?? 'Your message could not be sent. Please try again.',
        ChatFrom.bot,
      ));
    }
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}

// ----------------------------------------------------------------------------
// UI
// ----------------------------------------------------------------------------
Future<void> showChatBotSheet(
    BuildContext context, ChatBotController controller) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: AppColors.white,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
    ),
    builder: (_) => _ChatBotSheet(controller: controller),
  );
}

class _ChatBotSheet extends StatefulWidget {
  const _ChatBotSheet({required this.controller});
  final ChatBotController controller;

  @override
  State<_ChatBotSheet> createState() => _ChatBotSheetState();
}

class _ChatBotSheetState extends State<_ChatBotSheet> {
  final _text = TextEditingController();
  ChatBotController get c => widget.controller;

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  void _send() {
    final t = _text.text.trim();
    if (t.isEmpty || c.typing) return;
    c.send(t);
    _text.clear();
  }

  Widget _bubble(BuildContext context, ChatMsg b) {
    final maxW = MediaQuery.of(context).size.width * 0.76;

    if (b.from == ChatFrom.note) {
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
                child: Text(b.text,
                    style: const TextStyle(
                        color: AppColors.textDark,
                        fontSize: 12.5,
                        height: 1.4,
                        fontWeight: FontWeight.w600)),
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
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(b.text,
                style: TextStyle(
                    color: b.mine ? AppColors.white : AppColors.textDark,
                    fontSize: 13.5,
                    height: 1.4)),
            if (b.showHint) ...[
              const SizedBox(height: 8),
              const Text(kLiveAgentHint,
                  style: TextStyle(
                      color: AppColors.textMuted,
                      fontSize: 11.5,
                      height: 1.35,
                      fontStyle: FontStyle.italic)),
            ],
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final mq = MediaQuery.of(context);
    final bottom = mq.viewInsets.bottom;
    final avail = mq.size.height - bottom - mq.padding.top - 12;
    final height = mq.size.height * 0.85 < avail ? mq.size.height * 0.85 : avail;

    return Padding(
      padding: EdgeInsets.only(bottom: bottom),
      child: SizedBox(
        height: height,
        child: AnimatedBuilder(
          animation: c,
          builder: (context, _) {
            final items = c.messages.reversed.toList();
            final typing = c.typing;
            final tips = c.suggestions;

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
                                  decoration: BoxDecoration(
                                    color: c.connectedToStaff
                                        ? const Color(0xFF2E9E6B)
                                        : const Color(0xFFE0A100),
                                    shape: BoxShape.circle,
                                  ),
                                ),
                                const SizedBox(width: 6),
                                Expanded(
                                  child: Text(
                                    c.connectedToStaff
                                        ? 'Saved for staff · ${c.ticketNo}'
                                        : 'Instant answers · type LIVE AGENT for staff',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                        color: AppColors.textMuted,
                                        fontSize: 11.5),
                                  ),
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
                      return _bubble(context, items[typing ? i - 1 : i]);
                    },
                  ),
                ),
                SizedBox(
                  height: 40,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    physics: const BouncingScrollPhysics(),
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    itemCount: tips.length + (c.connectedToStaff ? 0 : 1),
                    separatorBuilder: (_, __) => const SizedBox(width: 8),
                    itemBuilder: (_, i) {
                      final isAgent = !c.connectedToStaff && i == tips.length;
                      final label = isAgent ? 'LIVE AGENT' : tips[i];
                      return Center(
                        child: _Pill(
                          label: label,
                          accent: isAgent,
                          onTap: () {
                            if (!c.typing) c.send(label);
                          },
                        ),
                      );
                    },
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 6, 16, 16),
                  child: Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _text,
                          textInputAction: TextInputAction.send,
                          onSubmitted: (_) => _send(),
                          decoration: InputDecoration(
                            hintText: c.connectedToStaff
                                ? 'Message our staff (type BOT to leave)'
                                : 'Ask a question',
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

class _Pill extends StatelessWidget {
  const _Pill({required this.label, required this.onTap, this.accent = false});
  final String label;
  final VoidCallback onTap;
  final bool accent;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
        decoration: BoxDecoration(
          color: accent ? AppColors.accentRed : AppColors.offWhite,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
              color: accent
                  ? AppColors.accentRed
                  : AppColors.navy.withOpacity(0.12)),
        ),
        child: Text(
          label,
          style: TextStyle(
            color: accent ? AppColors.white : AppColors.navy,
            fontSize: 12,
            fontWeight: FontWeight.w800,
          ),
        ),
      ),
    );
  }
}