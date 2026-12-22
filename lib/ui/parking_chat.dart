import 'package:material_ui/material_ui.dart';

import '../data/chat_models.dart';
import '../data/parking_api.dart';
import 'design.dart';

/// 회원 챗봇. 대화는 서버에 대화방별로 저장됩니다.
/// - 들어오면 가장 최근 대화방을 이어서 보여 줍니다.
/// - 새 채팅: 빈 화면에서 새 대화방을 시작합니다. 이전 대화방은 보관함에 남습니다.
/// - 보관함: 삭제하지 않은 이전 대화방을 다시 열거나 삭제합니다.
/// - 말풍선을 길게 누르면 그 질문과 답변만 삭제합니다.
class ParkingChat extends StatefulWidget {
  const ParkingChat({super.key, required this.api});
  final ParkingApi api;

  @override
  State<ParkingChat> createState() => _ParkingChatState();
}

class _ParkingChatState extends State<ParkingChat> {
  final _input = TextEditingController();
  // 화면 표시용 (최신 메시지가 0번)
  final _messages = <ChatMessage>[];
  String? _roomId; // null 이면 새 채팅 (첫 질문을 보내면 서버가 방번호를 정함)
  bool _sending = false;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _openLatestRoom();
  }

  @override
  void dispose() {
    _input.dispose();
    super.dispose();
  }

  // 채팅 화면에 들어오면 가장 최근 대화방을 이어서 보여 줍니다.
  Future<void> _openLatestRoom() async {
    try {
      final rooms = await widget.api.getChatRooms();
      if (rooms.isNotEmpty) {
        await _openRoom(rooms.first.roomId);
        return;
      }
    } on ApiException catch (error) {
      _notify(error.message);
    } catch (_) {
      _notify('이전 대화를 불러오지 못했습니다.');
    }
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _openRoom(String roomId) async {
    setState(() => _loading = true);
    try {
      final messages = await widget.api.getChatRoom(roomId);
      if (!mounted) return;
      setState(() {
        _roomId = messages.isEmpty ? null : roomId;
        _messages
          ..clear()
          ..addAll(messages.reversed);
      });
    } on ApiException catch (error) {
      _notify(error.message);
    } catch (_) {
      _notify('대화를 불러오지 못했습니다.');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _newChat() {
    setState(() {
      _roomId = null;
      _messages.clear();
      _input.clear();
    });
  }

  Future<void> _openArchive() async {
    final roomId = await Navigator.of(context).push<String>(
      MaterialPageRoute(
        builder: (_) => ChatArchive(
          api: widget.api,
          currentRoomId: _roomId,
          onRoomDeleted: (deleted) {
            if (deleted == _roomId) _newChat();
          },
        ),
      ),
    );
    if (roomId != null && mounted) await _openRoom(roomId);
  }

  Future<bool> _confirm(String title, String content) async =>
      await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text(title),
          content: Text(content),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('취소'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('삭제'),
            ),
          ],
        ),
      ) ==
      true;

  // 지금 보고 있는 대화방 전체 삭제
  Future<void> _deleteRoom() async {
    final roomId = _roomId;
    if (roomId == null) return;
    if (!await _confirm('대화방 삭제', '이 대화방의 대화를 모두 삭제할까요? 삭제한 대화는 되돌릴 수 없습니다.')) {
      return;
    }
    try {
      await widget.api.deleteChatRoom(roomId);
      if (!mounted) return;
      _newChat();
      _notify('대화방을 삭제했습니다.');
    } on ApiException catch (error) {
      _notify(error.message);
    } catch (_) {
      _notify('대화방을 삭제하지 못했습니다. 다시 시도해 주세요.');
    }
  }

  // 말풍선을 길게 누르면 그 질문과 답변만 삭제
  Future<void> _deleteMessage(ChatMessage message) async {
    final roomId = _roomId;
    final id = message.id;
    if (roomId == null || id == null || _sending) return;
    if (!await _confirm('질문 삭제', '이 질문과 답변을 삭제할까요?')) return;
    try {
      await widget.api.deleteChatMessage(roomId, id);
      if (!mounted) return;
      await _openRoom(roomId);
      _notify('질문과 답변을 삭제했습니다.');
    } on ApiException catch (error) {
      _notify(error.message);
    } catch (_) {
      _notify('삭제하지 못했습니다. 다시 시도해 주세요.');
    }
  }

  void _notify(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _ask(String value) async {
    final message = value.trim();
    if (_sending || _loading || message.isEmpty) return;
    setState(() {
      _sending = true;
      _messages.insert(0, ChatMessage(mine: true, text: message));
      _input.clear();
    });
    String answer;
    String? roomId;
    try {
      final reply = await widget.api.askParking(message, roomId: _roomId);
      answer = reply.answer;
      roomId = reply.roomId;
    } on ApiException catch (error) {
      answer = error.message;
    } catch (_) {
      answer = '답변을 불러오지 못했습니다. 다시 질문해 주세요.';
    }
    if (!mounted) return;
    setState(() {
      _messages.insert(0, ChatMessage(mine: false, text: answer));
      _roomId = roomId ?? _roomId;
      _sending = false;
    });
    // 방금 저장된 질문의 아이디를 받아 와야 길게 눌러 삭제할 수 있습니다.
    if (roomId != null) await _refreshIds(roomId);
  }

  Future<void> _refreshIds(String roomId) async {
    try {
      final messages = await widget.api.getChatRoom(roomId);
      if (!mounted || _roomId != roomId || _sending) return;
      setState(() {
        _messages
          ..clear()
          ..addAll(messages.reversed);
      });
    } catch (_) {
      // 아이디를 못 받아도 대화는 저장되어 있으므로 화면은 그대로 둡니다.
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('챗봇', style: TextStyle(fontSize: 18)),
      actions: [
        IconButton(
          tooltip: '새 채팅',
          icon: const Icon(Icons.add_comment_outlined),
          onPressed: _sending || _loading || _messages.isEmpty ? null : _newChat,
        ),
        IconButton(
          tooltip: '보관함',
          icon: const Icon(Icons.inventory_2_outlined),
          onPressed: _sending || _loading ? null : _openArchive,
        ),
        IconButton(
          tooltip: '대화방 삭제',
          icon: const Icon(Icons.delete_outline_rounded),
          onPressed: _sending || _loading || _roomId == null ? null : _deleteRoom,
        ),
      ],
    ),
    body: SafeArea(
      child: Column(
        children: [
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : _messages.isEmpty
                ? ListView(
                    padding: const EdgeInsets.all(22),
                    children: [
                      const Icon(
                        Icons.local_parking_rounded,
                        size: 32,
                        color: ChagokColors.gold,
                      ),
                      const SizedBox(height: 18),
                      const Text(
                        '주차 규정이 궁금하신가요?',
                        style: TextStyle(
                          fontSize: 21,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 10),
                      const Text(
                        '주차 요금, 내 차 위치, 지금 낼 주차비 등을 물어보세요.',
                        style: TextStyle(height: 1.6),
                      ),
                      const SizedBox(height: 20),
                      for (final question in [
                        '지금 내 주차비 얼마야?',
                        'VIP 주차 혜택은 무엇인가요?',
                        '무료 주차 시간은 얼마인가요?',
                      ])
                        Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: OutlinedButton(
                            onPressed: () => _ask(question),
                            child: Text(question),
                          ),
                        ),
                    ],
                  )
                : ListView.builder(
                    reverse: true,
                    padding: const EdgeInsets.all(16),
                    itemCount: _messages.length,
                    itemBuilder: (context, i) {
                      final m = _messages[i];
                      return Align(
                        alignment: m.mine
                            ? Alignment.centerRight
                            : Alignment.centerLeft,
                        child: GestureDetector(
                          onLongPress: m.id == null
                              ? null
                              : () => _deleteMessage(m),
                          child: Container(
                            margin: const EdgeInsets.only(bottom: 12),
                            padding: const EdgeInsets.all(14),
                            constraints: BoxConstraints(
                              maxWidth: MediaQuery.sizeOf(context).width * .79,
                            ),
                            decoration: BoxDecoration(
                              color: m.mine
                                  ? ChagokColors.accent
                                  : ChagokColors.surface,
                              border: m.mine
                                  ? null
                                  : Border.all(color: ChagokColors.line),
                              borderRadius: BorderRadius.circular(14),
                            ),
                            child: Text(
                              m.text,
                              style: TextStyle(
                                height: 1.55,
                                color: m.mine ? Colors.white : ChagokColors.ink,
                              ),
                            ),
                          ),
                        ),
                      );
                    },
                  ),
          ),
          if (_sending) const LinearProgressIndicator(),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 8, 12),
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _input,
                    textInputAction: TextInputAction.send,
                    onSubmitted: _ask,
                    maxLength: 1000,
                    decoration: const InputDecoration(
                      hintText: '주차 질문을 입력하세요',
                      counterText: '',
                    ),
                  ),
                ),
                IconButton(
                  tooltip: '보내기',
                  icon: const Icon(Icons.send_rounded),
                  onPressed: _sending || _loading
                      ? null
                      : () => _ask(_input.text),
                ),
              ],
            ),
          ),
        ],
      ),
    ),
  );
}

