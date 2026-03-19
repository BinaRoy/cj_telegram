package ohos_app_cangjie_entry.pages

import kit.ArkUI.*
import ohos.arkui.state_macro_manage.*
import kit.PerformanceAnalysisKit.Hilog
import std.time.*
import ohos_app_cangjie_entry.services.*
import ohos_app_cangjie_entry.core.mtproto.*
import ohos_app_cangjie_entry.core.storage.getAuthStorage

/**
 * Username Settings Page (J4)
 * Set or change Telegram username.
 * P3-2: Real API integration with account.checkUsername + account.updateUsername
 */
@Component
public class UsernameSettingsPage {
    @Consume var pageStack: NavPathStack

    @State var username: String = ""
    @State var originalUsername: String = ""
    @State var availabilityStatus: String = ""
    @State var statusColor: UInt32 = 0x8E8E93
    @State var isSaving: Bool = false
    @State var isChecking: Bool = false
    @State var isUsernameValid: Bool = false
    @State var checkVersion: Int64 = 0

    public func aboutToAppear(): Unit {
        let authStorage = getAuthStorage()
        match (authStorage.getUserData()) {
            case Some(userData) =>
                this.username = userData.username
                this.originalUsername = userData.username
                if (userData.username.size > 0) {
                    this.availabilityStatus = "This is your current username"
                    this.statusColor = 0x8E8E93
                    this.isUsernameValid = true
                }
            case None => ()
        }
    }

    private func validateUsernameFormat(name: String): (Bool, String) {
        if (name.size == 0) {
            return (true, "")
        }

        if (name.size < 5) {
            return (false, "Username must be at least 5 characters")
        }
        if (name.size > 32) {
            return (false, "Username must be at most 32 characters")
        }

        let runes = name.toRuneArray()

        let first = runes[0]
        let firstIsLetter = (first >= r'a' && first <= r'z') || (first >= r'A' && first <= r'Z')
        if (!firstIsLetter) {
            return (false, "Username must start with a letter")
        }

        let last = runes[runes.size - 1]
        if (last == r'_') {
            return (false, "Username cannot end with an underscore")
        }

        var prevUnderscore = false
        var i: Int64 = 0
        while (i < runes.size) {
            let ch = runes[i]
            let isValid = (ch >= r'a' && ch <= r'z') || (ch >= r'A' && ch <= r'Z') || (ch >= r'0' && ch <= r'9') || ch == r'_'
            if (!isValid) {
                return (false, "Username can only contain a-z, 0-9 and underscores")
            }
            if (ch == r'_') {
                if (prevUnderscore) {
                    return (false, "Username cannot have consecutive underscores")
                }
                prevUnderscore = true
            } else {
                prevUnderscore = false
            }
            i += 1
        }

        return (true, "")
    }

    private func scheduleAvailabilityCheck(version: Int64) {
        spawn {
            sleep(Duration.millisecond * 500)
            let stillCurrent = this.checkVersion == version
            if (stillCurrent) {
                launch { this.checkUsernameAvailability() }
            }
        }
    }

