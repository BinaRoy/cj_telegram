package ohos_app_cangjie_entry.providers

import kit.PerformanceAnalysisKit.Hilog
import ohos_app_cangjie_entry.services.{getNoticesService, getTelegramEngineItemCacheService, JsonParser, JsonObject, JsonArray}
import ohos_app_cangjie_entry.core.mtproto.HelpPromoDataResponse
import std.collection.{ArrayList, HashMap}

/**
 * NoticesDataProvider — 将 Notices API 数据转为 UI 可用的 ViewModel
 *
 * 对应 iOS TelegramEngineNotices + Suggestions 的 UI 层适配
 * 提供：哪些提示需要展示、dismiss 操作、PromoData 等
 *
 * 本地存储：使用 ItemCacheService 存储已 dismiss 的 suggestion ID 列表
 * key: "notices_dismissed_ids" -> JSON array string
 */
public class NoticesDataProvider {
    private let noticesService = getNoticesService()
    private let cache = getTelegramEngineItemCacheService()
    private let dismissedCacheKey: String = "notices_dismissed_ids"

    /**
     * 获取需要展示的服务器建议列表（已过滤本地已 dismiss 的）
     * @param reload 是否强制从服务器重新拉取 PromoData
     */
    public func getServerProvidedSuggestions(reload: Bool): ArrayList<NoticeSuggestion> {
        let promo = this.noticesService.getPromoData()
        let serverDismissed = promo.dismissedSuggestions
        let localDismissed = this.getLocalDismissedIds()
        let allDismissed = HashMap<String, Bool>()
        for (id in serverDismissed) { allDismissed[id] = true }
        for (id in localDismissed) { allDismissed[id] = true }

        let result = ArrayList<NoticeSuggestion>()
        for (id in promo.pendingSuggestions) {
            if (!allDismissed.contains(id)) {
                let item = NoticeSuggestion()
                item.id = id
                item.title = this.suggestionIdToTitle(id)
                result.add(item)
            }
        }
        return result
    }

    /**
     * 获取已 dismiss 的建议 ID 列表（服务器 + 本地）
     */
    public func getDismissedSuggestions(): ArrayList<String> {
        let promo = this.noticesService.getPromoData()
        let result = ArrayList<String>()
        for (id in promo.dismissedSuggestions) { result.add(id) }
        for (id in this.getLocalDismissedIds()) { result.add(id) }
        return result
    }

    /**
     * Dismiss 指定建议（调用服务器 API + 更新本地缓存）
     */
    public func dismissSuggestion(suggestion: String): Unit {
        let ok = this.noticesService.dismissSuggestion(suggestion)
        if (ok) {
            Hilog.info(0, "CjTelegram", "[NoticesDataProvider] Server dismiss OK: ${suggestion}")
        }
        this.addLocalDismissedId(suggestion)
    }

    /**
     * 获取 PromoData 原始数据（供需要完整信息的调用方使用）
     */
    public func getPromoData(): HelpPromoDataResponse {
        return this.noticesService.getPromoData()
    }

    private func getLocalDismissedIds(): ArrayList<String> {
        match (this.cache.get(this.dismissedCacheKey)) {
            case Some(jsonStr) =>
                if (jsonStr.size > 0) {
                    let obj = JsonParser.parseObject(jsonStr)
                    let arr = obj.getArray("ids")
                    let result = ArrayList<String>()
                    var i: Int64 = 0
                    while (i < arr.size()) {
                        let s = arr.getString(i)
                        if (s.size > 0) { result.add(s) }
                        i = i + 1
                    }
                    return result
                }
                return ArrayList<String>()
            case None => return ArrayList<String>()
        }
    }

    private func addLocalDismissedId(id: String): Unit {
        let current = this.getLocalDismissedIds()
        if (!this.listContains(current, id)) {
            current.add(id)
            let obj = JsonObject()
            let arr = JsonArray()
            for (s in current) { arr.addString(s) }
            obj.setArray("ids", arr)
            this.cache.put(this.dismissedCacheKey, JsonParser.stringify(obj))
        }
    }

    private func listContains(list: ArrayList<String>, s: String): Bool {
        for (item in list) {
            if (item == s) { return true }
        }
        return false
    }

    private func suggestionIdToTitle(id: String): String {
        match (id) {
            case "AUTOARCHIVE_POPULAR" => return "Auto-archive popular chats"
            case "NEWCOMER_TICKS" => return "Newcomer ticks"
            case "VALIDATE_PHONE_NUMBER" => return "Validate phone number"
            case "VALIDATE_PASSWORD" => return "Validate password"
            case "SETUP_PASSWORD" => return "Setup password"
            case "PREMIUM_UPGRADE" => return "Upgrade to Premium"
            case "BIRTHDAY_SETUP" => return "Setup birthday"
            case "USERPIC_SETUP" => return "Setup profile photo"
            case _ => return id
        }
    }
}

/**
 * UI 可用的建议项
 */
public class NoticeSuggestion {
    public var id: String = ""
    public var title: String = ""
}
