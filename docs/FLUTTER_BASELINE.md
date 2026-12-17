# FLUTTER_BASELINE — short official rules for this project

Sources: docs.flutter.dev (architecture, platforms, adaptive UI, Flutter-for-RN).

1. Separate **UI** and **data** layers; use **repositories**
2. **ViewModels** hold logic; widgets stay dumb
3. **Unidirectional** data flow; prefer immutable models
4. **go_router** for navigation
5. One codebase for Android / iOS / Web / Windows
6. Layout by **window size**, not device type strings
7. iOS **build** needs Mac + Xcode; Windows folder can still hold iOS project files
8. Test repositories/ViewModels with fakes; widget-test screens