    private func checkUsernameAvailability() {
        let nameCopy = this.username
        if (nameCopy.size == 0) {
            return
        }

        if (nameCopy == this.originalUsername) {
            this.availabilityStatus = "This is your current username"
            this.statusColor = 0x8E8E93
            this.isUsernameValid = true
            this.isChecking = false
            return
        }

        this.isChecking = true
        spawn {
            var status = ""
            var color: UInt32 = 0x8E8E93
            var valid = false
            try {
                let client = getMTProtoClient()
                let req = AccountCheckUsername()
                req.username = nameCopy
                let responseData = client.sendRequest(req.toBytes())

                if (responseData.size >= 4) {
                    let deser = TLDeserializer(responseData)
                    let ctor = deser.readUInt32()

                    if (ctor == TLConstructors.RPC_ERROR || ctor == 0x2144ca19) {
                        let errCode = deser.readInt32()
                        let errMsg = deser.readString()
                        Hilog.info(0, "CjTelegram", "[Username] RPC Error checking: ${errCode} - ${errMsg}")

                        if (errMsg.contains("USERNAME_INVALID")) {
                            status = "Invalid username format"
                            color = 0xFF3B30
                            valid = false
                        } else {
                            status = "Error checking availability"
                            color = 0xFF3B30
                            valid = false
                        }
                    } else if (ctor == TLConstructors.BOOL_TRUE) {
                        status = "This username is available"
                        color = 0x34C759
                        valid = true
                    } else if (ctor == TLConstructors.BOOL_FALSE) {
                        status = "This username is already taken"
                        color = 0xFF3B30
                        valid = false
                    } else {
                        Hilog.info(0, "CjTelegram", "[Username] Unknown response ctor for checkUsername")
                        status = "This username is available"
                        color = 0x34C759
                        valid = true
                    }
                }
            } catch (e: Exception) {
                Hilog.info(0, "CjTelegram", "[Username] Check error: ${e}")
                status = "Error checking availability"
                color = 0xFF3B30
                valid = false
            }
            let finalStatus = status
            let finalColor = color
            let finalValid = valid
            launch {
                this.availabilityStatus = finalStatus
                this.statusColor = finalColor
                this.isUsernameValid = finalValid
                this.isChecking = false
            }
        }
    }

    private func saveUsername() {
        if (this.isSaving) {
            return
        }

        let nameCopy = this.username

        if (nameCopy == this.originalUsername) {
            this.pageStack.pop()
            return
        }

        if (nameCopy.size > 0 && !this.isUsernameValid) {
            return
        }

        this.isSaving = true
        Hilog.info(0, "CjTelegram", "[Username] Saving username...")

        spawn {
            var errStatus = ""
            var needPop = false
            try {
                let client = getMTProtoClient()
                let req = AccountUpdateUsername()
                req.username = nameCopy
                let responseData = client.sendRequest(req.toBytes())

                if (responseData.size >= 4) {
                    let deser = TLDeserializer(responseData)
                    let ctor = deser.readUInt32()

                    if (ctor == TLConstructors.RPC_ERROR || ctor == 0x2144ca19) {
                        let errCode = deser.readInt32()
                        let errMsg = deser.readString()
                        Hilog.info(0, "CjTelegram", "[Username] RPC Error saving: ${errCode} - ${errMsg}")

                        if (errMsg.contains("USERNAME_INVALID")) {
                            errStatus = "Invalid username format"
                        } else if (errMsg.contains("USERNAME_OCCUPIED")) {
                            errStatus = "This username is already taken"
                        } else if (errMsg.contains("USERNAME_NOT_MODIFIED")) {
                            Hilog.info(0, "CjTelegram", "[Username] Username not modified, treating as success")
                            needPop = true
                        } else {
                            errStatus = "Failed to save: ${errMsg}"
                        }
                    } else {
                        Hilog.info(0, "CjTelegram", "[Username] Username updated successfully")
                        let authStorage = getAuthStorage()
                        match (authStorage.getUserData()) {
                            case Some(userData) =>
                                userData.username = nameCopy
                                authStorage.saveUserData(userData)
                            case None => ()
                        }
                        needPop = true
                    }
                }
            } catch (e: Exception) {
                Hilog.info(0, "CjTelegram", "[Username] Save error: ${e}")
                errStatus = "Save failed, please try again"
            }
            let finalErrStatus = errStatus
            let finalNeedPop = needPop
            launch {
                if (finalErrStatus.size > 0) {
                    this.availabilityStatus = finalErrStatus
                    this.statusColor = 0xFF3B30
                    this.isUsernameValid = false
                }
                this.isSaving = false
                if (finalNeedPop) {
                    this.pageStack.pop()
                }
            }
        }
    }

    private func getHasChanges(): Bool {
        return this.username != this.originalUsername
    }

    private func getSaveButtonColor(): UInt32 {
        if (this.isSaving) {
            return 0xCCCCCC
        }
        if (!this.getHasChanges()) {
            return 0xCCCCCC
        }
        if (this.username.size > 0 && !this.isUsernameValid) {
            return 0xCCCCCC
        }
        return 0x0088CC
    }

