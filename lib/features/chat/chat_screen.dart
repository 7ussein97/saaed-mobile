import 'dart:async';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../core/constants/app_constants.dart';
import '../../core/l10n/app_localizations.dart';
import '../../core/services/api_service.dart';
import '../../core/services/realtime_service.dart';
import '../../core/theme/app_colors.dart';
import '../../data/models/models.dart';
import '../../shared/widgets/language_switcher.dart';

/// In-app chat between the customer and the assigned provider for one request.
///
/// History is loaded over REST; live messages arrive via the SignalR
/// `ChatMessage` event on the request group (both sides already join
/// "request:{id}" while tracking).
class ChatScreen extends StatefulWidget {
  final int requestId;
  final bool isProvider;
  final ApiService api;
  final RealtimeService? realtime;
  final String? peerName;

  const ChatScreen({
    super.key,
    required this.requestId,
    required this.isProvider,
    required this.api,
    this.realtime,
    this.peerName,
  });

  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> {
  final _textController = TextEditingController();
  final _scrollController = ScrollController();
  List<ChatMessageModel> _messages = const [];
  bool _loading = true;
  bool _sending = false;
  bool _polling = false;
  Timer? _pollTimer;

  @override
  void initState() {
    super.initState();
    _loadHistory();
    // Per-handler subscriptions: the state manager's badge counter listens to
    // 'ChatMessage' on this same connection and must survive our dispose.
    widget.realtime?.on('ChatMessage', _onChatMessage);
    widget.realtime?.on('MessagesRead', _onMessagesRead);
    // Safety net: a chat left open while the hub is down would otherwise never
    // see another message. Push stays the primary path — the merge is by id.
    _pollTimer = Timer.periodic(
      AppConstants.fallbackPollInterval,
      (_) => _pollMessages(),
    );
  }

  @override
  void dispose() {
    _pollTimer?.cancel();
    widget.realtime?.off('ChatMessage', handler: _onChatMessage);
    widget.realtime?.off('MessagesRead', handler: _onMessagesRead);
    _textController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  Future<void> _loadHistory() async {
    final messages = await widget.api.getMessages(widget.requestId);
    if (!mounted) return;
    // A pushed message can land while this GET is in flight — merge rather than
    // replace so it isn't dropped until the next poll.
    final byId = {for (final m in messages) m.id: m};
    setState(() {
      _messages = [
        ...messages,
        for (final m in _messages)
          if (!byId.containsKey(m.id)) m,
      ]..sort(_chronological);
      _loading = false;
    });
    _scrollToBottom();
    widget.api.markMessagesRead(widget.requestId);
  }

  /// Re-fetch the thread and fold in anything the hub did not deliver: messages
  /// we have never seen, and read receipts on our own. Returns without touching
  /// the list (so the scroll position is left alone) when nothing is new.
  Future<void> _pollMessages() async {
    if (_loading || _polling) return;
    _polling = true;
    final fetched = await widget.api.getMessages(widget.requestId);
    _polling = false;
    if (!mounted || fetched.isEmpty) return;

    final byId = {for (final m in _messages) m.id: m};
    final added = <ChatMessageModel>[];
    var changed = false;
    for (final message in fetched) {
      final known = byId[message.id];
      if (known == null) {
        added.add(message);
        changed = true;
      } else if (known.readAt == null && message.readAt != null) {
        byId[message.id] = known.copyWith(readAt: message.readAt);
        changed = true;
      }
    }
    if (!changed) return;

    setState(() {
      _messages = [
        for (final m in _messages) byId[m.id] ?? m,
        ...added,
      ]..sort(_chronological);
    });
    if (added.isEmpty) return;
    if (added.any((m) => m.senderIsProvider != widget.isProvider)) {
      widget.api.markMessagesRead(widget.requestId);
    }
    _scrollToBottom();
  }

  /// Ascending by send time, id breaking ties. The thread is rendered in list
  /// order, so a message the hub never pushed has to fall into its real place
  /// rather than after everything already held locally.
  static int _chronological(ChatMessageModel a, ChatMessageModel b) {
    final bySentAt = a.sentAt.compareTo(b.sentAt);
    return bySentAt != 0 ? bySentAt : a.id.compareTo(b.id);
  }

  void _onChatMessage(List<Object?>? args) {
    try {
      final payload = (args != null && args.isNotEmpty) ? args.first : null;
      if (payload is! Map) return;
      final message =
          ChatMessageModel.fromJson(Map<String, dynamic>.from(payload));
      if (message.requestId != widget.requestId) return;
      _addMessage(message);
      if (message.senderIsProvider != widget.isProvider) {
        widget.api.markMessagesRead(widget.requestId);
      }
    } catch (e) {
      debugPrint('Error parsing chat payload: $e');
    }
  }

  void _onMessagesRead(List<Object?>? args) {
    try {
      final payload = (args != null && args.isNotEmpty) ? args.first : null;
      if (payload is! Map) return;
      if ((payload['requestId'] as num?)?.toInt() != widget.requestId) return;
      if (payload['readerIsProvider'] == widget.isProvider) return;
      final readAt =
          ChatMessageModel.parseUtc(payload['readAt']) ?? DateTime.now();
      if (!mounted) return;
      setState(() {
        _messages = _messages
            .map((m) => m.senderIsProvider == widget.isProvider &&
                    m.readAt == null
                ? m.copyWith(readAt: readAt)
                : m)
            .toList();
      });
    } catch (e) {
      debugPrint('Error parsing MessagesRead payload: $e');
    }
  }

  void _addMessage(ChatMessageModel message) {
    if (!mounted) return;
    // The hub echoes our own sends back to the request group — dedupe by id.
    if (_messages.any((m) => m.id == message.id)) return;
    // Arrival order is not send order: a peer message stored before our own
    // reply can reach us after it, so place it by [_chronological] like the
    // poll does instead of pinning it to the tail.
    setState(() => _messages = [..._messages, message]..sort(_chronological));
    _scrollToBottom();
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_scrollController.hasClients) return;
      _scrollController.animateTo(
        _scrollController.position.maxScrollExtent,
        duration: const Duration(milliseconds: 200),
        curve: Curves.easeOut,
      );
    });
  }

  Future<void> _send() async {
    final text = _textController.text.trim();
    if (text.isEmpty || _sending) return;
    setState(() => _sending = true);
    final sent = await widget.api.sendMessage(widget.requestId, text);
    if (!mounted) return;
    setState(() => _sending = false);
    if (sent != null) {
      _textController.clear();
      _addMessage(sent);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final title = widget.peerName?.trim().isNotEmpty == true
        ? widget.peerName!
        : (widget.isProvider ? l10n.chatWithCustomer : l10n.chatWithProvider);

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        title: Text(title),
        actions: const [LanguageSwitcherAction()],
      ),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: _loading
                  ? const Center(
                      child: CircularProgressIndicator(color: AppColors.primary))
                  : _messages.isEmpty
                      ? _buildEmpty(context, l10n)
                      : ListView.builder(
                          controller: _scrollController,
                          padding: const EdgeInsets.all(16),
                          itemCount: _messages.length,
                          itemBuilder: (context, i) =>
                              _MessageBubble(
                                message: _messages[i],
                                isOwn: _messages[i].senderIsProvider ==
                                    widget.isProvider,
                              ),
                        ),
            ),
            _buildInputBar(context, l10n),
          ],
        ),
      ),
    );
  }

  Widget _buildEmpty(BuildContext context, AppLocalizations l10n) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.chat_bubble_outline,
              size: 48, color: Theme.of(context).colorScheme.onSurfaceVariant),
          const SizedBox(height: 12),
          Text(l10n.noMessagesYet,
              style: Theme.of(context).textTheme.bodyMedium),
        ],
      ),
    );
  }

  Widget _buildInputBar(BuildContext context, AppLocalizations l10n) {
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surface,
        border: Border(
            top: BorderSide(color: Theme.of(context).colorScheme.outline)),
      ),
      child: Row(
        children: [
          Expanded(
            child: TextField(
              controller: _textController,
              textInputAction: TextInputAction.send,
              maxLength: 500,
              decoration: InputDecoration(
                counterText: '',
                hintText: l10n.typeMessage,
                filled: true,
                fillColor: Theme.of(context).scaffoldBackgroundColor,
                contentPadding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(24),
                  borderSide: BorderSide(
                      color: Theme.of(context).colorScheme.outline),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(24),
                  borderSide: BorderSide(
                      color: Theme.of(context).colorScheme.outline),
                ),
              ),
              onSubmitted: (_) => _send(),
            ),
          ),
          const SizedBox(width: 8),
          Material(
            color: AppColors.primary,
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
                            color: Colors.white, strokeWidth: 2),
                      )
                    : const Icon(Icons.send, color: Colors.white, size: 20),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _MessageBubble extends StatelessWidget {
  final ChatMessageModel message;
  final bool isOwn;

  const _MessageBubble({required this.message, required this.isOwn});

  @override
  Widget build(BuildContext context) {
    final time = DateFormat('h:mm a').format(message.sentAt.toLocal());
    return Align(
      alignment: isOwn ? AlignmentDirectional.centerEnd : AlignmentDirectional.centerStart,
      child: Container(
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        constraints: BoxConstraints(
          maxWidth: MediaQuery.of(context).size.width * 0.75,
        ),
        decoration: BoxDecoration(
          color: isOwn
              ? AppColors.primary
              : Theme.of(context).colorScheme.surfaceContainerHighest,
          borderRadius: BorderRadiusDirectional.only(
            topStart: const Radius.circular(16),
            topEnd: const Radius.circular(16),
            bottomStart: Radius.circular(isOwn ? 16 : 4),
            bottomEnd: Radius.circular(isOwn ? 4 : 16),
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              message.text,
              style: TextStyle(
                fontSize: 15,
                color: isOwn
                    ? Colors.white
                    : Theme.of(context).colorScheme.onSurface,
              ),
            ),
            const SizedBox(height: 4),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  time,
                  style: TextStyle(
                    fontSize: 11,
                    color: isOwn
                        ? Colors.white.withValues(alpha: 0.75)
                        : Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
                if (isOwn) ...[
                  const SizedBox(width: 4),
                  Icon(
                    message.readAt != null ? Icons.done_all : Icons.done,
                    size: 14,
                    color: message.readAt != null
                        ? AppColors.accentLight
                        : Colors.white.withValues(alpha: 0.6),
                  ),
                ],
              ],
            ),
          ],
        ),
      ),
    );
  }
}
