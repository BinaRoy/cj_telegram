package ohos_app_cangjie_entry.pages

import kit.ArkUI.*
import ohos.arkui.state_macro_manage.*
import kit.PerformanceAnalysisKit.Hilog
import std.collection.ArrayList
import ohos_app_cangjie_entry.models.ChatFolder
import ohos_app_cangjie_entry.components.ChatListFilterSettingsHeaderComponent

/**
 * 聊天文件夹页面（Phase E4）
 * 
 * 参照 TelegramHarmony ChatFoldersPage.ets
 * 支持创建和管理聊天文件夹（Chat Filters）
 * 
 * 功能:
 * - 显示已有的聊天文件夹列表
 * - 创建新文件夹
 * - 编辑/删除文件夹
 * - 推荐的默认文件夹
 */
@Component
public class ChatFoldersPage {
    @Consume var pageStack: NavPathStack
    
    // 文件夹列表
    @State var folders: ArrayList<ChatFolder> = ArrayList<ChatFolder>()
    
    // 推荐文件夹
    @State var recommendedFolders: ArrayList<ChatFolder> = ArrayList<ChatFolder>()
    
    // 是否正在编辑
    @State var isEditing: Bool = false
    
    protected override func aboutToAppear(): Unit {
        // 加载默认推荐文件夹
        let unread = ChatFolder()
        unread.name = "未读消息"
        unread.icon = "📬"
        unread.filterType = "unread"
        
        let personal = ChatFolder()
        personal.name = "个人"
        personal.icon = "👤"
        personal.filterType = "personal"
        
        let groups = ChatFolder()
        groups.name = "群组"
        groups.icon = "👥"
        groups.filterType = "groups"
        
        let channels = ChatFolder()
        channels.name = "频道"
        channels.icon = "📢"
        channels.filterType = "channels"
        
        let bots = ChatFolder()
        bots.name = "机器人"
        bots.icon = "🤖"
        bots.filterType = "bots"
        
        this.recommendedFolders = ArrayList<ChatFolder>()
        this.recommendedFolders.add(unread)
        this.recommendedFolders.add(personal)
        this.recommendedFolders.add(groups)
        this.recommendedFolders.add(channels)
        this.recommendedFolders.add(bots)
    }
    
    public func build() {
        NavDestination() {
        Column {
            // 导航栏
            Row {
                Text("← 返回")
                    .fontSize(16)
                    .fontColor(0x317AFF)
                    .onClick({ evt =>
                        this.pageStack.pop()
                    })
                
                Blank().layoutWeight(1)
                
                Text("聊天文件夹")
                    .fontSize(18)
                    .fontWeight(FontWeight.Bold)
                    .fontColor(0x000000)
                
                Blank().layoutWeight(1)
                
                Text(if (this.isEditing) { "完成" } else { "编辑" })
                    .fontSize(16)
                    .fontColor(0x317AFF)
                    .onClick({ evt =>
                        this.isEditing = !this.isEditing
                    })
            }
            .width(100.percent)
            .height(56)
            .padding(left: 16, right: 16)
            .backgroundColor(0xFFFFFF)
            .alignItems(VerticalAlign.Center)
            
            // 内容
            List {
                // 对话过滤器设置头（已在 ChatFoldersPage 内，点击不导航）
                ListItem {
                    Column {
                        ChatListFilterSettingsHeaderComponent(onHeaderClick: Some({ => () }))
                    }
                }

                // 已有文件夹
                if (!this.folders.isEmpty()) {
                    ListItem {
                        Text("我的文件夹")
                            .fontSize(14)
                            .fontColor(0x8E8E93)
                            .padding(left: 16, top: 16, bottom: 8)
                    }
                    
                    ForEach(this.folders, { folder: ChatFolder, index: Int64 =>
                        ListItem {
                            Row {
                                Text(folder.icon)
                                    .fontSize(20)
                                    .margin(right: 12)
                                
                                Text(folder.name)
                                    .fontSize(16)
                                    .fontColor(0x000000)
                                    .layoutWeight(1)
                                
                                if (this.isEditing) {
                                    Text("🗑")
                                        .fontSize(20)
                                        .onClick({ evt =>
                                            this.folders.remove(at: index)
                                            let newList = ArrayList<ChatFolder>()
                                            for (f in this.folders) {
                                                newList.add(f)
                                            }
                                            this.folders = newList
                                        })
                                }
                            }
                            .width(100.percent)
                            .padding(left: 16, right: 16, top: 12, bottom: 12)
                            .backgroundColor(0xFFFFFF)
                        }
                    })
                }
                
                // 创建新文件夹
                ListItem {
                    Row {
                        Text("＋")
                            .fontSize(20)
                            .fontColor(0x317AFF)
                            .margin(right: 12)
                        
                        Text("创建新文件夹")
                            .fontSize(16)
                            .fontColor(0x317AFF)
                    }
                    .width(100.percent)
                    .padding(left: 16, right: 16, top: 12, bottom: 12)
                    .backgroundColor(0xFFFFFF)
                    .onClick({ evt =>
                        Hilog.info(0, "CjTelegram", "[ChatFoldersPage] Create new folder tapped")
                    })
                }
                
                // 推荐文件夹
                ListItem {
                    Text("推荐的文件夹")
                        .fontSize(14)
                        .fontColor(0x8E8E93)
                        .padding(left: 16, top: 24, bottom: 8)
                }
                
                ForEach(this.recommendedFolders, { folder: ChatFolder, index: Int64 =>
                    ListItem {
                        Row {
                            Text(folder.icon)
                                .fontSize(20)
                                .margin(right: 12)
                            
                            Text(folder.name)
                                .fontSize(16)
                                .fontColor(0x000000)
                                .layoutWeight(1)
                            
                            Text("添加")
                                .fontSize(14)
                                .fontColor(0x317AFF)
                                .padding(left: 12, right: 12, top: 6, bottom: 6)
                                .borderRadius(8)
                                .backgroundColor(0xF0F0FF)
                                .onClick({ evt =>
                                    // 添加到我的文件夹
                                    this.folders.add(folder)
                                    let newList = ArrayList<ChatFolder>()
                                    for (f in this.folders) {
                                        newList.add(f)
                                    }
                                    this.folders = newList
                                    
                                    // 从推荐列表移除
                                    this.recommendedFolders.remove(at: index)
                                    let newRecommended = ArrayList<ChatFolder>()
                                    for (f in this.recommendedFolders) {
                                        newRecommended.add(f)
                                    }
                                    this.recommendedFolders = newRecommended
                                    
                                    Hilog.info(0, "CjTelegram", "[ChatFoldersPage] Added folder: ${folder.name}")
                                })
                        }
                        .width(100.percent)
                        .padding(left: 16, right: 16, top: 12, bottom: 12)
                        .backgroundColor(0xFFFFFF)
                    }
                })
                
                // 说明文字
                ListItem {
                    Text("创建文件夹来组织你的聊天。你可以在文件夹设置中指定包含或排除的聊天。")
                        .fontSize(13)
                        .fontColor(0x8E8E93)
                        .padding(left: 16, right: 16, top: 16, bottom: 16)
                }
            }
            .width(100.percent)
            .layoutWeight(1)
            .backgroundColor(0xF2F2F7)
            .divider(ListDividerOptions(strokeWidth: 1, color: 0xF0F0F0, startMargin: 48, endMargin: 0))
        }
        .width(100.percent)
        .height(100.percent)
        .backgroundColor(0xF2F2F7)
        }
        .hideTitleBar(true)
    }
}
