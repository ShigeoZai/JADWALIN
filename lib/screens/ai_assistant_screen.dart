import 'dart:async';

import 'package:flutter/material.dart';

import '../core/theme/app_colors.dart';
import '../models/schedule_model.dart';
import '../services/ai_service.dart';
import '../services/firestore_service.dart';

typedef AskAiCallback = Future<String> Function(String prompt);

class AiAssistantScreen extends StatefulWidget {
  final AskAiCallback? askAi;

  const AiAssistantScreen({super.key, this.askAi});

  @override
  State<AiAssistantScreen> createState() => _AiAssistantScreenState();
}

class _AiAssistantScreenState extends State<AiAssistantScreen> {
  final TextEditingController _messageController = TextEditingController();

  final ScrollController _scrollController = ScrollController();

  final AiService _aiService = AiService();
  late final FirestoreService _firestoreService = FirestoreService();
  final List<Map<String, dynamic>> _localMessages = [];
  bool get _usesInjectedAi => widget.askAi != null;

  String? _currentChatId;

  bool _isLoading = false;
  bool _isInitializing = true;

  // ======================================================
  // INISIALISASI CHAT
  // ======================================================

  @override
  void initState() {
    super.initState();
    _initializeChat();
  }

  Future<void> _initializeChat() async {
    // Callback AI dipakai untuk pengujian/UI preview dan tidak memerlukan Firebase.
    if (_usesInjectedAi) {
      if (!mounted) return;
      setState(() {
        _currentChatId = 'local-test-chat';
        _isInitializing = false;
      });
      return;
    }

    try {
      final chats = await _firestoreService.streamChats().first.timeout(
        const Duration(seconds: 15),
      );

      if (!mounted) return;

      if (chats.isNotEmpty) {
        final latestChat = chats.first;
        final chatId = latestChat['id']?.toString();

        if (chatId != null && chatId.isNotEmpty) {
          setState(() {
            _currentChatId = chatId;
            _isInitializing = false;
          });
          return;
        }
      }

      await _createNewChat();
    } catch (e) {
      if (!mounted) return;

      setState(() {
        _isInitializing = false;
      });

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Gagal memuat percakapan. Periksa koneksi internet.'),
        ),
      );
    }
  }

  // ======================================================
  // MEMBUAT CHAT BARU
  // ======================================================

  Future<void> _createNewChat() async {
    try {
      final chatId = await _firestoreService.createChat();

      if (!mounted) return;

      setState(() {
        _currentChatId = chatId;
        _isLoading = false;
        _isInitializing = false;
      });

      _messageController.clear();
      _scrollToBottom();
    } catch (e) {
      if (!mounted) return;

      setState(() {
        _isInitializing = false;
      });

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Gagal membuat percakapan baru.')),
      );
    }
  }

  // ======================================================
  // MEMBUKA CHAT LAMA
  // ======================================================

  Future<void> _openChat(String chatId) async {
    if (_isLoading) return;

    setState(() {
      _currentChatId = chatId;
      _isLoading = false;
    });

    _messageController.clear();
    _scrollToBottom();
  }

  // ======================================================
  // MENGHAPUS CHAT
  // ======================================================

  Future<void> _deleteChat(String chatId, String title) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: const Text('Hapus Percakapan?'),
          content: Text('Percakapan "$title" akan dihapus secara permanen.'),
          actions: [
            TextButton(
              onPressed: () {
                Navigator.pop(dialogContext, false);
              },
              child: const Text('Batal'),
            ),
            TextButton(
              onPressed: () {
                Navigator.pop(dialogContext, true);
              },
              child: const Text('Hapus', style: TextStyle(color: Colors.red)),
            ),
          ],
        );
      },
    );

    if (confirm != true) return;

    try {
      await _firestoreService.deleteChat(chatId);

      if (!mounted) return;

      if (_currentChatId == chatId) {
        setState(() {
          _currentChatId = null;
          _isInitializing = true;
        });

        await _createNewChat();
      }

      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Percakapan berhasil dihapus.')),
      );
    } catch (e) {
      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Gagal menghapus percakapan.')),
      );
    }
  }

  // ======================================================
  // MENAMPILKAN RIWAYAT CHAT
  // ======================================================

  void _showChatHistory() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (sheetContext) {
        return Container(
          height: MediaQuery.of(sheetContext).size.height * 0.75,
          decoration: const BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
          ),
          child: Column(
            children: [
              const SizedBox(height: 12),

              Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: Colors.grey.shade300,
                  borderRadius: BorderRadius.circular(10),
                ),
              ),

              Padding(
                padding: const EdgeInsets.fromLTRB(20, 18, 20, 12),
                child: Row(
                  children: [
                    const Expanded(
                      child: Text(
                        'Riwayat Percakapan',
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                    IconButton(
                      onPressed: () {
                        Navigator.pop(sheetContext);
                        _createNewChat();
                      },
                      icon: const Icon(Icons.add),
                      tooltip: 'Chat baru',
                    ),
                  ],
                ),
              ),

              const Divider(height: 1),

              Expanded(
                child: StreamBuilder<List<Map<String, dynamic>>>(
                  stream: _firestoreService.streamChats(),
                  builder: (context, snapshot) {
                    if (snapshot.connectionState == ConnectionState.waiting &&
                        !snapshot.hasData) {
                      return const Center(child: CircularProgressIndicator());
                    }

                    if (snapshot.hasError) {
                      return const Center(
                        child: Text('Gagal memuat riwayat percakapan.'),
                      );
                    }

                    final chats = snapshot.data ?? [];

                    if (chats.isEmpty) {
                      return const Center(
                        child: Text(
                          'Belum ada riwayat percakapan.',
                          style: TextStyle(color: Colors.grey),
                        ),
                      );
                    }

                    return ListView.builder(
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      itemCount: chats.length,
                      itemBuilder: (context, index) {
                        final chat = chats[index];

                        final chatId = chat['id']?.toString() ?? '';

                        final title =
                            chat['title']?.toString() ?? 'Percakapan baru';

                        final isSelected = chatId == _currentChatId;

                        return ListTile(
                          leading: Icon(
                            Icons.chat_bubble_outline,
                            color: isSelected
                                ? Theme.of(context).primaryColor
                                : Colors.grey.shade600,
                          ),
                          title: Text(
                            title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontWeight: isSelected
                                  ? FontWeight.bold
                                  : FontWeight.normal,
                            ),
                          ),
                          selected: isSelected,
                          selectedTileColor: Colors.blue.withValues(
                            alpha: 0.06,
                          ),
                          onTap: () {
                            Navigator.pop(sheetContext);
                            _openChat(chatId);
                          },
                          trailing: IconButton(
                            icon: const Icon(
                              Icons.delete_outline,
                              color: Colors.redAccent,
                            ),
                            tooltip: 'Hapus percakapan',
                            onPressed: () {
                              _deleteChat(chatId, title);
                            },
                          ),
                        );
                      },
                    );
                  },
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  // ======================================================
  // MEMBANGUN KONTEKS JADWAL PENGGUNA
  // ======================================================

  Future<String> _buildScheduleContext() async {
    final schedules = await _firestoreService
        .streamAllSchedules()
        .first
        .timeout(const Duration(seconds: 10));

    final now = DateTime.now();

    final monthNames = [
      'Januari',
      'Februari',
      'Maret',
      'April',
      'Mei',
      'Juni',
      'Juli',
      'Agustus',
      'September',
      'Oktober',
      'November',
      'Desember',
    ];

    String formatDate(DateTime date) {
      return '${date.day} ${monthNames[date.month - 1]} ${date.year}';
    }

    final buffer = StringBuffer();

    buffer.writeln('Tanggal hari ini: ${formatDate(now)}');
    buffer.writeln(
      'Hari ini adalah ${ScheduleModel.dayNames[now.weekday - 1]}.',
    );

    buffer.writeln(
      'Waktu saat ini: '
      '${now.hour.toString().padLeft(2, '0')}:'
      '${now.minute.toString().padLeft(2, '0')}',
    );

    buffer.writeln();
    buffer.writeln('DAFTAR JADWAL PENGGUNA:');

    bool foundSchedule = false;

    // Mengambil jadwal dari 30 hari sebelumnya
    // sampai 90 hari ke depan.
    for (int i = -30; i <= 90; i++) {
      final date = DateTime(
        now.year,
        now.month,
        now.day,
      ).add(Duration(days: i));

      final dailySchedules = schedules
          .where((schedule) => schedule.occursOn(date))
          .toList();

      dailySchedules.sort((a, b) => a.startMinutes.compareTo(b.startMinutes));

      if (dailySchedules.isEmpty) continue;

      foundSchedule = true;

      buffer.writeln();
      buffer.writeln(
        'Tanggal: ${formatDate(date)} '
        '(${ScheduleModel.dayNames[date.weekday - 1]})',
      );

      for (final schedule in dailySchedules) {
        buffer.writeln('- Kegiatan: ${schedule.subject}');

        buffer.writeln('  Waktu: ${schedule.startTime} - ${schedule.endTime}');

        if (schedule.roomOrLocation.isNotEmpty) {
          buffer.writeln('  Lokasi: ${schedule.roomOrLocation}');
        }

        if (schedule.teacherOrTutor.isNotEmpty) {
          buffer.writeln('  Guru/Pembimbing: ${schedule.teacherOrTutor}');
        }

        buffer.writeln('  Pengulangan: ${schedule.repeatDescription}');
      }
    }

    if (!foundSchedule) {
      buffer.writeln('Belum ada jadwal yang tercatat dalam rentang data.');
    }

    buffer.writeln();
    buffer.writeln(
      'Catatan: Data jadwal di atas berasal dari Firestore '
      'dan hanya mencakup tanggal yang ditampilkan.',
    );

    return buffer.toString();
  }

  // ======================================================
  // MENGIRIM PESAN
  // ======================================================

  Future<void> _sendMessage([String? quickText]) async {
    final query = (quickText ?? _messageController.text).trim();

    if (query.isEmpty || _isLoading) return;

    final chatId = _currentChatId;

    if (chatId == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Percakapan belum siap. Coba lagi.')),
      );
      return;
    }

    setState(() {
      _isLoading = true;
    });

    _messageController.clear();
    _scrollToBottom();

    if (_usesInjectedAi) {
      setState(() {
        _localMessages.add({'role': 'user', 'text': query});
      });
    }

    try {
      List<Map<String, dynamic>> history = [];
      if (!_usesInjectedAi) {
        // Ambil riwayat sebelum menyimpan pesan terbaru agar tidak terkirim dua kali.
        history = await _firestoreService.getChatMessages(chatId);
        await _firestoreService.addChatMessage(
          chatId: chatId,
          role: 'user',
          text: query,
        );
      }

      final String response;
      if (_usesInjectedAi) {
        response = await widget.askAi!(query).timeout(
          const Duration(seconds: 30),
          onTimeout: () => throw TimeoutException('AI request timeout'),
        );
      } else {
        final scheduleContext = await _buildScheduleContext();
        response = await _aiService
            .askAi(
              query,
              scheduleContext: scheduleContext,
              conversationHistory: history,
            )
            .timeout(const Duration(seconds: 40));
      }

      if (_usesInjectedAi && mounted) {
        setState(() => _localMessages.add({'role': 'assistant', 'text': response}));
      } else {
        await _firestoreService.addChatMessage(
          chatId: chatId,
          role: 'assistant',
          text: response,
        );
      }
    } on TimeoutException {
      const timeoutMessage = 'Koneksi ke AI terlalu lama.';
      if (_usesInjectedAi && mounted) {
        setState(() => _localMessages.add({'role': 'assistant', 'text': timeoutMessage}));
      } else {
        await _saveErrorMessage(chatId, timeoutMessage);
      }
    } catch (e) {
      const errorMessage = 'Maaf, terjadi kesalahan saat memproses pesan. Silakan coba lagi ya.';
      if (_usesInjectedAi && mounted) {
        setState(() => _localMessages.add({'role': 'assistant', 'text': errorMessage}));
      } else {
        await _saveErrorMessage(chatId, errorMessage);
      }
    } finally {
      if (mounted) {
        setState(() {
          _isLoading = false;
        });

        _scrollToBottom();
      }
    }
  }

  Future<void> _saveErrorMessage(String chatId, String message) async {
    try {
      await _firestoreService.addChatMessage(
        chatId: chatId,
        role: 'assistant',
        text: message,
      );
    } catch (_) {
      // Tidak melakukan apa pun jika penyimpanan pesan gagal.
    }
  }

  // ======================================================
  // SCROLL CHAT
  // ======================================================

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_scrollController.hasClients) return;

      _scrollController.animateTo(
        _scrollController.position.maxScrollExtent,
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeOut,
      );
    });
  }

  // ======================================================
  // QUICK CHAT
  // ======================================================

  Widget _quickChip(String text) {
    return ActionChip(
      label: Text(text, style: const TextStyle(fontSize: 12)),
      backgroundColor: Colors.white,
      side: BorderSide(color: Colors.grey.shade300),
      onPressed: _isLoading ? null : () => _sendMessage(text),
    );
  }

  // ======================================================
  // BUBBLE PESAN
  // ======================================================

  Widget _buildMessageBubble(Map<String, dynamic> message) {
    final role = message['role']?.toString() ?? '';
    final text = message['text']?.toString() ?? '';
    final isUser = role == 'user';

    final baseStyle = TextStyle(
      color: isUser ? Colors.white : Colors.black87,
      fontSize: 14,
      height: 1.5,
    );

    return Align(
      alignment: isUser ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        constraints: BoxConstraints(
          maxWidth: MediaQuery.of(context).size.width * 0.82,
        ),
        margin: const EdgeInsets.symmetric(vertical: 6, horizontal: 12),
        padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 11),
        decoration: BoxDecoration(
          color: isUser ? Theme.of(context).primaryColor : Colors.white,
          borderRadius: BorderRadius.only(
            topLeft: const Radius.circular(16),
            topRight: const Radius.circular(16),
            bottomLeft: Radius.circular(isUser ? 16 : 4),
            bottomRight: Radius.circular(isUser ? 4 : 16),
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.04),
              blurRadius: 5,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        // Markdown ringan dirender langsung menjadi TextSpan.
        // Tidak membutuhkan package tambahan dan tetap bisa diseleksi/disalin.
        child: SelectableText.rich(
          _buildMarkdownSpan(text, baseStyle, isUser),
          textAlign: TextAlign.start,
        ),
      ),
    );
  }

  TextSpan _buildMarkdownSpan(
    String text,
    TextStyle baseStyle,
    bool isUser,
  ) {
    final spans = <InlineSpan>[];
    final lines = text.replaceAll('\r\n', '\n').split('\n');
    var inCodeBlock = false;

    for (var i = 0; i < lines.length; i++) {
      final line = lines[i];

      if (line.trimLeft().startsWith('```')) {
        inCodeBlock = !inCodeBlock;
        if (i < lines.length - 1) {
          spans.add(const TextSpan(text: '\n'));
        }
        continue;
      }

      if (inCodeBlock) {
        spans.add(TextSpan(
          text: line,
          style: TextStyle(
            fontFamily: 'monospace',
            fontSize: 12.5,
            height: 1.5,
            color: isUser ? Colors.white : const Color(0xFF087F5B),
            backgroundColor: isUser
                ? Colors.white.withValues(alpha: 0.12)
                : const Color(0xFFF1F5F3),
          ),
        ));
      } else {
        spans.addAll(_parseMarkdownLine(line, baseStyle, isUser));
      }

      if (i < lines.length - 1) {
        spans.add(const TextSpan(text: '\n'));
      }
    }

    return TextSpan(style: baseStyle, children: spans);
  }

  List<InlineSpan> _parseMarkdownLine(
    String line,
    TextStyle baseStyle,
    bool isUser,
  ) {
    var content = line;
    var prefix = '';
    var lineStyle = baseStyle;

    final heading = RegExp(r'^(#{1,3})\s+(.+)$').firstMatch(content);
    if (heading != null) {
      content = heading.group(2)!;
      lineStyle = baseStyle.copyWith(
        fontSize: heading.group(1)!.length == 1 ? 17 : 15,
        fontWeight: FontWeight.w800,
      );
    } else if (RegExp(r'^\s*[-*+]\s+').hasMatch(content)) {
      content = content.replaceFirst(RegExp(r'^\s*[-*+]\s+'), '');
      prefix = '•  ';
    } else {
      final numbered = RegExp(r'^\s*(\d+)[.)]\s+').firstMatch(content);
      if (numbered != null) {
        prefix = '${numbered.group(1)}.  ';
        content = content.substring(numbered.end);
      } else if (content.trimLeft().startsWith('> ')) {
        content = content.trimLeft().substring(2);
        prefix = '│  ';
        lineStyle = baseStyle.copyWith(
          fontStyle: FontStyle.italic,
          color: isUser ? Colors.white70 : Colors.black54,
        );
      }
    }

    final spans = <InlineSpan>[];
    if (prefix.isNotEmpty) {
      spans.add(TextSpan(
        text: prefix,
        style: lineStyle.copyWith(fontWeight: FontWeight.w700),
      ));
    }

    final markdownPattern = RegExp(r'(\*\*.+?\*\*|\*[^*\n]+\*|`[^`\n]+`)');
    var cursor = 0;

    for (final match in markdownPattern.allMatches(content)) {
      if (match.start > cursor) {
        spans.add(TextSpan(
          text: content.substring(cursor, match.start),
          style: lineStyle,
        ));
      }

      final token = match.group(0)!;
      if (token.startsWith('**') && token.endsWith('**')) {
        spans.add(TextSpan(
          text: token.substring(2, token.length - 2),
          style: lineStyle.copyWith(fontWeight: FontWeight.w800),
        ));
      } else if (token.startsWith('*') && token.endsWith('*')) {
        spans.add(TextSpan(
          text: token.substring(1, token.length - 1),
          style: lineStyle.copyWith(fontStyle: FontStyle.italic),
        ));
      } else {
        spans.add(TextSpan(
          text: token.substring(1, token.length - 1),
          style: lineStyle.copyWith(
            fontFamily: 'monospace',
            fontSize: 12.5,
            backgroundColor: isUser
                ? Colors.white.withValues(alpha: 0.14)
                : const Color(0xFFF1F5F3),
          ),
        ));
      }
      cursor = match.end;
    }

    if (cursor < content.length) {
      spans.add(TextSpan(
        text: content.substring(cursor),
        style: lineStyle,
      ));
    }

    if (spans.isEmpty) {
      spans.add(TextSpan(text: '', style: lineStyle));
    }

    return spans;
  }

  // ======================================================
  // TAMPILAN KOSONG
  // ======================================================

  Widget _buildWelcomeMessage() {
    return Padding(
      padding: const EdgeInsets.all(20),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              color: Theme.of(context).primaryColor.withValues(alpha: 0.1),
              shape: BoxShape.circle,
            ),
            child: Icon(
              Icons.smart_toy_outlined,
              size: 42,
              color: Theme.of(context).primaryColor,
            ),
          ),
          const SizedBox(height: 16),
          const Text(
            'Hai! Aku JADWALIN AI 👋',
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 8),
          const Text(
            'Aku siap membantu mengatur jadwal, '
            'menjawab pertanyaan seputar kegiatanmu, '
            'dan menemanimu belajar.',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 13, color: Colors.black54, height: 1.5),
          ),
        ],
      ),
    );
  }

  // ======================================================
  // BUILD
  // ======================================================

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'JADWALIN AI Tutor',
              style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
            ),
            Text(
              'Asisten belajar dan jadwal pribadimu',
              style: TextStyle(fontSize: 11, color: Colors.grey.shade600),
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Riwayat percakapan',
            onPressed: _showChatHistory,
            icon: const Icon(Icons.history),
          ),
          IconButton(
            tooltip: 'Chat baru',
            onPressed: _isLoading || _isInitializing ? null : _createNewChat,
            icon: const Icon(Icons.add_comment_outlined),
          ),
        ],
      ),
      body: _isInitializing
          ? const Center(child: CircularProgressIndicator())
          : Column(
              children: [
                Expanded(
                  child: _currentChatId == null
                      ? _buildWelcomeMessage()
                      : StreamBuilder<List<Map<String, dynamic>>>(
                          stream: _usesInjectedAi
                              ? Stream<List<Map<String, dynamic>>>.value(_localMessages)
                              : _firestoreService.streamChatMessages(_currentChatId!),
                          builder: (context, snapshot) {
                            if (snapshot.hasError) {
                              return const Center(
                                child: Text('Gagal memuat pesan percakapan.'),
                              );
                            }

                            if (snapshot.connectionState ==
                                    ConnectionState.waiting &&
                                !snapshot.hasData) {
                              return const Center(
                                child: CircularProgressIndicator(),
                              );
                            }

                            final messages = snapshot.data ?? [];

                            return ListView(
                              controller: _scrollController,
                              padding: const EdgeInsets.symmetric(vertical: 12),
                              children: [
                                if (messages.isEmpty) _buildWelcomeMessage(),

                                ...messages.map(_buildMessageBubble),

                                if (_isLoading)
                                  Align(
                                    alignment: Alignment.centerLeft,
                                    child: Container(
                                      margin: const EdgeInsets.all(12),
                                      padding: const EdgeInsets.all(14),
                                      decoration: BoxDecoration(
                                        color: Colors.white,
                                        borderRadius: BorderRadius.circular(14),
                                      ),
                                      child: const Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          SizedBox(
                                            width: 18,
                                            height: 18,
                                            child: CircularProgressIndicator(
                                              strokeWidth: 2,
                                            ),
                                          ),
                                          SizedBox(width: 10),
                                          Text('JADWALIN AI sedang mengetik jawaban...'),
                                        ],
                                      ),
                                    ),
                                  ),
                              ],
                            );
                          },
                        ),
                ),

                // QUICK CHAT
                Container(
                  width: double.infinity,
                  color: Colors.white,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 8,
                  ),
                  child: SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        _quickChip('💡 Tips Belajar Efektif'),
                        const SizedBox(width: 8),
                        _quickChip('📅 Rekomendasi Jadwal Hari Ini'),
                        const SizedBox(width: 8),
                        _quickChip('📐 Hitung Rumus Pelajaran'),
                        const SizedBox(width: 8),
                        _quickChip('⚡ Cara Mengatasi Malas Belajar'),
                      ],
                    ),
                  ),
                ),

                // INPUT PESAN
                Container(
                  color: Colors.white,
                  padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
                  child: SafeArea(
                    top: false,
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Expanded(
                          child: TextField(
                            controller: _messageController,
                            minLines: 1,
                            maxLines: 4,
                            textCapitalization: TextCapitalization.sentences,
                            enabled: !_isLoading && !_isInitializing,
                            decoration: InputDecoration(
                              hintText:
                                  'Tanyakan sesuatu kepada JADWALIN AI...',
                              filled: true,
                              fillColor: Colors.grey.shade100,
                              contentPadding: const EdgeInsets.symmetric(
                                horizontal: 16,
                                vertical: 12,
                              ),
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(24),
                                borderSide: BorderSide.none,
                              ),
                            ),
                            onSubmitted: (_) => _sendMessage(),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Container(
                          decoration: BoxDecoration(
                            color: Theme.of(context).primaryColor,
                            shape: BoxShape.circle,
                          ),
                          child: IconButton(
                            onPressed: _isLoading || _isInitializing
                                ? null
                                : _sendMessage,
                            icon: const Icon(Icons.send_rounded, color: Colors.white),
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

  // ======================================================
  // DISPOSE
  // ======================================================

  @override
  void dispose() {
    _messageController.dispose();
    _scrollController.dispose();
    super.dispose();
  }
}
