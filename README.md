# StudyDeckAI

Nền tảng học tập thông minh tích hợp AI (Mobile App - Flutter):
- **Entry point**: `lib/main.dart`

---

## Hướng Dẫn Chạy & Build App

### Chạy ứng dụng trên thiết bị / Emulator:
```bash
flutter run
```

### Chạy thử trên Web (Chrome)

Từ thư mục dự án, chạy trong CMD:

```cmd
tool\run_web.cmd
```

Ứng dụng mở tại `http://localhost:7357`. Giữ cửa sổ lệnh đang chạy;
nhấn `r` để hot reload, `R` để hot restart hoặc `q` để dừng.
VS Code có cấu hình **StudyDeck AI — Web (localhost:7357)** để chạy bằng F5.
[Hướng dẫn Web, đăng nhập Google và giới hạn hiện tại](docs/FLUTTER_WEB_LOCAL.md).

### Build ứng dụng:
```bash
# Android APK
flutter build apk

# Android App Bundle
flutter build appbundle

# iOS
flutter build ios

# Web (JavaScript)
flutter build web
```

---

## Cấu Trúc Thư Mục

```
lib/
├── main.dart             # Entry point duy nhất của ứng dụng
├── app/                  # Cấu hình App, GoRouter, Theme
├── core/                 # Constants, network, storage, DI, utils
├── models/               # Data Models (User, Deck, EduWord, Grammar, Quiz...)
├── services/             # API & Business Services (Auth, Learning, Flashcard, AI Tutor...)
├── features/             # Các màn hình và tính năng chính (Home, Learning, Flashcard, AI Tutor, Profile...)
└── shared/               # Widgets và Layout dùng chung (MobileScaffold, AppBackButton...)
```

`supabase/` chứa cấu hình CLI và migration được quản lý qua Git. [Hướng dẫn kết nối GitHub với Supabase](supabase/README.md)
