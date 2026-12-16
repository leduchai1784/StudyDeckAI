import 'package:flutter/material.dart';

/// Attribution stays available without occupying the learning catalog.
class ContentSourcesButton extends StatelessWidget {
  const ContentSourcesButton(
      {super.key, this.wordAtlas = true, this.showReviewStatus = true});
  final bool wordAtlas;
  final bool showReviewStatus;

  @override
  Widget build(BuildContext context) => Align(
        alignment: Alignment.centerLeft,
        child: TextButton.icon(
          icon: const Icon(Icons.info_outline),
          label: const Text('Nguồn & giấy phép'),
          onPressed: () => showDialog<void>(
              context: context,
              builder: (context) => AlertDialog(
                    title: const Text('Nguồn & giấy phép'),
                    content: SingleChildScrollView(
                        child: SelectableText(wordAtlas
                            ? 'Word Atlas contributors — CC BY 4.0\n'
                                'Nguồn: https://github.com/designfuchen/word-atlas\n'
                                'Giấy phép: https://creativecommons.org/licenses/by/4.0/\n\n'
                                'Đã chọn lọc nghĩa/ví dụ, giữ tiếng Anh nguồn và bổ sung bản dịch Việt có AI hỗ trợ. '
                                'Nội dung nguồn và một số bản dịch có AI hỗ trợ. '
                                '${showReviewStatus ? 'Bản dịch đang chờ người duyệt. ' : ''}'
                                'Đây không phải danh sách IELTS chính thức.'
                            : 'Học liệu do chủ dự án cung cấp và xác nhận quyền sử dụng. '
                                'Thông tin nguồn của từng mục được giữ theo dữ liệu gốc.')),
                    actions: [
                      TextButton(
                          onPressed: () => Navigator.pop(context),
                          child: const Text('Đóng'))
                    ],
                  )),
        ),
      );
}
