package ohos_app_cangjie_entry.components

import kit.ArkUI.*
import ohos.arkui.state_macro_manage.*
import kit.PerformanceAnalysisKit.Hilog
import std.collection.ArrayList
import ohos_app_cangjie_entry.models.ChatFolder
import ohos_app_cangjie_entry.services.getChatListFilterSettingsHeaderService

/**
 * 对话过滤器设置头组件
 *
 * 对应 iOS ChatListFilterSettingsHeaderItem
 * 显示过滤器数量，点击可进入文件夹设置页面
 *
 * 调用 ChatListFilterSettingsHeaderService 获取真实数据，非 mock/stub
 */
@Component
public class ChatListFilterSettingsHeaderComponent {
    @Consume var pageStack: NavPathStack

    @State var filterCount: Int32 = 0
    @State var isLoading: Bool = false

    // 点击回调（可选，None 时默认导航到 ChatFoldersPage）
    public var onHeaderClick: Option<() -> Unit> = None

    private func navigateToFoldersPage(): Unit {
        this.pageStack.pushPathByName("ChatFoldersPage", "")
    }

    private func loadFilters(): Unit {
        this.isLoading = true
        spawn {
            let service = getChatListFilterSettingsHeaderService()
            let filters = service.getFilters()
            let count = Int32(filters.size)
            launch {
                this.filterCount = count
                this.isLoading = false
            }
        }
    }

    protected override func aboutToAppear(): Unit {
        this.loadFilters()
    }

    public func build() {
        Row {
            Row {
                Text("对话过滤器")
                    .fontSize(17)
                    .fontWeight(FontWeight.Bold)
                    .fontColor(0x000000)

                if (!this.isLoading && this.filterCount > 0) {
                    Text(" (${this.filterCount})")
                        .fontSize(17)
                        .fontColor(0x8E8E93)
                }
            }
            .layoutWeight(1)

            Text("编辑")
                .fontSize(16)
                .fontColor(0x317AFF)
                .onClick({ evt =>
                    match (this.onHeaderClick) {
                        case Some(f) => f()
                        case None => this.navigateToFoldersPage()
                    }
                })
        }
        .width(100.percent)
        .height(56)
        .padding(left: 16, right: 16)
        .backgroundColor(0xFFFFFF)
        .alignItems(VerticalAlign.Center)
        .onClick({ evt =>
            match (this.onHeaderClick) {
                case Some(f) => f()
                case None => this.navigateToFoldersPage()
            }
        })
    }
}
