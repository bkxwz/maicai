# 瓜菜宝（卖菜记账 App）

一个专为老人设计的卖菜记账 Flutter 应用，界面简洁、大字号易操作、离线可用。

## 功能特点

- 📅 **自动记录日期 & 补记往日账**：默认记录今日，点击日期可补记往日遗漏账目，跨零点自动刷新
- 🥬 **五种常见菜品**：豆角、菜心、白菜、瓜软、白瓜（3+2 大卡片排布，方便老人点选）
- 🔢 **自适应大号数字键盘**：内置退格、长按清零、防误触连点保护，全程无需系统键盘
- ↩️ **记错一键撤销**：记账成功后支持 3 秒内一键撤销，也支持查看当日明细随时删除
- 📈 **菜品明细与修改**：支持按「本月 / 近7天 / 上月 / 自定义日期范围」统计，支持修改金额、菜品与日期
- 📜 **历史总收入**：按天汇总并展示农历日期、各菜品累计总额，点击日期卡片可查看当日流水
- 🔄 **跨设备备份与导入**：支持一键复制备份文本、分享 JSON 文件、导出 CSV 表格与微信文字账单；导入自动去重与格式校验，支持一键从剪贴板导入

## 项目结构

```
maicai/
├── lib/
│   ├── main.dart                     # 应用入口与主题配置
│   ├── models/
│   │   ├── vegetable.dart            # 菜品统一配置
│   │   └── record.dart               # 交易与日汇总数据模型
│   ├── screens/
│   │   ├── home_screen.dart          # 主记账界面
│   │   ├── vegetable_detail.dart     # 菜品明细与编辑页
│   │   ├── history_screen.dart       # 历史总收入页
│   │   └── import_screen.dart        # 数据导入页
│   ├── services/
│   │   ├── storage_service.dart      # 本地存储与缓存服务
│   │   ├── export_service.dart       # 备份/导出/分享服务（兼容 Android 与 Web）
│   │   └── sound_service.dart        # 按键音效与震动反馈
│   ├── utils/
│   │   ├── format.dart               # 金额精度处理与日期工具
│   │   └── lunar_helper.dart         # 农历转换工具
│   └── widgets/
│       └── numpad.dart               # 自适应大号数字键盘
├── test/                             # 单元测试
└── android/                          # Android 原生配置
```

## 本地运行与测试

```bash
flutter pub get
flutter analyze
flutter test
flutter run
```

## 打包发布

```bash
flutter build apk --release
```

APK 输出路径：`build/app/outputs/flutter-apk/app-release.apk`。
版本号在 `pubspec.yaml` 中使用标准 `major.minor.patch+versionCode` 格式维护（例如 `2.0.9+20009`）。
