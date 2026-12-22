import 'models.dart';

/// 챗봇 대화 한 건. [id]는 질문의 아이디로, 질문과 그 답변이 같은 값을 가집니다.
/// (질문·답변 한 쌍을 삭제할 때 사용, 아직 서버에서 받지 않은 메시지는 null)
class ChatMessage {
  const ChatMessage({required this.mine, required this.text, this.id});

  factory ChatMessage.fromJson(Json json) => ChatMessage(
    id: (json['id'] as String?)?.isEmpty ?? true ? null : json['id'] as String,
    mine: json['role'] == 'user',
    text: json['content'] as String? ?? '',
  );

  final String? id;
  final bool mine;
  final String text;
}

/// 보관함의 대화방 하나
class ChatRoom {
  const ChatRoom({
    required this.roomId,
    required this.title,
    required this.lastMessage,
    required this.questionCount,
    required this.updatedAt,
  });

  factory ChatRoom.fromJson(Json json) => ChatRoom(
    roomId: json['roomId'] as String,
    title: json['title'] as String? ?? '',
    lastMessage: json['lastMessage'] as String? ?? '',
    questionCount: json['questionCount'] as int? ?? 0,
    updatedAt: json['updatedAt'] as String? ?? '',
  );

  final String roomId;
  final String title;
  final String lastMessage;
  final int questionCount;
  final String updatedAt;
}
