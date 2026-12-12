// ============================================================================
// messages_sheet.dart
// ============================================================================

import 'dart:async';

import 'package:flutter/material.dart';

import '../theme/app_theme.dart';
import 'data.dart' show TicketApi, TicketSummary, TicketThread;

const Color _kGreen = Color(0xFF2E9E6B);
const Color _kAmber = Color(0xFFE0A100);

const List<String> _mon = [
  'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
  'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
];

String _ago(DateTime? d) {
  if (d == null) return '';
  final l = d.toLocal();
  final diff = DateTime.now().difference(l);
  if (diff.inMinutes < 1) return 'Just now';
  if (diff.inMinutes < 60) return '${diff.inMinutes}m ago';
  if (diff.inHours < 24) return '${diff.inHours}h ago';
  if (diff.inDays < 7) return '${diff.inDays}d ago';
  return '${_mon[l.month - 1]} ${l.day}';
}

String _clock(DateTime? d) {
  if (d == null) return '';
  final l = d.toLocal();
  final h = l.hour % 12 == 0 ? 12 : l.hour % 12;
  final m = l.minute.toString().padLeft(2, '0');
  return '${_mon[l.month - 1]} ${l.day} · $h:$m ${l.hour >= 12 ? 'PM' : 'AM'}';
}

Color _statusColor(String s) => switch (s) {
      'answered' => _kGreen,
      'in_progress' => _kAmber,
      'closed' => AppColors.textMuted,
      _ => AppColors.navy,
    };

IconData _topicIcon(String topic) => switch (topic) {
      'live_agent' => Icons.support_agent_outlined,
      'plot_inquiry' => Icons.add_location_alt_outlined,
      'reservation' => Icons.event_available_outlined,
      'payment' => Icons.payments_outlined,
      'records' => Icons.menu_book_outlined,
      'account' => Icons.person_outline_rounded,
      'feedback' => Icons.rate_review_outlined,
      _ => Icons.mail_outline_rounded,
    };

const RoundedRectangleBorder _sheetShape = RoundedRectangleBorder(
  borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
);

Widget _grabber() => Container(
      width: 40,
      height: 4,
      decoration: BoxDecoration(
        color: AppColors.navy.withOpacity(0.2),
        borderRadius: BorderRadius.circular(2),
      ),
    );

// ============================================================================
// Messages list
// ============================================================================

/// Opens the list of the logged-in user's tickets (newest activity first).
/// [onChanged] fires when the sheet closes so the dashboard badge can refresh.
Future<void> showMessagesSheet(BuildContext context,
    {VoidCallback? onChanged}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: AppColors.white,
    shape: _sheetShape,
    builder: (_) => _MessagesSheet(onChanged: onChanged),
  ).whenComplete(() => onChanged?.call());
}

class _MessagesSheet extends StatefulWidget {
  const _MessagesSheet({this.onChanged});
  final VoidCallback? onChanged;

  @override
  State<_MessagesSheet> createState() => _MessagesSheetState();
}

class _MessagesSheetState extends State<_MessagesSheet> {
  List<TicketSummary> _tickets = const [];
  bool _loading = true;
  String? _error;
  int _unread = 0;
  Timer? _poll;

  @override
  void initState() {
    super.initState();
    _load();
    _poll = Timer.periodic(
        const Duration(seconds: 20), (_) => _load(silent: true));
  }

  @override
  void dispose() {
    _poll?.cancel();
    super.dispose();
  }