    public func build() {
        NavDestination() {
            Column {
                Row {
                    Text("Cancel")
                        .fontSize(17)
                        .fontColor(0x007AFF)
                        .onClick({ evt => this.pageStack.pop() })
                    Blank().layoutWeight(1)
                    Text("Username")
                        .fontSize(18)
                        .fontWeight(FontWeight.Bold)
                        .fontColor(0x000000)
                    Blank().layoutWeight(1)
                    Text("Done")
                        .fontSize(17)
                        .fontColor(this.getSaveButtonColor())
                        .onClick({ evt =>
                            this.saveUsername()
                        })
                }
                .width(100.percent)
                .height(56)
                .padding(left: 16, right: 16)
                .backgroundColor(0xFFFFFF)
                .alignItems(VerticalAlign.Center)

                Scroll {
                    Column {
                        Text("Username")
                            .fontSize(13)
                            .fontColor(0x8E8E93)
                            .margin(left: 16, top: 24, bottom: 8)
                            .width(100.percent)

                        Column {
                            Row {
                                Text("@")
                                    .fontSize(17)
                                    .fontColor(0x000000)
                                    .margin(right: 8)
                                TextInput(text: this.username, placeholder: "username")
                                    .layoutWeight(1)
                                    .height(44)
                                    .backgroundColor(0x00000000)
                                    .onChange({ value: String =>
                                        this.username = value
                                        this.checkVersion += 1

                                        if (value.size == 0) {
                                            this.availabilityStatus = ""
                                            this.statusColor = 0x8E8E93
                                            this.isUsernameValid = true
                                            this.isChecking = false
                                            return
                                        }

                                        let validation = this.validateUsernameFormat(value)
                                        let isFormatValid = validation[0]
                                        let formatError = validation[1]

                                        if (!isFormatValid) {
                                            this.availabilityStatus = formatError
                                            this.statusColor = 0xFF3B30
                                            this.isUsernameValid = false
                                            return
                                        }

                                        if (value == this.originalUsername) {
                                            this.availabilityStatus = "This is your current username"
                                            this.statusColor = 0x8E8E93
                                            this.isUsernameValid = true
                                            return
                                        }

                                        this.availabilityStatus = "Checking availability..."
                                        this.statusColor = 0x8E8E93
                                        this.isUsernameValid = false
                                        this.scheduleAvailabilityCheck(this.checkVersion)
                                    })
                            }
                            .width(100.percent)
                            .height(56)
                            .padding(left: 16, right: 16)
                            .alignItems(VerticalAlign.Center)
                        }
                        .backgroundColor(0xFFFFFF)
                        .borderRadius(12)
                        .margin(left: 16, right: 16)

                        if (this.availabilityStatus.size > 0) {
                            Text(this.availabilityStatus)
                                .fontSize(13)
                                .fontColor(this.statusColor)
                                .margin(left: 16, top: 8)
                                .width(100.percent)
                        }

                        if (this.isChecking) {
                            Row {
                                LoadingProgress()
                                    .width(16)
                                    .height(16)
                                Text("Checking...")
                                    .fontSize(13)
                                    .fontColor(0x8E8E93)
                                    .margin(left: 8)
                            }
                            .margin(left: 16, top: 4)
                        }

                        Text("You can choose a username on Telegram. If you do, people will be able to find you by this username and contact you without needing your phone number.\n\nYou can use a-z, 0-9 and underscores. Minimum length is 5 characters.")
                            .fontSize(13)
                            .fontColor(0x8E8E93)
                            .margin(left: 16, right: 16, top: 24)
                            .width(100.percent)

                        if (this.username.size > 0) {
                            Text("t.me/${this.username}")
                                .fontSize(15)
                                .fontColor(0x007AFF)
                                .margin(left: 16, top: 16)
                                .width(100.percent)
                        }
                    }
                }
                .layoutWeight(1)
                .backgroundColor(0xF2F2F7)
            }
            .width(100.percent)
            .height(100.percent)
            .backgroundColor(0xF2F2F7)
        }
        .hideTitleBar(true)
    }
}
