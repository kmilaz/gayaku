import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../services/ai_stylist_service.dart';
import '../services/auth_service.dart';
import '../state/outfit_store.dart';
import '../theme/app_theme.dart';
import '../widgets/app_snackbar.dart';
import '../widgets/greeting_header.dart';
import '../widgets/placeholder_image.dart';
import 'wardrobe_item_detail_screen.dart';

class ChatMessage {
  ChatMessage({
    required this.isUser,
    required this.text,
    required this.timestamp,
    this.options = const [],
    this.generalAdvice,
  });

  final bool isUser;
  final String text;
  final DateTime timestamp;
  final List<StylistOutfitOption> options;
  final String? generalAdvice;

  Map<String, dynamic> toJson() => {
    'is_user': isUser,
    'text': text,
    'timestamp': timestamp.toIso8601String(),
    'general_advice': generalAdvice,
    'options': options.map((o) => o.toJson()).toList(),
  };

  factory ChatMessage.fromJson(Map<String, dynamic> json) {
    final rawOptions = json['options'] as List? ?? const [];
    final parsedOptions = rawOptions
        .whereType<Map>()
        .map((e) => StylistOutfitOption.fromJson(Map<String, dynamic>.from(e)))
        .toList();
    return ChatMessage(
      isUser: json['is_user'] == true,
      text: (json['text'] ?? '').toString(),
      timestamp:
          DateTime.tryParse((json['timestamp'] ?? '').toString()) ??
          DateTime.now(),
      options: parsedOptions,
      generalAdvice: json['general_advice']?.toString(),
    );
  }
}

class AiStylistChatScreen extends StatefulWidget {
  const AiStylistChatScreen({super.key, this.initialQuery});

  final String? initialQuery;

  @override
  State<AiStylistChatScreen> createState() => _AiStylistChatScreenState();
}

class _AiStylistChatScreenState extends State<AiStylistChatScreen> {
  final TextEditingController _textController = TextEditingController();
  final ScrollController _scrollController = ScrollController();
  final List<ChatMessage> _messages = [];
  final Set<String> _savedOptionKeys = <String>{};
  List<StylistChatSessionData> _sessions = const [];
  late String _currentSessionId;
  bool _isThinking = false;

  static List<String> _quickPromptSuggestions(bool isId) => isId
      ? const [
          'Outfit ngampus santai',
          'Kondangan formal',
          'Meeting & presentasi',
          'Nongkrong kasual',
        ]
      : const [
          'Casual campus outfit',
          'Formal wedding guest',
          'Meeting & presentation',
          'Casual hangout',
        ];

  static final RegExp _uuidPattern = RegExp(
    r'^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$',
  );

  @override
  void initState() {
    super.initState();
    _currentSessionId = _newSessionId();

    // Friendly opening message from AI Stylist explaining free-form input
    _messages.add(_buildGreetingMessage());
    _restoreLatestSessionAndHandleInitialQuery();
  }

  String _newSessionId() => 'session-${DateTime.now().microsecondsSinceEpoch}';

  ChatMessage _buildGreetingMessage() => ChatMessage(
    isUser: false,
    text: isIndonesian
        ? 'Halo! Aku AI Stylist pribadimu. Kamu bisa bebas menanyakan rekomendasi outfit untuk acara apa saja, preferensi warna, atau gaya tertentu (misalnya: wisuda teman, ngampus santai, meeting formal, hingga paduan warna netral). Ceritakan apa yang kamu butuhkan!'
        : 'Hi! I am your personal AI Stylist. Feel free to ask for outfit recommendations for any occasion, color preference, or style (e.g., graduation, casual campus, formal meeting, or neutral palette). Tell me what you need!',
    timestamp: DateTime.now(),
  );

  bool get _isEmptyNewSession =>
      !_messages.any((m) => m.isUser) && !_isThinking;