  Future<void> _load({bool silent = false}) async {
    if (!silent) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }
    final r = await TicketApi.list();
    if (!mounted) return;
    setState(() {
      _loading = false;
      if (r.error != null) {
        if (_tickets.isEmpty) _error = r.error;
      } else {
        _tickets = r.tickets; // already sorted newest activity first
        _unread = r.unread;
        _error = null;
      }
    });
  }

  Future<void> _open(TicketSummary t) async {
    await showTicketThread(context, t.ticketNo);
    if (mounted) _load(silent: true);
  }

  @override
  Widget build(BuildContext context) {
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
            padding: const EdgeInsets.fromLTRB(20, 16, 8, 8),
            child: Row(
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
                const Text('MESSAGES',
                    style: TextStyle(
                        color: AppColors.navy,
                        fontSize: 13,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 1.8)),
                if (_unread > 0) ...[
                  const SizedBox(width: 10),
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: AppColors.accentRed,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text('$_unread new',
                        style: const TextStyle(
                            color: AppColors.white,
                            fontSize: 10.5,
                            fontWeight: FontWeight.w800)),
                  ),
                ],
                const Spacer(),
                IconButton(
                  onPressed: () => Navigator.of(context).pop(),
                  icon: const Icon(Icons.close, color: AppColors.navy),
                ),
              ],
            ),
          ),
          Expanded(child: _body(scroll)),
        ],
      ),
    );
  }

  Widget _body(ScrollController scroll) {
    if (_loading && _tickets.isEmpty) {
      return const Center(
        child: SizedBox(
          width: 22,
          height: 22,
          child: CircularProgressIndicator(
              strokeWidth: 2.4, color: AppColors.navy),
        ),
      );
    }
    if (_error != null && _tickets.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(_error!,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                      color: AppColors.textMuted, fontSize: 13, height: 1.45)),
              const SizedBox(height: 12),
              OutlinedButton.icon(
                onPressed: _load,
                icon: const Icon(Icons.refresh_rounded, size: 18),
                label: const Text('Try again',
                    style: TextStyle(fontWeight: FontWeight.w800)),
                style: OutlinedButton.styleFrom(
                  foregroundColor: AppColors.navy,
                  side: BorderSide(color: AppColors.navy.withOpacity(0.2)),
                ),
              ),
            ],
          ),
        ),
      );
    }
    if (_tickets.isEmpty) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.symmetric(horizontal: 32),
          child: Text(
            'No messages yet.\n\nOpen the chat assistant and type LIVE AGENT '
            'to start a conversation with our staff. Their replies show up '
            'here.',
            textAlign: TextAlign.center,
            style: TextStyle(
                color: AppColors.textMuted, fontSize: 13, height: 1.5),
          ),
        ),
      );
    }
    return RefreshIndicator(
      color: AppColors.navy,
      onRefresh: _load,
      child: ListView.separated(
        controller: scroll,
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
        itemCount: _tickets.length,
        separatorBuilder: (_, __) => const SizedBox(height: 10),
        itemBuilder: (_, i) =>
            _TicketTile(t: _tickets[i], onTap: () => _open(_tickets[i])),
      ),
    );
  }
}

class _TicketTile extends StatelessWidget {
  const _TicketTile({required this.t, required this.onTap});
  final TicketSummary t;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final color = _statusColor(t.status);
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
            border: Border.all(
              color: t.unread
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
                  color: AppColors.navy.withOpacity(0.08),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(_topicIcon(t.topic),
                    color: AppColors.navy, size: 18),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      t.subject.isEmpty ? t.topicLabel : t.subject,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: AppColors.navy,
                        fontSize: 13.5,
                        fontWeight:
                            t.unread ? FontWeight.w900 : FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '${t.ticketNo}${t.topicLabel.isEmpty ? '' : ' · ${t.topicLabel}'}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                          color: AppColors.textMuted, fontSize: 11.5),
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 8, vertical: 3),
                          decoration: BoxDecoration(
                            color: color.withOpacity(0.14),
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: Text(
                            t.statusLabel.isEmpty ? t.status : t.statusLabel,
                            style: TextStyle(
                                color: color,
                                fontSize: 10.5,
                                fontWeight: FontWeight.w800),
                          ),
                        ),
                        if (t.unread) ...[
                          const SizedBox(width: 6),
                          const Text('Staff replied',
                              style: TextStyle(
                                  color: AppColors.accentRed,
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w800)),
                        ],
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(_ago(t.sortTime),
                      style: const TextStyle(
                          color: AppColors.textMuted,
                          fontSize: 10.5,
                          fontWeight: FontWeight.w600)),
                  const SizedBox(height: 6),
                  if (t.unread)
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

// ============================================================================
// Ticket thread (conversation + reply box)
// ============================================================================

Future<void> showTicketThread(BuildContext context, String ticketNo) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: AppColors.white,
    shape: _sheetShape,
    builder: (_) => _ThreadSheet(ticketNo: ticketNo),
  );
}

enum _Kind { me, staff, bot, system }

class _Item {
  const _Item(this.text, this.kind, this.name, this.time);
  final String text;
  final _Kind kind;
  final String name;
  final DateTime? time;
}

class _ThreadSheet extends StatefulWidget {
  const _ThreadSheet({required this.ticketNo});
  final String ticketNo;

  @override
  State<_ThreadSheet> createState() => _ThreadSheetState();
}

class _ThreadSheetState extends State<_ThreadSheet> {
  final _input = TextEditingController();
  final _scroll = ScrollController();

  TicketThread? _thread;
  bool _loading = true;
  bool _sending = false;
  String? _error;
  String? _sendError;
  int _lastCount = 0;
  Timer? _poll;

