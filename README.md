# CJ Telegram - 主页 Tab 框架实现

> Telegram iOS 到仓颉 (Cangjie) 的转换 - Phase 1.2: 主页 Tab 框架

## 📁 项目结构

```
cj_telegram/
├── entry/
│   ├── libs/
│   │   ├── arm64-v8a/                     # arm64 原生库（TDLib、OpenSSL、TgCalls 等）
│   │   └── stdx/                          # 仓颉标准扩展库（stdx）
│   ├── src/
│   │   └── main/
│   │       ├── cangjie/
│   │       │   ├── index.cj              # 应用入口
│   │       │   ├── main_ability.cj        # Ability 入口
│   │       │   ├── ability_stage.cj       # AbilityStage
│   │       │   └── pages/
│   │       │       ├── MainTabPage.cj     # 主 Tab 页面 ✨
│   │       │       ├── ChatListPage.cj    # 聊天列表 (占位)
│   │       │       ├── ContactListPage.cj # 联系人 (占位)
│   │       │       └── SettingsPage.cj    # 设置 (占位)
│   │       ├── cpp/
│   │       │   ├── tgcalls_ohos/          # VoIP 库源码及构建脚本
│   │       │   └── third_party/           # 第三方依赖构建脚本
│   │       ├── module.json5
│   │       └── resources/
│   └── cjpm.toml
└── README.md (本文件)
```

## 🎯 实现概述

### iOS 到仓颉的映射

| iOS 组件 | 仓颉组件 | 文件 |
|---------|---------|------|
| `TabBarController` | `Tabs` | MainTabPage.cj |
| `UITabBarItem` | `TabContent + .tabBar()` | MainTabPage.cj |
| `ChatListController` | `ChatListPage` | ChatListPage.cj |
| `ContactsController` | `ContactListPage` | ContactListPage.cj |
| `PeerInfoScreen` | `SettingsPage` | SettingsPage.cj |

### 核心特性

✅ **已实现**:
- 底部 Tab 导航框架 (3 个 Tab)
- 自定义 Tab 栏样式 (@Builder)
- Tab 切换逻辑 (onChange)
- 选中/未选中状态切换
- 占位页面 (ChatList, Contacts, Settings)
- 单元测试覆盖

⏳ **待实现** (后续 Phase):
- 聊天列表完整实现 (Phase 1.3)
- 联系人列表 (Phase 3)
- 设置页面 (Phase 3)
- 角标显示 (Phase 3)

## 🔧 编译和运行

### 前置要求

- DevEco Studio 5.0+
- 仓颉编译器 1.1.0+
- HarmonyOS Next SDK

### 编译项目

```bash
cd cj_telegram/entry
cjpm build
```

### 运行应用

1. 在 DevEco Studio 中打开项目
2. 选择设备 (模拟器或真机)
3. 点击 Run 按钮

或使用命令行:

```bash
cjpm run
```

## ✅ 运行测试

### 运行所有测试

```bash
cd cj_telegram/entry
cjpm test
```

### 测试覆盖

当前测试涵盖:
- ✅ Tab 数量验证
- ✅ 默认选中状态
- ✅ Tab 切换逻辑
- ✅ Tab 标题验证
- ✅ 颜色配置验证
- ✅ Tab 栏高度验证
- ✅ 图标大小验证
- ✅ 页面占位验证
- ✅ 集成流程测试

## 📝 代码详解

### MainTabPage.cj

主页 Tab 框架，使用 `Tabs` 组件实现底部导航:

```cangjie
@Entry
@Component
public class MainTabPage {
    @State var currentIndex: Int32 = 0
    
    @Builder
    func tabBuilder(title: String, targetIndex: Int32, 
                    normalIcon: String, selectedIcon: String) {
        // 自定义 Tab 栏样式
    }
    
    public func build() {
        Tabs(barPosition: BarPosition.End) {
            TabContent { ChatListPage() }
            TabContent { ContactListPage() }
            TabContent { SettingsPage() }
        }
        .onChange({ index => this.currentIndex = index })
    }
}
```

### 关键概念

1. **@State**: 状态变量，用于追踪当前选中的 Tab
2. **@Builder**: 自定义构建函数，用于构建 Tab 栏样式
3. **Tabs**: 选项卡容器组件
4. **TabContent**: 各个 Tab 的内容页
5. **barPosition**: 导航栏位置 (End = 底部)
6. **onChange**: Tab 切换事件回调

## 🔍 与 iOS 的对比

### iOS TabBarController

```swift
let tabBarController = TabBarControllerImpl()
var controllers: [ViewController] = []
controllers.append(ContactsController())
controllers.append(ChatListController())
controllers.append(SettingsController())
tabBarController.setControllers(controllers, selectedIndex: 1)
```

### 仓颉 Tabs

```cangjie
Tabs(barPosition: BarPosition.End) {
    TabContent { ContactListPage() }
    TabContent { ChatListPage() }
    TabContent { SettingsPage() }
}
```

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

### 项目文档
- [实施计划](../../ios2cj/docs/cj_telegram/implementation/01_main_tab_framework.md)
- [MVP 路线图](../../ios2cj/docs/cj_telegram/03_mvp_implementation_roadmap.md)

## 🚀 下一步

1. ✅ 完成主页 Tab 框架 (当前)
2. ⏭️ 实现聊天列表页 (Phase 1.3)
   - ChatListItem 组件
   - Mock 数据
   - 列表渲染
3. ⏭️ 实现聊天详情页 (Phase 1.4)
4. ⏭️ 实现页面导航 (Phase 1.5)

## 📄 许可证

本项目为学习和研究 iOS 到仓颉转换的实验性项目。

---

*最后更新: 2026-02-03*
