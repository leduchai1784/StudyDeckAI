import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import '../../../app/theme.dart';
import '../../../shared/widgets/learning_ui.dart';
import '../../../shared/widgets/studydeck_policy.dart';

class HelpScreen extends StatelessWidget {
  const HelpScreen({super.key});
  @override
  Widget build(BuildContext context) =>
      LearningPage(title: 'Trợ giúp & góp ý', showBackButton: true, children: [
        const LearningPageHeader(
            title: 'Bạn cần hỗ trợ gì?',
            description: 'Hướng dẫn các chức năng đang có trong StudyDeck AI.'),
        const SizedBox(height: AppSpace.s16),
        const Card(
            child: ExpansionTile(
                title: Text('Lưu và mở lại từ yêu thích'),
                childrenPadding: EdgeInsets.all(AppSpace.s16),
                children: [
              Text(
                  'Chạm biểu tượng yêu thích ở từ vựng, chọn hoặc tạo bộ thẻ rồi lưu. Vào Cá nhân → Bộ thẻ để học. Mục Đã lưu trước đây giữ các từ yêu thích cũ trên thiết bị.')
            ])),
        const Card(
            child: ExpansionTile(
                title: Text('Vì sao có chức năng chưa khả dụng?'),
                childrenPadding: EdgeInsets.all(AppSpace.s16),
                children: [
              Text(
                  'Agent, đề xuất cá nhân hóa, hỏi đáp tài liệu và chấm điểm Writing/Speaking bằng AI chưa được mở. Bạn vẫn có thể dùng học liệu và AI Tutor khi dịch vụ khả dụng.')
            ])),
        const Card(
            child: ExpansionTile(
                title: Text('Khi AI Tutor gửi câu hỏi bị lỗi'),
                childrenPadding: EdgeInsets.all(AppSpace.s16),
                children: [
              Text(
                  'Câu hỏi được giữ trong ô nhập để bạn thử lại. Kiểm tra kết nối và trạng thái đăng nhập. Chỉ những lượt trao đổi thành công mới được lưu trong lịch sử trên thiết bị.')
            ])),
        const Card(
            child: ExpansionTile(
                title: Text('Tiến độ và lịch sử được lưu ở đâu?'),
                childrenPadding: EdgeInsets.all(AppSpace.s16),
                children: [
              Text(
                  'Các mục được ghi rõ “trên thiết bị” dùng bản lưu riêng theo tài khoản tại đây. Không suy ra rằng mọi dữ liệu đã được đồng bộ lên thiết bị khác. Không xóa dữ liệu ứng dụng nếu bạn còn cần những bản lưu này.')
            ])),
        const LearningSection('Mở nhanh'),
        Card(
            child: Column(children: [
          ListTile(
              title: const Text('Lịch sử Quiz'),
              leading: const Icon(Icons.history_rounded),
              trailing: const Icon(Icons.chevron_right_rounded),
              onTap: () => context.push('/profile/history')),
          ListTile(
              title: const Text('Âm thanh học tập'),
              leading: const Icon(Icons.volume_up_outlined),
              trailing: const Icon(Icons.chevron_right_rounded),
              onTap: () => context.push('/settings/audio')),
          ListTile(
              title: const Text('Điều khoản sử dụng'),
              onTap: () => StudyDeckPolicy.terms.show(context)),
          ListTile(
              title: const Text('Chính sách bảo mật'),
              onTap: () => StudyDeckPolicy.privacy.show(context)),
        ])),
        const LearningSection('Chuẩn bị góp ý'),
        const Text(
            'Ứng dụng chưa có kênh gửi góp ý trực tiếp. Bạn có thể sao chép mẫu dưới đây và gửi cho người đang hỗ trợ bạn. Không đưa mật khẩu hoặc thông tin đăng nhập vào góp ý.'),
        const SizedBox(height: AppSpace.s12),
        OutlinedButton.icon(
            onPressed: () async {
              await Clipboard.setData(const ClipboardData(
                  text:
                      'StudyDeck AI\nMàn hình gặp vấn đề:\nCác bước thực hiện:\nKết quả thực tế:\nKết quả mong muốn:'));
              if (context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('Đã sao chép mẫu góp ý')));
              }
            },
            icon: const Icon(Icons.copy_outlined),
            label: const Text('Sao chép mẫu góp ý')),
      ]);
}