  Future<void> _restoreLatestSessionAndHandleInitialQuery() async {
    final sessions = await aiStylistService.loadChatSessions();
    if (!mounted) return;

    final initial = widget.initialQuery?.trim();
    if (initial != null && initial.isNotEmpty) {
      setState(() {
        _sessions = sessions;
      });
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _handleSend(initial);
      });
      return;
    }

    if (sessions.isNotEmpty) {
      final latest = sessions.first;
      final restored = latest.messages.map(ChatMessage.fromJson).toList();
      if (restored.isNotEmpty) {
        setState(() {
          _sessions = sessions;
          _currentSessionId = latest.id;
          _messages
            ..clear()
            ..addAll(restored);
        });
        _scrollToBottom();
      }
    }
  }

  Future<void> _persistHistory() async {
    await aiStylistService.upsertChatSession(
      sessionId: _currentSessionId,
      messages: _messages.map((m) => m.toJson()).toList(),
    );
    final updated = await aiStylistService.loadChatSessions();
    if (mounted) {
      setState(() {
        _sessions = updated;
      });
    }
  }

  void _startNewChat() {
    setState(() {
      _currentSessionId = _newSessionId();
      _messages
        ..clear()
        ..add(_buildGreetingMessage());
      _savedOptionKeys.clear();
      _isThinking = false;
    });
  }

  void _openSession(StylistChatSessionData session) {
    final restored = session.messages.map(ChatMessage.fromJson).toList();
    setState(() {
      _currentSessionId = session.id;
      _messages
        ..clear()
        ..addAll(restored.isEmpty ? [_buildGreetingMessage()] : restored);
      _savedOptionKeys.clear();
      _isThinking = false;
    });
    _scrollToBottom();
  }

  String _formatIndonesianDateTime(DateTime dateTime) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final target = DateTime(dateTime.year, dateTime.month, dateTime.day);
    final diffDays = today.difference(target).inDays;

    final hh = dateTime.hour.toString().padLeft(2, '0');
    final mm = dateTime.minute.toString().padLeft(2, '0');
    final timePart = '$hh:$mm';

    if (diffDays == 0) {
      return isIndonesian ? 'Hari ini • $timePart' : 'Today • $timePart';
    }
    if (diffDays == 1) {
      return isIndonesian ? 'Kemarin • $timePart' : 'Yesterday • $timePart';
    }

    const months = [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'Mei',
      'Jun',
      'Jul',
      'Agu',
      'Sep',
      'Okt',
      'Nov',
      'Des',
    ];
    final monthName = months[dateTime.month - 1];
    return '${dateTime.day} $monthName ${dateTime.year} • $timePart';
  }

  Future<void> _showHistoryBottomSheet() async {
    final loaded = await aiStylistService.loadChatSessions();
    if (!mounted) return;
    setState(() {
      _sessions = loaded;
    });

    final palette = AppColors.of(context);
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: palette.sheet,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (sheetContext) {
        return StatefulBuilder(
          builder: (context, setSheetState) {
            return SafeArea(
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  maxHeight: MediaQuery.of(context).size.height * 0.7,
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const SizedBox(height: 10),
                    Container(
                      width: 40,
                      height: 4,
                      decoration: BoxDecoration(
                        color: palette.surfaceMuted,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(20, 14, 16, 10),
                      child: Row(
                        children: [
                          Icon(
                            Icons.history_rounded,
                            color: palette.action,
                            size: 20,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              isIndonesian ? 'Riwayat Obrolan' : 'Chat History',
                              style: GoogleFonts.bricolageGrotesque(
                                fontSize: 17,
                                fontWeight: FontWeight.bold,
                                color: palette.ink,
                              ),
                            ),
                          ),
                          Text(
                            isIndonesian
                                ? '${_sessions.length} sesi'
                                : '${_sessions.length} sessions',
                            style: TextStyle(
                              fontSize: 12,
                              color: palette.inkMuted,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Divider(height: 1, color: palette.surfaceMuted),
                    if (_sessions.isEmpty)
                      Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 24,
                          vertical: 32,
                        ),
                        child: Column(
                          children: [
                            Icon(
                              Icons.chat_bubble_outline_rounded,
                              size: 36,
                              color: palette.inkMuted,
                            ),
                            const SizedBox(height: 10),
                            Text(
                              isIndonesian
                                  ? 'Belum ada riwayat obrolan tersimpan.'
                                  : 'No saved chat history yet.',
                              style: TextStyle(
                                fontSize: 13.5,
                                color: palette.inkMuted,
                              ),
                            ),
                          ],
                        ),
                      )
                    else
                      Flexible(
                        child: ListView.separated(
                          shrinkWrap: true,
                          padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
                          itemCount: _sessions.length,
                          separatorBuilder: (_, _) => const SizedBox(height: 8),
                          itemBuilder: (context, idx) {
                            final session = _sessions[idx];
                            final isActive = session.id == _currentSessionId;
                            return Material(
                              color: isActive
                                  ? palette.action.withValues(alpha: 0.12)
                                  : palette.canvas,
                              borderRadius: BorderRadius.circular(14),
                              child: InkWell(
                                borderRadius: BorderRadius.circular(14),
                                onTap: () {
                                  Navigator.of(sheetContext).pop();
                                  _openSession(session);
                                },
                                child: Container(
                                  padding: const EdgeInsets.fromLTRB(
                                    14,
                                    10,
                                    6,
                                    10,
                                  ),
                                  decoration: BoxDecoration(
                                    borderRadius: BorderRadius.circular(14),
                                    border: Border.all(
                                      color: isActive
                                          ? palette.action.withValues(
                                              alpha: 0.4,
                                            )
                                          : palette.surfaceMuted,
                                    ),
                                  ),
                                  child: Row(
                                    children: [
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              session.title,
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: TextStyle(
                                                fontSize: 13.5,
                                                fontWeight: FontWeight.w600,
                                                color: palette.ink,
                                              ),
                                            ),
                                            const SizedBox(height: 3),
                                            Text(
                                              _formatIndonesianDateTime(
                                                session.updatedAt,
                                              ),
                                              style: TextStyle(
                                                fontSize: 11.5,
                                                color: palette.inkMuted,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                      IconButton(
                                        icon: Icon(
                                          Icons.delete_outline_rounded,
                                          size: 20,
                                          color: palette.inkMuted,
                                        ),
                                        tooltip: isIndonesian
                                            ? 'Hapus Sesi'
                                            : 'Delete Session',
                                        onPressed: () async {
                                          await aiStylistService
                                              .deleteChatSession(session.id);
                                          final refreshed =
                                              await aiStylistService
                                                  .loadChatSessions();
                                          if (!mounted) return;
                                          setState(() {
                                            _sessions = refreshed;
                                          });
                                          setSheetState(() {});
                                          if (session.id == _currentSessionId) {
                                            _startNewChat();
                                          }
                                        },
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            );
                          },
                        ),
                      ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  @override
  void dispose() {
    _textController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollController.hasClients) {
        _scrollController.animateTo(
          _scrollController.position.maxScrollExtent,
          duration: const Duration(milliseconds: 300),
          curve: Curves.easeOut,
        );
      }
    });
  }

  Future<void> _handleSend(String query) async {
    final cleanQuery = query.trim();
    if (cleanQuery.isEmpty || _isThinking) return;

    _textController.clear();

    setState(() {
      _messages.add(
        ChatMessage(isUser: true, text: cleanQuery, timestamp: DateTime.now()),
      );
      _isThinking = true;
    });
    _scrollToBottom();
    _persistHistory();

    // Build recent chat history (last 6 messages before the current prompt)
    final priorMessages = _messages.length > 1
        ? _messages.sublist(1, _messages.length - 1)
        : const <ChatMessage>[];
    final recentTurns =
        (priorMessages.length > 6
                ? priorMessages.sublist(priorMessages.length - 6)
                : priorMessages)
            .map((m) => StylistChatTurn(isUser: m.isUser, text: m.text))
            .toList();

    // Process through AiStylistService
    try {
      final response = await aiStylistService.recommend(
        query: cleanQuery,
        history: recentTurns,
      );

      if (!mounted) return;

      setState(() {
        _messages.add(
          ChatMessage(
            isUser: false,
            text: response.message,
            timestamp: DateTime.now(),
            options: response.options,
            generalAdvice: response.generalAdvice,
          ),
        );
        _isThinking = false;
      });
      _scrollToBottom();
      await _persistHistory();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _messages.add(
          ChatMessage(
            isUser: false,
            text: isIndonesian
                ? 'Maaf, terjadi kendala saat memproses permintaanmu. Coba sampaikan gayamu dengan kata kunci acara atau warna ya.'
                : 'Sorry, something went wrong while processing your request. Try describing your style with an occasion or color keyword.',
            timestamp: DateTime.now(),
          ),
        );
        _isThinking = false;
      });
      _scrollToBottom();
      await _persistHistory();
    }
  }

  Future<void> _saveOptionToFavorites(
    BuildContext context,
    StylistOutfitOption option,
  ) async {
    final optionKey = _optionKey(option);
    if (_savedOptionKeys.contains(optionKey)) return;

    try {
      final safeName = option.title.trim().length > 80
          ? option.title.trim().substring(0, 80)
          : option.title.trim();
      final validUuidIds = option.items
          .map((i) => i.id)
          .where((id) => _uuidPattern.hasMatch(id))
          .toList();

      final outfit = SavedOutfit(
        id: newOutfitId(),
        name: safeName.isEmpty
            ? (isIndonesian ? 'Rekomendasi AI Stylist' : 'AI Stylist Pick')
            : safeName,
        itemIds: validUuidIds,
        threshold: 0.80,
        favorite: true,
      );
      await saveOutfit(outfit);

      if (mounted) {
        setState(() {
          _savedOptionKeys.add(optionKey);
        });
      }
      if (context.mounted) {
        showSuccessSnackBar(
          context,
          isIndonesian
              ? 'Kombinasi tersimpan di Favorit'
              : 'Combination saved to Favorites',
        );
      }
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              isIndonesian
                  ? 'Gagal menyimpan favorit: $e'
                  : 'Failed to save favorite: $e',
            ),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  String _optionKey(StylistOutfitOption option) =>
      '${option.source.name}:${option.title}:${option.items.map((i) => i.id).join(',')}';

  IconData _iconForCategory(String category) => switch (category) {
    'Tops' => Icons.checkroom_outlined,
    'Bottoms' => Icons.accessibility_new_outlined,
    'Outerwear' => Icons.dry_cleaning_outlined,
    'Shoes' || 'Footwear' => Icons.hiking_outlined,
    'Accessories' => Icons.watch_outlined,
    _ => Icons.checkroom_outlined,
  };

  @override
  Widget build(BuildContext context) {
    final palette = AppColors.of(context);
    return ValueListenableBuilder<String>(
      valueListenable: globalLanguage,
      builder: (context, langCode, _) {
        final isId = langCode == 'id';
        final prompts = _quickPromptSuggestions(isId);
        return Scaffold(
          backgroundColor: palette.canvas,
          body: DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  palette.accentTint.withValues(alpha: 0.78),
                  palette.canvas.withValues(alpha: 0.0),
                  palette.action.withValues(alpha: 0.07),
                ],
                stops: const [0.0, 0.48, 1.0],
              ),
            ),
            child: SafeArea(
              child: Column(
                children: [
                  _buildTopBar(palette, isId),
                  Expanded(
                    child: _isEmptyNewSession
                        ? _buildModernEmptyState(palette, isId)
                        : ListView.builder(
                            controller: _scrollController,
                            padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
                            itemCount: _messages.length + (_isThinking ? 1 : 0),
                            itemBuilder: (context, index) {
                              if (index < _messages.length) {
                                return _buildMessageItem(
                                  palette,
                                  _messages[index],
                                );
                              }
                              if (_isThinking && index == _messages.length) {
                                return _buildThinkingBubble(palette, isId);
                              }
                              return const SizedBox.shrink();
                            },
                          ),
                  ),
                  if (_isEmptyNewSession) _buildQuickPrompts(palette, prompts),
                  _buildComposer(palette, isId),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildTopBar(AppPalette palette, bool isId) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
      child: Row(
        children: [
          _StylistRoundButton(
            icon: Icons.arrow_back_rounded,
            tooltip: isId ? 'Kembali' : 'Back',
            onTap: () => Navigator.of(context).pop(),
          ),
          const Spacer(),
          _StylistRoundButton(
            icon: Icons.history_rounded,
            tooltip: isId ? 'Riwayat Obrolan' : 'Chat History',
            onTap: _showHistoryBottomSheet,
          ),
          const SizedBox(width: 8),
          _StylistRoundButton(
            icon: Icons.add_comment_outlined,
            tooltip: isId ? 'Obrolan Baru' : 'New Chat',
            onTap: _startNewChat,
          ),
        ],
      ),
    );
  }

  Widget _buildQuickPrompts(AppPalette palette, List<String> prompts) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
      child: Wrap(
        alignment: WrapAlignment.center,
        spacing: 8,
        runSpacing: 8,
        children: [
          for (final prompt in prompts)
            Material(
              color: palette.sheet.withValues(alpha: 0.78),
              borderRadius: AppRadius.pill,
              child: InkWell(
                borderRadius: AppRadius.pill,
                onTap: () => _handleSend(prompt),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 9,
                  ),
                  child: Text(
                    prompt,
                    style: GoogleFonts.inter(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w500,
                      color: palette.ink,
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildComposer(AppPalette palette, bool isId) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
      child: Container(
        padding: const EdgeInsets.fromLTRB(10, 6, 6, 6),
        decoration: BoxDecoration(
          color: palette.sheet.withValues(alpha: 0.94),
          borderRadius: AppRadius.pill,
          border: Border.all(
            color: palette.surfaceMuted.withValues(alpha: 0.7),
          ),
          boxShadow: const [AppDecorations.panelShadow],
        ),
        child: Row(
          children: [
            _StylistOrb(size: 32),
            const SizedBox(width: 10),
            Expanded(
              child: TextField(
                controller: _textController,
                textCapitalization: TextCapitalization.sentences,
                textInputAction: TextInputAction.send,
                onSubmitted: _handleSend,
                style: TextStyle(fontSize: 14, color: palette.ink),
                decoration: InputDecoration(
                  hintText: isId ? 'Tanya apa saja...' : 'Ask anything...',
                  hintStyle: TextStyle(fontSize: 13.5, color: palette.inkMuted),
                  border: InputBorder.none,
                  isDense: true,
                  contentPadding: const EdgeInsets.symmetric(vertical: 12),
                ),
              ),
            ),
            const SizedBox(width: 8),
            Material(
              color: palette.action,
              shape: const CircleBorder(),
              child: InkWell(
                customBorder: const CircleBorder(),
                onTap: _isThinking
                    ? null
                    : () => _handleSend(_textController.text),
                child: SizedBox(
                  width: 42,
                  height: 42,
                  child: Icon(
                    Icons.arrow_upward_rounded,
                    color: palette.onAction,
                    size: 21,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildModernEmptyState(AppPalette palette, bool isId) {
    return LayoutBuilder(
      builder: (context, constraints) {
        return SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
          child: ConstrainedBox(
            constraints: BoxConstraints(
              minHeight: (constraints.maxHeight - 24).clamp(
                0.0,
                double.infinity,
              ),
            ),
            child: Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    GreetingHeader.greetingFor(DateTime.now()),
                    textAlign: TextAlign.center,
                    style: GoogleFonts.bricolageGrotesque(
                      fontSize: 27,
                      height: 1.2,
                      fontWeight: FontWeight.w500,
                      color: palette.ink,
                    ),
                  ),
                  ValueListenableBuilder<String>(
                    valueListenable: globalUserName,
                    builder: (context, currentName, _) => Text(
                      currentName.isNotEmpty ? currentName : 'User',
                      textAlign: TextAlign.center,
                      style: GoogleFonts.bricolageGrotesque(
                        fontSize: 36,
                        height: 1.15,
                        fontWeight: FontWeight.w600,
                        color: palette.ink,
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    isId
                        ? 'Asisten Gaya AI pribadimu'
                        : 'Your AI Fashion Assistant',
                    textAlign: TextAlign.center,
                    style: GoogleFonts.inter(
                      fontSize: 14.5,
                      height: 1.4,
                      color: palette.inkMuted,
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildThinkingBubble(AppPalette palette, bool isId) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const _StylistOrb(size: 32),
          const SizedBox(width: 10),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              color: palette.sheet.withValues(alpha: 0.92),
              borderRadius: AppRadius.panel,
              border: Border.all(
                color: palette.surfaceMuted.withValues(alpha: 0.6),
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                SizedBox(
                  width: 14,
                  height: 14,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    valueColor: AlwaysStoppedAnimation(palette.action),
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  isId
                      ? 'Stylist sedang mencocokkan lemarimu...'
                      : 'Stylist is matching your wardrobe...',
                  style: TextStyle(
                    fontSize: 13,
                    fontStyle: FontStyle.italic,
                    color: palette.inkMuted,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMessageItem(AppPalette palette, ChatMessage message) {
    if (message.isUser) {
      return Align(
        alignment: Alignment.centerRight,
        child: Container(
          margin: const EdgeInsets.only(bottom: 16, left: 48),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          decoration: BoxDecoration(
            color: palette.accentTint,
            borderRadius: AppRadius.panel,
          ),
          child: Text(
            message.text,
            style: TextStyle(
              fontSize: 14,
              height: 1.4,
              color: palette.ink,
              fontWeight: FontWeight.w500,
            ),
          ),
        ),
      );
    }

    // AI Message Bubble
    return Padding(
      padding: const EdgeInsets.only(bottom: 20),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const _StylistOrb(size: 32),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Chat explanation bubble
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: palette.sheet.withValues(alpha: 0.92),
                    borderRadius: AppRadius.panel,
                    border: Border.all(
                      color: palette.surfaceMuted.withValues(alpha: 0.6),
                    ),
                  ),
                  child: Text(
                    message.text,
                    style: TextStyle(
                      fontSize: 14,
                      height: 1.45,
                      color: palette.ink,
                    ),
                  ),
                ),

                // General Advice Card (Fallback when wardrobe items are missing)
                if (message.generalAdvice != null) ...[
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: palette.accent.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(
                        color: palette.accent.withValues(alpha: 0.3),
                      ),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Icon(
                          Icons.lightbulb_outline,
                          color: palette.accentInk,
                          size: 20,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                isIndonesian
                                    ? 'Panduan Gaya Rekomendasi'
                                    : 'Style Recommendation Guide',
                                style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.bold,
                                  color: palette.accentInk,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                message.generalAdvice!,
                                style: TextStyle(
                                  fontSize: 12.5,
                                  height: 1.4,
                                  color: palette.ink,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ],

                // Outfit Options Cards
                if (message.options.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  ...message.options.map(
                    (opt) => _buildOutfitOptionCard(palette, opt),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildOutfitOptionCard(
    AppPalette palette,
    StylistOutfitOption option,
  ) {
    final isSaved = _savedOptionKeys.contains(_optionKey(option));
    final isWardrobeSource =
        option.source == StylistRecommendationSource.wardrobe;

    return Padding(
      padding: const EdgeInsets.only(bottom: 18),
      child: Container(
        decoration: BoxDecoration(
          color: palette.sheet,
          borderRadius: AppRadius.hero,
          boxShadow: const [AppDecorations.cardShadow],
        ),
        clipBehavior: Clip.antiAlias,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 12, 12, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  _OutfitChip(
                    label: option.styleTag,
                    background: palette.accentTint,
                    foreground: palette.accentInk,
                  ),
                  const Spacer(),
                  _OutfitChip(
                    label: '${option.matchScore}% Match',
                    background: palette.accentTint.withValues(alpha: 0.65),
                    foreground: palette.accentInk,
                    icon: Icons.check_circle_outline,
                  ),
                ],
              ),
              const SizedBox(height: 10),
              SizedBox(
                height: 286,
                child: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    Positioned(
                      left: 0,
                      right: 0,
                      top: 0,
                      bottom: 20,
                      child: ClipRRect(
                        borderRadius: AppRadius.panel,
                        child: Container(
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                              colors: [
                                palette.surfaceMuted,
                                palette.accentTint.withValues(alpha: 0.55),
                              ],
                            ),
                          ),
                          padding: const EdgeInsets.fromLTRB(10, 68, 10, 28),
                          child: _buildOutfitCollage(
                            palette,
                            option,
                            isWardrobeSource,
                          ),
                        ),
                      ),
                    ),
                    Positioned(
                      top: 14,
                      left: 14,
                      right: 14,
                      child: Text(
                        option.title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: GoogleFonts.bricolageGrotesque(
                          fontSize: 19,
                          height: 1.2,
                          fontWeight: FontWeight.w700,
                          color: palette.ink,
                        ),
                      ),
                    ),
                    Positioned(
                      left: 0,
                      right: 0,
                      bottom: 0,
                      child: Center(
                        child: _buildSavePill(palette, option, isSaved),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 4),
              Center(
                child: Column(
                  children: [
                    const _StylistOrb(size: 46),
                    const SizedBox(height: 6),
                    Text(
                      option.sourceLabel,
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w500,
                        color: palette.inkMuted,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              Text(
                option.stylingReason,
                style: TextStyle(
                  fontSize: 13,
                  height: 1.45,
                  color: palette.ink,
                ),
              ),
              if (option.tips.isNotEmpty) ...[
                const SizedBox(height: 8),
                ...option.tips.map(
                  (tip) => Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Padding(
                          padding: const EdgeInsets.only(top: 7),
                          child: Container(
                            width: 4,
                            height: 4,
                            decoration: BoxDecoration(
                              color: palette.action,
                              shape: BoxShape.circle,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            tip,
                            style: TextStyle(
                              fontSize: 11.5,
                              height: 1.4,
                              color: palette.inkMuted,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildOutfitCollage(
    AppPalette palette,
    StylistOutfitOption option,
    bool tappable,
  ) {
    final items = option.items;
    if (items.isEmpty) {
      return Center(
        child: Icon(
          Icons.checkroom_outlined,
          size: 40,
          color: palette.accentInk,
        ),
      );
    }
    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var i = 0; i < items.length; i++) ...[
          if (i > 0) const SizedBox(width: 8),
          Expanded(
            child: GestureDetector(
              onTap: tappable
                  ? () => Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) =>
                            WardrobeItemDetailScreen(item: items[i]),
                      ),
                    )
                  : null,
              child: Container(
                decoration: BoxDecoration(
                  color: palette.sheet,
                  borderRadius: AppRadius.field,
                  boxShadow: const [AppDecorations.cardShadow],
                ),
                padding: const EdgeInsets.all(5),
                child: Column(
                  children: [
                    Expanded(
                      child: ClipRRect(
                        borderRadius: AppRadius.chip,
                        child: SizedBox(
                          width: double.infinity,
                          child: PlaceholderImage(
                            imagePath: items[i].imagePath,
                            icon: _iconForCategory(items[i].category),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      items[i].name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 9.5,
                        fontWeight: FontWeight.w600,
                        color: palette.ink,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildSavePill(
    AppPalette palette,
    StylistOutfitOption option,
    bool isSaved,
  ) {
    return Material(
      color: isSaved ? palette.accentTint : palette.sheet,
      shape: const StadiumBorder(),
      elevation: 2,
      shadowColor: palette.ink.withValues(alpha: 0.18),
      child: InkWell(
        customBorder: const StadiumBorder(),
        onTap: isSaved ? null : () => _saveOptionToFavorites(context, option),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                isSaved ? Icons.favorite : Icons.favorite_border,
                size: 16,
                color: palette.actionInk,
              ),
              const SizedBox(width: 6),
              Text(
                isSaved
                    ? (isIndonesian
                          ? 'Tersimpan di Favorit'
                          : 'Saved to Favorites')
                    : (isIndonesian
                          ? 'Simpan ke Favorit'
                          : 'Save to Favorites'),
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  color: palette.actionInk,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _StylistRoundButton extends StatelessWidget {
  const _StylistRoundButton({
    required this.icon,
    required this.tooltip,
    required this.onTap,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final palette = AppColors.of(context);
    return Material(
      color: palette.sheet.withValues(alpha: 0.82),
      shape: const CircleBorder(),
      elevation: 1,
      shadowColor: palette.ink.withValues(alpha: 0.18),
      child: IconButton(
        tooltip: tooltip,
        onPressed: onTap,
        icon: Icon(icon, color: palette.ink, size: 21),
        padding: const EdgeInsets.all(10),
        constraints: const BoxConstraints(minWidth: 42, minHeight: 42),
      ),
    );
  }
}

class _OutfitChip extends StatelessWidget {
  const _OutfitChip({
    required this.label,
    required this.background,
    required this.foreground,
    this.icon,
  });

  final String label;
  final Color background;
  final Color foreground;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
      decoration: BoxDecoration(
        color: background,
        borderRadius: AppRadius.pill,
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 13, color: foreground),
            const SizedBox(width: 4),
          ],
          Text(
            label,
            style: TextStyle(
              fontSize: 10.5,
              fontWeight: FontWeight.w700,
              color: foreground,
            ),
          ),
        ],
      ),
    );
  }
}

class _StylistOrb extends StatelessWidget {
  const _StylistOrb({this.size = 36});

  final double size;

  @override
  Widget build(BuildContext context) {
    final palette = AppColors.of(context);
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: SweepGradient(
          colors: [
            palette.accentTint,
            palette.accent,
            palette.action,
            palette.accentTint,
          ],
        ),
        border: Border.all(
          color: palette.sheet.withValues(alpha: 0.55),
          width: 1.2,
        ),
      ),
      child: Center(
        child: Container(
          width: size * 0.52,
          height: size * 0.52,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            gradient: RadialGradient(
              colors: [palette.sheet, palette.sheet.withValues(alpha: 0.0)],
            ),
          ),
        ),
      ),
    );
  }
}
