import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../data/push_messaging.dart';
import '../state/app_controller.dart';
import 'design.dart';

/// 테스트 기기가 DB에 등록됐는지 앱에서도 확인할 수 있게 합니다.
/// 앱의 설치 UUID만 표시하며 JWT와 발송용 FID는 화면에 노출하지 않습니다.
class PushRegistrationPanel extends StatelessWidget {
  const PushRegistrationPanel({super.key, required this.controller});

  final AppController controller;

  @override
  Widget build(BuildContext context) {
    final status = controller.pushRegistrationStatus;
    final busy =
        status == PushRegistrationStatus.registering ||
        status == PushRegistrationStatus.disconnecting;
    final available = status != PushRegistrationStatus.unavailable;
    final message = switch (status) {
      PushRegistrationStatus.unavailable =>
        controller.pushUnavailableReason ??
            '푸시를 사용할 수 없습니다. Firebase 초기화 설정을 확인해주세요.',
      PushRegistrationStatus.idle =>
        kIsWeb
            ? '아래 버튼을 눌러 브라우저 알림을 허용하고 이 브라우저를 등록해주세요.'
            : '푸시 기기 등록을 시작해주세요.',
      PushRegistrationStatus.registering => '알림 권한과 기기 등록을 확인하고 있습니다.',
      PushRegistrationStatus.registered => '푸시 기기 등록이 완료되었습니다.',
      PushRegistrationStatus.disconnecting => '공지사항 알림 연결을 끊고 있습니다.',
      PushRegistrationStatus.disconnected =>
        '공지사항 알림이 연결되어 있지 않습니다. 수신하려면 아래 버튼으로 연결해주세요.',
      PushRegistrationStatus.permissionDenied =>
        kIsWeb
            ? '알림 권한이 필요합니다. 주소창 왼쪽 사이트 설정에서 알림을 허용한 뒤 다시 등록해주세요.'
            : '알림 권한이 필요합니다. 휴대전화 설정에서 이 앱의 알림을 허용한 뒤 다시 등록해주세요.',
      PushRegistrationStatus.failed =>
        controller.pushRegistrationError ?? '푸시 기기를 등록하지 못했습니다.',
    };

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: ChagokColors.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: ChagokColors.line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text('푸시 알림 연결', style: TextStyle(fontWeight: FontWeight.w600)),
          const SizedBox(height: 8),
          Text(message),
          if (controller.pushInstallationId case final installationId?) ...[
            const SizedBox(height: 10),
            const Text('설치 UUID', style: TextStyle(fontSize: 12)),
            SelectableText(
              installationId,
              style: const TextStyle(fontSize: 12),
            ),
          ],
          if (available) ...[
            const SizedBox(height: 12),
            OutlinedButton(
              key: const ValueKey('retry-push-registration'),
              onPressed: busy ? null : controller.retryPushRegistration,
              child: Text(
                busy
                    ? status == PushRegistrationStatus.disconnecting
                          ? '연결 해제 중…'
                          : '등록 중…'
                    : status == PushRegistrationStatus.disconnected
                    ? '공지사항 알림 연결'
                    : kIsWeb && status == PushRegistrationStatus.idle
                    ? '브라우저 알림 허용 및 등록'
                    : '푸시 기기 다시 등록',
              ),
            ),
          ],
          if (controller.pushInstallationId != null ||
              controller.pushDisconnectionPending ||
              status == PushRegistrationStatus.registered ||
              status == PushRegistrationStatus.disconnecting) ...[
            const SizedBox(height: 8),
            TextButton(
              key: const ValueKey('disconnect-push-registration'),
              onPressed: busy ? null : controller.disconnectPushInstallation,
              child: const Text('알림 연결 끊기'),
            ),
          ],
          if (controller.lastPushMessage case final message?) ...[
            const SizedBox(height: 16),
            const Text(
              '앱 사용 중 최근 수신',
              style: TextStyle(fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 6),
            if (message.title case final title?) Text(title),
            if (message.body case final body?) Text(body),
            if (controller.lastPushReceivedAt case final receivedAt?)
              Text(
                receivedAt.toLocal().toString(),
                style: const TextStyle(fontSize: 12),
              ),
          ],
        ],
      ),
    );
  }
}
