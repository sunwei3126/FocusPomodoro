# 专注番茄钟

极简中文 SwiftUI iOS 番茄钟：25 分钟倒计时、开始/暂停、重置。响铃完成的番茄写入当日记录；中途重置不记录。

## 构建

```bash
xcodegen generate
xcodebuild \
  -project FocusPomodoro.xcodeproj \
  -scheme FocusPomodoro \
  -destination 'platform=iOS Simulator,name=iPhone 18 Pro' \
  CODE_SIGNING_ALLOWED=NO \
  test
```

需要 Xcode 与 [XcodeGen](https://github.com/yonaskolb/XcodeGen)。
