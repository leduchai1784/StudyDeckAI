# StudyDeckAI

Nền tảng học tập thông minh tích hợp AI (Mobile App - Flutter):
- **Entry point**: `lib/main.dart`

---

## Hướng Dẫn Chạy & Build App

### Chạy ứng dụng trên thiết bị / Emulator:
```bash
flutter run
```

### Build ứng dụng:
```bash
# Android APK
flutter build apk

# Android App Bundle
flutter build appbundle

# iOS
flutter build ios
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
