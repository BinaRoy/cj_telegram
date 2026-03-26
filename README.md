# CJ Telegram - 主页 Tab 框架实现

> Telegram iOS 到仓颉 (Cangjie) 的转换 - Phase 1.2: 主页 Tab 框架

## 📁 项目结构

```
cj_telegram/
├── entry/
│   ├── libs/
│   │   ├── arm64-v8a/                     # arm64 原生库
│   │   └── stdx/                          # 仓颉标准扩展库
│   ├── src/
│   │   └── main/
│   │       ├── cangjie/
│   │       │   ├── index.cj               # 应用入口
│   │       │   ├── main_ability.cj        # Ability 入口
│   │       │   ├── ability_stage.cj       # AbilityStage
│   │       │   └── pages/
│   │       │       ├── MainTabPage.cj     # 主 Tab 页面
│   │       │       ├── ChatListPage.cj    # 聊天列表
│   │       │       ├── ContactListPage.cj # 联系人
│   │       │       └── SettingsPage.cj    # 设置
│   │       ├── cpp/
│   │       │   ├── tgcalls_ohos/          # VoIP 库源码及构建脚本
│   │       │   └── third_party/           # 第三方依赖构建脚本
│   │       ├── module.json5
│   │       └── resources/
│   └── cjpm.toml
└── README.md (本文件)
```

## 🔧 编译和运行

### 前置要求

- DevEco Studio 5.0+
- 仓颉编译器 1.1.0+
- HarmonyOS Next SDK


### 运行应用

1. 在 DevEco Studio 中打开项目
2. 选择设备 (模拟器或真机)
3. 在 Project Structure 中，更新 Signing Config
4. 点击 Run 按钮


**优势**:
- 🎯 更简洁的声明式语法
- 🚀 自动处理 Tab 切换动画
- 💡 内置状态管理
- 🎨 易于自定义样式

## 📚 参考资料

### iOS 源码
- `submodules/TabBarUI/Sources/TabBarController.swift`
- `submodules/TabBarUI/Sources/TabBarNode.swift`
- `submodules/TelegramUI/Sources/TelegramRootController.swift`

### 仓颉文档
- [Tabs 组件](https://developer.huawei.com/consumer/cn/cangjie/)
- [@Builder 宏](https://developer.huawei.com/consumer/cn/cangjie/)
- [@State 状态管理](https://developer.huawei.com/consumer/cn/cangjie/)

## 📄 许可证

本项目为学习和研究 iOS 到仓颉转换的实验性项目。

---