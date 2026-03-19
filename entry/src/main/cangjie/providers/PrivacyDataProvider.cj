package ohos_app_cangjie_entry.providers

import ohos_app_cangjie_entry.services.*

public struct PrivacyRulesData {
    public var phoneNumber: String = "everybody"
    public var lastSeen: String = "everybody"
    public var profilePhoto: String = "everybody"
    public var forwards: String = "everybody"
    public var groups: String = "everybody"
    public var calls: String = "everybody"
    public var voiceMessages: String = "everybody"
    public var blockedCount: Int32 = 0
}

public class PrivacyDataProvider {
    private let service: PrivacyEngineService = getPrivacyEngineService()

    public func loadAllPrivacySettings(): PrivacyRulesData {
        var data = PrivacyRulesData()
        data.phoneNumber = this.service.getPrivacy(PrivacyEngineService.KEY_PHONE_NUMBER)
        data.lastSeen = this.service.getPrivacy(PrivacyEngineService.KEY_LAST_SEEN)
        data.profilePhoto = this.service.getPrivacy(PrivacyEngineService.KEY_PROFILE_PHOTO)
        data.forwards = this.service.getPrivacy(PrivacyEngineService.KEY_FORWARDS)
        data.groups = this.service.getPrivacy(PrivacyEngineService.KEY_GROUPS)
        data.calls = this.service.getPrivacy(PrivacyEngineService.KEY_CALLS)
        data.voiceMessages = this.service.getPrivacy(PrivacyEngineService.KEY_VOICE_MESSAGES)
        data.blockedCount = this.service.getBlockedCount()
        return data
    }

    public func updatePrivacyRule(keyConstructor: UInt32, value: String): String {
        return this.service.setPrivacy(keyConstructor, value)
    }

    public func getPrivacyDisplayText(value: String): String {
        if (value == "everybody") { return "Everybody" }
        if (value == "contacts") { return "My Contacts" }
        if (value == "nobody") { return "Nobody" }
        return value
    }

    public func cyclePrivacy(current: String): String {
        if (current == "everybody") { return "contacts" }
        if (current == "contacts") { return "nobody" }
        return "everybody"
    }
}