/// 보관함: 삭제하지 않은 이전 대화방 목록. 누르면 그 대화방을 열고, 휴지통으로 대화방을 삭제합니다.
class ChatArchive extends StatefulWidget {
  const ChatArchive({
    super.key,
    required this.api,
    this.currentRoomId,
    this.onRoomDeleted,
  });
  final ParkingApi api;
  final String? currentRoomId;
  final void Function(String roomId)? onRoomDeleted;

  @override
  State<ChatArchive> createState() => _ChatArchiveState();
}

class _ChatArchiveState extends State<ChatArchive> {
  List<ChatRoom>? _rooms;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _error = null);
    try {
      final rooms = await widget.api.getChatRooms();
      if (mounted) setState(() => _rooms = rooms);
    } on ApiException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } catch (_) {
      if (mounted) setState(() => _error = '보관함을 불러오지 못했습니다.');
    }
  }

  Future<void> _delete(ChatRoom room) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('대화방 삭제'),
        content: Text('"${room.title}" 대화방을 삭제할까요? 삭제한 대화는 되돌릴 수 없습니다.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('취소'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('삭제'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await widget.api.deleteChatRoom(room.roomId);
      widget.onRoomDeleted?.call(room.roomId);
      if (!mounted) return;
      setState(() => _rooms?.removeWhere((r) => r.roomId == room.roomId));
    } on ApiException catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(error.message)));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final rooms = _rooms;
    return Scaffold(
      appBar: AppBar(title: const Text('대화 보관함', style: TextStyle(fontSize: 18))),
      body: SafeArea(
        child: _error != null
            ? Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(_error!),
                    TextButton(onPressed: _load, child: const Text('다시 시도')),
                  ],
                ),
              )
            : rooms == null
            ? const Center(child: CircularProgressIndicator())
            : rooms.isEmpty
            ? const Center(child: Text('보관된 대화가 없습니다.'))
            : ListView.separated(
                padding: const EdgeInsets.symmetric(vertical: 8),
                itemCount: rooms.length,
                separatorBuilder: (_, _) => const Divider(height: 1),
                itemBuilder: (context, i) {
                  final room = rooms[i];
                  final current = room.roomId == widget.currentRoomId;
                  return ListTile(
                    title: Text(
                      room.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                    subtitle: Text(
                      '${room.updatedAt} · 질문 ${room.questionCount}개'
                      '${current ? ' · 지금 보는 대화' : ''}\n${room.lastMessage}',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                    isThreeLine: true,
                    onTap: () => Navigator.pop(context, room.roomId),
                    trailing: IconButton(
                      tooltip: '대화방 삭제',
                      icon: const Icon(Icons.delete_outline_rounded),
                      onPressed: () => _delete(room),
                    ),
                  );
                },
              ),
      ),
    );
  }
}
