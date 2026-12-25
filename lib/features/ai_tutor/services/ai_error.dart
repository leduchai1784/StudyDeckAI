enum AiErrorCode {
  empty,
  network,
  timeout,
  unauthorized,
  rateLimited,
  invalidResponse,
  serviceUnavailable,
  insufficientContext,
  cancelled,
}

class AiException implements Exception {
  const AiException(this.code);
  final AiErrorCode code;

  String get message => switch (code) {
        AiErrorCode.empty => 'AI chưa trả về nội dung. Vui lòng thử lại.',
        AiErrorCode.network =>
          'Không thể kết nối AI. Kiểm tra Internet và thử lại.',
        AiErrorCode.timeout => 'AI phản hồi quá lâu. Vui lòng thử lại.',
        AiErrorCode.unauthorized => 'Vui lòng đăng nhập lại để sử dụng AI.',
        AiErrorCode.rateLimited =>
          'Bạn đã gửi quá nhiều yêu cầu AI. Vui lòng thử lại sau.',
        AiErrorCode.invalidResponse =>
          'Phản hồi AI không hợp lệ. Vui lòng thử lại.',
        AiErrorCode.serviceUnavailable =>
          'Dịch vụ AI chưa khả dụng. Bài làm và bản thu của bạn được giữ nguyên.',
        AiErrorCode.insufficientContext =>
          'Chưa đủ thông tin để AI đánh giá. Vui lòng bổ sung bài làm.',
        AiErrorCode.cancelled => 'Đã dừng yêu cầu AI.',
      };

  static String messageFor(Object error) => error is AiException
      ? error.message
      : const AiException(AiErrorCode.serviceUnavailable).message;

  // Never interpolate an underlying HTTP/provider exception or response.
  @override
  String toString() => 'AiException(${code.name})';
}

/// A malformed local history is not an empty conversation. Keep its contents
/// until the learner deliberately clears it or a later read succeeds.
class AiHistoryReadException extends AiException {
  const AiHistoryReadException() : super(AiErrorCode.invalidResponse);

  @override
  String get message =>
      'Chưa đọc được lịch sử trò chuyện. Dữ liệu đã lưu vẫn được giữ nguyên. '
      'Thử lại hoặc chọn Hội thoại mới để xóa sau khi xác nhận.';
}


/// Keep the same trimmed UTF-16 length limit as the chat gateway. Do not
/// truncate a learner's draft or their Vietnamese/English IME composition.
bool aiTutorPromptTooLong(String text) => text.trim().length > 2000;

class AiChatPromptTooLongException extends AiException {
  const AiChatPromptTooLongException()
      : super(AiErrorCode.insufficientContext);

  static const limitMessage =
      'Câu hỏi tối đa 2.000 ký tự. Hãy rút gọn trước khi gửi.';

  @override
  String get message => limitMessage;
}
