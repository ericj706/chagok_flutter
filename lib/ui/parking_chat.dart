import 'package:material_ui/material_ui.dart';

import '../data/parking_api.dart';
import 'design.dart';

class ParkingChat extends StatefulWidget {
  const ParkingChat({super.key, required this.api});
  final ParkingApi api;

  @override
  State<ParkingChat> createState() => _ParkingChatState();
}

class _ParkingChatState extends State<ParkingChat> {
  final _input = TextEditingController();
  final _messages = <({bool mine, String text})>[];
  // 정상 답변을 받은 질문·답변 쌍만 다음 질문의 맥락으로 보냅니다. (오류 안내 문구는 제외)
  final _history = <({String question, String answer})>[];
  static const _historyTurns = 3; // 서버 허용치: 메시지 6개(질문·답변 3쌍)
  static const _historyAnswerLength = 4000; // 서버 허용치: 메시지 한 건 4000자
  bool _sending = false;

  @override
  void dispose() {
    _input.dispose();
    super.dispose();
  }

  Future<void> _ask(String value) async {
    final message = value.trim();
    if (_sending || message.isEmpty) return;
    setState(() {
      _sending = true;
      _messages.insert(0, (mine: true, text: message));
      _input.clear();
    });
    String answer;
    try {
      answer = await widget.api.askParking(message, history: _history);
      _history.add((
        question: message,
        answer: answer.length > _historyAnswerLength
            ? answer.substring(0, _historyAnswerLength)
            : answer,
      ));
      if (_history.length > _historyTurns) _history.removeAt(0);
    } on ApiException catch (error) {
      answer = error.message;
    } catch (_) {
      answer = '답변을 불러오지 못했습니다. 다시 질문해 주세요.';
    }
    if (!mounted) return;
    setState(() {
      _messages.insert(0, (mine: false, text: answer));
      _sending = false;
    });
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('차곡 주차 도우미', style: TextStyle(fontSize: 18)),
    ),
    body: SafeArea(
      child: Column(
        children: [
          Expanded(
            child: _messages.isEmpty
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
                        '주차 요금, 구매 금액별 할인, 출차 시간 등을 물어보세요.',
                        style: TextStyle(height: 1.6),
                      ),
                      const SizedBox(height: 20),
                      for (final question in [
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
                        child: Container(
                          margin: const EdgeInsets.only(bottom: 12),
                          padding: const EdgeInsets.all(14),
                          constraints: BoxConstraints(
                            maxWidth: MediaQuery.sizeOf(context).width * .79,
                          ),
                          decoration: BoxDecoration(
                            color: m.mine
                                ? ChagokColors.ink
                                : ChagokColors.soft,
                            borderRadius: BorderRadius.circular(16),
                          ),
                          child: Text(
                            m.text,
                            style: TextStyle(
                              height: 1.55,
                              color: m.mine ? Colors.white : ChagokColors.ink,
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
                  onPressed: _sending ? null : () => _ask(_input.text),
                ),
              ],
            ),
          ),
        ],
      ),
    ),
  );
}
