package ohos_app_cangjie_entry.pages

/**
 * 通话记录列表页面 (CallListControllerNode)
 *
 * 列表视图逻辑已内联至 CallHistoryPage。
 * 因 @Component @Prop 宏对 filterType/isEditMode/avatarVersion 等存在 createProp 展开问题，
 * 暂不独立为 @Component，由 CallHistoryPage 与 CallListService 协作实现。
 *
 * 对应 iOS: CallListControllerNode, CallListNode
 * 自管理数据：从 CallListService 加载，loading/empty/list 状态在 CallHistoryPage 中处理
 */
// 占位文件，实际逻辑在 CallHistoryPage.build() 中
