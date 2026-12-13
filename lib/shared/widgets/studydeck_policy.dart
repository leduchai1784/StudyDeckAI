import 'package:flutter/material.dart';

import '../../app/theme.dart';

enum StudyDeckPolicy {
  privacy('Chính sách bảo mật', 'Chính Sách Bảo Mật StudyDeck AI',
      '1. Thu thập thông tin:\nChúng tôi thu thập thông tin tài khoản (Họ tên, Email, SĐT, Ngày sinh) để cung cấp tính năng cá nhân hóa bài học và quản lý tài khoản.\n\n2. Bảo mật dữ liệu:\nDữ liệu cá nhân được truyền tải qua kết nối mã hóa SSL/TLS.\n\n3. Cam kết không chia sẻ:\nStudyDeck AI tuyệt đối không bán hoặc chia sẻ dữ liệu cá nhân của người dùng cho bên thứ ba vì mục đích thương mại.'),
  terms('Điều khoản sử dụng', 'Điều Khoản Sử Dụng StudyDeck AI',
      '1. Quyền sở hữu và Mục đích sử dụng:\nStudyDeck AI cung cấp công cụ học tập thông minh dựa trên trí tuệ nhân tạo. Người dùng cam kết sử dụng dịch vụ cho mục đích học tập cá nhân chính đáng.\n\n2. Quyền riêng tư & Tài khoản:\nNgười dùng có trách nhiệm bảo mật thông tin đăng nhập tài khoản cá nhân. Không chia sẻ tài khoản cho người khác.\n\n3. Cập nhật nội dung:\nStudyDeck AI liên tục cải tiến hệ thống và có quyền cập nhật tính năng nhằm nâng cao trải nghiệm học tập.');

  const StudyDeckPolicy(this.label, this.title, this.content);

  final String label;
  final String title;
  final String content;

  Future<void> show(BuildContext context) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppTheme.brandSurface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (context) => DraggableScrollableSheet(
        initialChildSize: 0.7,
        maxChildSize: 0.9,
        minChildSize: 0.5,
        expand: false,
        builder: (context, scrollController) => Padding(
          padding: const EdgeInsets.all(24.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: AppTheme.brandBorder,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Text(
                title,
                style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                    color: AppTheme.brandTextPrimary),
              ),
              const SizedBox(height: 16),
              Expanded(
                child: SingleChildScrollView(
                  controller: scrollController,
                  child: Text(
                    content,
                    style: const TextStyle(
                        fontSize: 14,
                        height: 1.6,
                        color: AppTheme.brandTextSecondary),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: () => Navigator.pop(context),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppTheme.brandPrimary,
                    elevation: 0,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(8)),
                  ),
                  child: const Text('Đã hiểu',
                      style: TextStyle(
                          color: Colors.white, fontWeight: FontWeight.bold)),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