  @override
  void initState() {
    super.initState();
    _load();
    _poll = Timer.periodic(const Duration(seconds: 12), (_) {
      if (!_sending) _load(silent: true);
    });
  }

  @override
  void dispose() {
    _poll?.cancel();
    _input.dispose();
    _scroll.dispose();
    super.dispose();
  }

  // Opening a thread marks it read on the server, so it stays read.
  Future<void> _load({bool silent = false}) async {
    final t = await TicketApi.detail(widget.ticketNo);
    if (!mounted) return;
    setState(() {
      _loading = false;
      if (t == null) {
        if (_thread == null) _error = 'Could not load this conversation.';
      } else {
        _thread = t;
        _error = null;
      }
    });
    final count = (_thread?.replies.length ?? 0) + 1;
    if (count != _lastCount) {
      _lastCount = count;
      _scrollToEnd();
    }
  }

  void _scrollToEnd() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_scroll.hasClients) return;
      _scroll.animateTo(
        _scroll.position.maxScrollExtent,
        duration: const Duration(milliseconds: 250),
        curve: Curves.easeOut,
      );
    });
  }

  Future<void> _send() async {
    final text = _input.text.trim();
    if (text.isEmpty || _sending) return;
    setState(() {
      _sending = true;
      _sendError = null;
    });
    final r = await TicketApi.reply(widget.ticketNo, text);
    if (!mounted) return;
    if (r.ok) {
      _input.clear();
      await _load(silent: true);
    } else {
      if (r.isClosed) await _load(silent: true);
      _sendError = r.message ?? 'Could not send your reply.';
    }
    if (mounted) setState(() => _sending = false);
  }

  Future<void> _close() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        title: const Text('Close this ticket?'),
        content: const Text(
            'You will not be able to reply any more. You can always start a '
            'new conversation by typing LIVE AGENT in the chat assistant.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(d, false),
              child: const Text('Keep open')),
          TextButton(
              onPressed: () => Navigator.pop(d, true),
              child: const Text('Close ticket')),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    final r = await TicketApi.close(widget.ticketNo);
    if (!mounted) return;
    if (!r.ok) setState(() => _sendError = r.message);
    await _load(silent: true);
  }

  List<_Item> _items(TicketThread t) {
    final items = <_Item>[
      t.ticket.fromChatbot
          ? _Item(t.message, _Kind.system, '', t.ticket.createdAt)
          : _Item(t.message, _Kind.me, 'You', t.ticket.createdAt),
    ];
    for (final r in t.replies) {
      items.add(_Item(
        r.message,
        r.fromStaff
            ? _Kind.staff
            : r.fromBot
                ? _Kind.bot
                : _Kind.me,
        r.fromStaff || r.fromBot ? r.senderName : 'You',
        r.createdAt,
      ));
    }
    return items;
  }

  @override
  Widget build(BuildContext context) {
    final mq = MediaQuery.of(context);
    final bottom = mq.viewInsets.bottom;
    final avail = mq.size.height - bottom - mq.padding.top - 12;
    final height = mq.size.height * 0.92 < avail ? mq.size.height * 0.92 : avail;
    final t = _thread;

    return Padding(
      padding: EdgeInsets.only(bottom: bottom),
      child: SizedBox(
        height: height,
        child: Column(
          children: [
            const SizedBox(height: 12),
            _grabber(),
            _header(t),
            Divider(height: 1, color: AppColors.navy.withOpacity(0.08)),
            Expanded(child: _messages(t)),
            if (t != null) _footer(t),
          ],
        ),
      ),
    );
  }

  Widget _header(TicketThread? t) {
    final status = t?.ticket.status ?? 'open';
    final color = _statusColor(status);
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 12, 8, 10),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  t == null
                      ? widget.ticketNo
                      : (t.ticket.subject.isEmpty
                          ? t.ticket.topicLabel
                          : t.ticket.subject),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                      color: AppColors.navy,
                      fontSize: 15,
                      fontWeight: FontWeight.w900),
                ),
                const SizedBox(height: 4),
                Row(
                  children: [
                    Flexible(
                      child: Text(widget.ticketNo,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                              color: AppColors.textMuted, fontSize: 11.5)),
                    ),
                    if (t != null) ...[
                      const SizedBox(width: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 8, vertical: 2),
                        decoration: BoxDecoration(
                          color: color.withOpacity(0.14),
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Text(
                          t.ticket.statusLabel.isEmpty
                              ? status
                              : t.ticket.statusLabel,
                          style: TextStyle(
                              color: color,
                              fontSize: 10.5,
                              fontWeight: FontWeight.w800),
                        ),
                      ),
                    ],
                  ],
                ),
              ],
            ),
          ),
          if (t != null && !t.ticket.isClosed)
            TextButton(
              onPressed: _close,
              child: const Text('Close ticket',
                  style:
                      TextStyle(fontSize: 12, fontWeight: FontWeight.w800)),
            ),
          IconButton(
            onPressed: () => Navigator.of(context).pop(),
            icon: const Icon(Icons.close, color: AppColors.navy),
          ),
        ],
      ),
    );
  }

  Widget _messages(TicketThread? t) {
    if (_loading && t == null) {
      return const Center(
        child: SizedBox(
          width: 22,
          height: 22,
          child: CircularProgressIndicator(
              strokeWidth: 2.4, color: AppColors.navy),
        ),
      );
    }
    if (t == null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(_error ?? 'Could not load this conversation.',
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                      color: AppColors.textMuted, fontSize: 13)),
              const SizedBox(height: 12),
              OutlinedButton(
                onPressed: () {
                  setState(() => _loading = true);
                  _load();
                },
                child: const Text('Try again'),
              ),
            ],
          ),
        ),
      );
    }
    final items = _items(t);
    return ListView.builder(
      controller: _scroll,
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
      itemCount: items.length,
      itemBuilder: (_, i) => _bubble(items[i]),
    );
  }

  Widget _bubble(_Item b) {
    final maxW = MediaQuery.of(context).size.width * 0.78;

    if (b.kind == _Kind.system) {
      return Container(
        margin: const EdgeInsets.symmetric(vertical: 8),
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: AppColors.navy.withOpacity(0.05),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Text(
          '${b.text}\n${_clock(b.time)}',
          textAlign: TextAlign.center,
          style: const TextStyle(
              color: AppColors.textMuted, fontSize: 11.5, height: 1.4),
        ),
      );
    }

    final mine = b.kind == _Kind.me;
    final staff = b.kind == _Kind.staff;
    final bg = mine
        ? AppColors.navy
        : staff
            ? _kGreen.withOpacity(0.12)
            : AppColors.offWhite;
    final fg = mine ? AppColors.white : AppColors.textDark;

    return Align(
      alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.symmetric(vertical: 4),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        constraints: BoxConstraints(maxWidth: maxW),
        decoration: BoxDecoration(
          color: bg,
          border: staff ? Border.all(color: _kGreen.withOpacity(0.4)) : null,
          borderRadius: BorderRadius.only(
            topLeft: const Radius.circular(16),
            topRight: const Radius.circular(16),
            bottomLeft: Radius.circular(mine ? 16 : 4),
            bottomRight: Radius.circular(mine ? 4 : 16),
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (!mine)
              Padding(
                padding: const EdgeInsets.only(bottom: 3),
                child: Text(b.name,
                    style: TextStyle(
                        color: staff ? _kGreen : AppColors.textMuted,
                        fontSize: 10.5,
                        fontWeight: FontWeight.w800)),
              ),
            Text(b.text,
                style: TextStyle(color: fg, fontSize: 13.5, height: 1.4)),
            const SizedBox(height: 4),
            Text(_clock(b.time),
                style: TextStyle(
                    color: mine
                        ? Colors.white.withOpacity(0.65)
                        : AppColors.textMuted,
                    fontSize: 9.5)),
          ],
        ),
      ),
    );
  }

  Widget _footer(TicketThread t) {
    if (t.ticket.isClosed) {
      final by = t.ticket.closedBy == 'user' ? 'by you' : 'by our staff';
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.fromLTRB(20, 14, 20, 24),
        color: AppColors.offWhite,
        child: Text(
          'This ticket was closed $by, so it can no longer be replied to. '
          'Need something else? Open the chat assistant and type LIVE AGENT '
          'to start a new conversation.',
          textAlign: TextAlign.center,
          style: const TextStyle(
              color: AppColors.textMuted, fontSize: 12, height: 1.45),
        ),
      );
    }
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 6, 16, 16),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (_sendError != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Text(_sendError!,
                  style: const TextStyle(
                      color: AppColors.accentRed,
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600)),
            ),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _input,
                  minLines: 1,
                  maxLines: 4,
                  maxLength: 3000,
                  textInputAction: TextInputAction.newline,
                  decoration: InputDecoration(
                    counterText: '',
                    hintText: 'Write a reply',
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
                  onTap: _sending ? null : _send,
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: _sending
                        ? const SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(
                                strokeWidth: 2, color: AppColors.white),
                          )
                        : const Icon(Icons.send_rounded,
                            color: AppColors.white, size: 20),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}