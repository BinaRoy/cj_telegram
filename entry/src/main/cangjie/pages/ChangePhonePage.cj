package ohos_app_cangjie_entry.pages

import kit.ArkUI.*
import ohos.arkui.state_macro_manage.*
import kit.PerformanceAnalysisKit.Hilog
import ohos_app_cangjie_entry.core.mtproto.*
import ohos_app_cangjie_entry.core.storage.getAuthStorage

/**
 * 更改手机号页面 (Phase P6-10)
 *
 * 流程：
 * 1. 输入新手机号（含国家代码）
 * 2. account.sendChangePhoneCode → 获取 phone_code_hash
 * 3. 输入短信验证码
 * 4. account.changePhone → 完成更改
 * 5. 更新 AuthStorage
 */
@Component
public class ChangePhonePage {
    @Consume var pageStack: NavPathStack

    // Step 1: 输入新手机号
    @State var newPhone: String = ""
    @State var countryCode: String = "+1"

    // Step 2: 输入验证码
    @State var verificationCode: String = ""
    @State var phoneCodeHash: String = ""

    // 状态管理
    @State var currentStep: Int32 = 1  // 1 = 输入手机号, 2 = 输入验证码
    @State var isLoading: Bool = false
    @State var errorMessage: String = ""
    @State var successMessage: String = ""

    private func getFullPhoneNumber(): String {
        var code = this.countryCode
        if (code.size > 0 && code.toRuneArray()[0].toString() == "+") {
            let runes = code.toRuneArray()
            var result = ""
            var i: Int64 = 1
            while (i < runes.size) {
                result = result + runes[i].toString()
                i = i + 1
            }
            code = result
        }
        return "${code}${this.newPhone}"
    }

    private func sendChangePhoneCode(): Unit {
        let fullPhone = this.getFullPhoneNumber()
        if (fullPhone.size < 5) {
            this.errorMessage = "Please enter a valid phone number"
            return
        }
        this.isLoading = true
        this.errorMessage = ""

        spawn {
            var hash = ""
            var step: Int32 = 1
            var errMsg = ""
            var success = false
            try {
                let client = getMTProtoClient()
                let req = AccountSendChangePhoneCode()
                req.phoneNumber = fullPhone
                Hilog.info(0, "CjTelegram", "[ChangePhone] Sending code to ${fullPhone}...")

                let responseData = client.sendRequest(req.toBytes())
                if (responseData.size >= 4) {
                    let d = TLDeserializer(responseData)
                    let ctor = d.readUInt32()

                    // RPC Error
                    if (ctor == TLConstructors.RPC_ERROR || ctor == 0x2144ca19) {
                        let errCode = d.readInt32()
                        let errMsgRaw = d.readString()
                        Hilog.info(0, "CjTelegram", "[ChangePhone] RPC Error: ${errCode} ${errMsgRaw}")
                        if (errMsgRaw == "PHONE_NUMBER_INVALID") {
                            errMsg = "Invalid phone number"
                        } else if (errMsgRaw == "PHONE_NUMBER_OCCUPIED") {
                            errMsg = "This number is already in use by another account"
                        } else {
                            errMsg = "Error: ${errMsgRaw}"
                        }
                    } else if (ctor == 0x5e002502) {
                        let flags = d.readInt32()
                        let typeCtor = d.readUInt32()
                        skipSentCodeType(d, typeCtor)
                        hash = d.readString()
                        step = 2
                        success = true
                        Hilog.info(0, "CjTelegram", "[ChangePhone] Code sent, hash=${hash.size}ch")
                    } else {
                        Hilog.info(0, "CjTelegram", "[ChangePhone] Unknown response ctor: 0x${UInt32ToHexStr(ctor)}")
                        errMsg = "Unexpected server response"
                    }
                } else {
                    errMsg = "Empty response from server"
                }
            } catch (e: Exception) {
                errMsg = "Network error: ${e}"
                Hilog.info(0, "CjTelegram", "[ChangePhone] Exception: ${e}")
            }
            let finalHash = hash
            let finalStep = step
            let finalErrMsg = errMsg
            let finalSuccess = success
            launch {
                if (finalSuccess) {
                    this.phoneCodeHash = finalHash
                    this.currentStep = finalStep
                    this.errorMessage = ""
                } else {
                    this.errorMessage = finalErrMsg
                }
                this.isLoading = false
            }
        }
    }

    private func confirmChangePhone(): Unit {
        if (this.verificationCode.size < 3) {
            this.errorMessage = "Please enter the verification code"
            return
        }
        this.isLoading = true
        this.errorMessage = ""

        let fullPhone = this.getFullPhoneNumber()

        spawn {
            var errMsg = ""
            var successMsg = ""
            var needPop = false
            try {
                let client = getMTProtoClient()
                let req = AccountChangePhone()
                req.phoneNumber = fullPhone
                req.phoneCodeHash = this.phoneCodeHash
                req.phoneCode = this.verificationCode
                Hilog.info(0, "CjTelegram", "[ChangePhone] Confirming phone change...")

                let responseData = client.sendRequest(req.toBytes())
                if (responseData.size >= 4) {
                    let d = TLDeserializer(responseData)
                    let ctor = d.readUInt32()

                    if (ctor == TLConstructors.RPC_ERROR || ctor == 0x2144ca19) {
                        let errCode = d.readInt32()
                        let errMsgRaw = d.readString()
                        Hilog.info(0, "CjTelegram", "[ChangePhone] Confirm error: ${errCode} ${errMsgRaw}")
                        if (errMsgRaw == "PHONE_CODE_INVALID") {
                            errMsg = "Invalid verification code"
                        } else if (errMsgRaw == "PHONE_CODE_EXPIRED") {
                            errMsg = "Verification code expired, please request a new one"
                        } else {
                            errMsg = "Error: ${errMsgRaw}"
                        }
                    } else {
                        // Success — response is User object
                        let storage = getAuthStorage()
                        match (storage.getUserData()) {
                            case Some(userData) =>
                                userData.phone = fullPhone
                                storage.saveUserData(userData)
                            case None =>
                                Hilog.info(0, "CjTelegram", "[ChangePhone] No stored user data to update")
                        }
                        successMsg = "Phone number changed successfully!"
                        Hilog.info(0, "CjTelegram", "[ChangePhone] Phone changed to ${fullPhone}")
                        sleep(Duration.second * 2)
                        needPop = true
                    }
                } else {
                    errMsg = "Empty response from server"
                }
            } catch (e: Exception) {
                errMsg = "Network error: ${e}"
                Hilog.info(0, "CjTelegram", "[ChangePhone] Confirm exception: ${e}")
            }
            let finalErrMsg = errMsg
            let finalSuccessMsg = successMsg
            let finalNeedPop = needPop
            launch {
                this.isLoading = false
                if (finalErrMsg.size > 0) {
                    this.errorMessage = finalErrMsg
                } else {
                    this.errorMessage = ""
                    this.successMessage = finalSuccessMsg
                }
                if (finalNeedPop) {
                    this.pageStack.pop()
                }
            }
        }
    }

    public func build() {
        NavDestination() {
            Column {
                // 导航栏
                Row {
                    Text("← Back")
                        .fontSize(16)
                        .fontColor(0x317AFF)
                        .onClick({ evt =>
                            if (this.currentStep == 2) {
                                this.currentStep = 1
                                this.errorMessage = ""
                                this.verificationCode = ""
                            } else {
                                this.pageStack.pop()
                            }
                        })

                    Text("Change Number")
                        .fontSize(17)
                        .fontWeight(FontWeight.Medium)
                        .layoutWeight(1)
                        .textAlign(TextAlign.Center)

                    Row { }.width(60)
                }
                .width(100.percent)
                .height(56)
                .padding(left: 8, right: 8)
                .backgroundColor(0xFFFFFF)
                .alignItems(VerticalAlign.Center)

                Scroll {
                    Column {
                        if (this.currentStep == 1) {
                            // ===== Step 1: 输入新手机号 =====
                            Column {
                                Text("📱")
                                    .fontSize(64)
                                    .margin(top: 40)

                                Text("New Phone Number")
                                    .fontSize(22)
                                    .fontWeight(FontWeight.Bold)
                                    .margin(top: 20)

                                Text("Enter the new phone number for your Telegram account. A verification code will be sent to this number.")
                                    .fontSize(14)
                                    .fontColor(0x8E8E93)
                                    .textAlign(TextAlign.Center)
                                    .margin(top: 8, left: 32, right: 32, bottom: 32)

                                // 国家代码 + 手机号
                                Row {
                                    TextInput(placeholder: "+1", text: this.countryCode)
                                        .width(70)
                                        .height(48)
                                        .fontSize(17)
                                        .textAlign(TextAlign.Center)
                                        .backgroundColor(0xF2F2F7)
                                        .borderRadius(10)
                                        .onChange({ value: String =>
                                            this.countryCode = value
                                        })

                                    TextInput(placeholder: "Phone number", text: this.newPhone)
                                        .layoutWeight(1)
                                        .height(48)
                                        .fontSize(17)
                                        .backgroundColor(0xF2F2F7)
                                        .borderRadius(10)
                                        .margin(left: 8)
                                        .onChange({ value: String =>
                                            this.newPhone = value
                                            this.errorMessage = ""
                                        })
                                }
                                .width(100.percent)
                                .padding(left: 24, right: 24)

                                // 错误信息
                                if (this.errorMessage.size > 0) {
                                    Text(this.errorMessage)
                                        .fontSize(14)
                                        .fontColor(0xFF3B30)
                                        .margin(top: 16)
                                        .textAlign(TextAlign.Center)
                                        .padding(left: 24, right: 24)
                                }

                                // 发送验证码按钮
                                Button(if (this.isLoading) { "Sending..." } else { "Send Code" })
                                    .width(200)
                                    .height(48)
                                    .borderRadius(24)
                                    .backgroundColor(if (this.newPhone.size >= 5 && !this.isLoading) { 0x007AFF } else { 0xCCCCCC })
                                    .fontColor(0xFFFFFF)
                                    .fontSize(17)
                                    .fontWeight(FontWeight.Medium)
                                    .margin(top: 32)
                                    .enabled(this.newPhone.size >= 5 && !this.isLoading)
                                    .onClick({ evt =>
                                        this.sendChangePhoneCode()
                                    })
                            }
                            .width(100.percent)
                            .alignItems(HorizontalAlign.Center)
                        } else {
                            // ===== Step 2: 输入验证码 =====
                            Column {
                                Text("💬")
                                    .fontSize(64)
                                    .margin(top: 40)

                                Text("Verification Code")
                                    .fontSize(22)
                                    .fontWeight(FontWeight.Bold)
                                    .margin(top: 20)

                                Text("We've sent an SMS with a code to ${this.countryCode}${this.newPhone}")
                                    .fontSize(14)
                                    .fontColor(0x8E8E93)
                                    .textAlign(TextAlign.Center)
                                    .margin(top: 8, left: 32, right: 32, bottom: 32)

                                TextInput(placeholder: "Code", text: this.verificationCode)
                                    .width(200)
                                    .height(48)
                                    .fontSize(24)
                                    .textAlign(TextAlign.Center)
                                    .backgroundColor(0xF2F2F7)
                                    .borderRadius(10)
                                    .onChange({ value: String =>
                                        this.verificationCode = value
                                        this.errorMessage = ""
                                    })

                                // 错误信息
                                if (this.errorMessage.size > 0) {
                                    Text(this.errorMessage)
                                        .fontSize(14)
                                        .fontColor(0xFF3B30)
                                        .margin(top: 16)
                                        .textAlign(TextAlign.Center)
                                        .padding(left: 24, right: 24)
                                }

                                // 成功信息
                                if (this.successMessage.size > 0) {
                                    Text(this.successMessage)
                                        .fontSize(16)
                                        .fontColor(0x34C759)
                                        .fontWeight(FontWeight.Medium)
                                        .margin(top: 16)
                                }

                                // 确认按钮
                                Button(if (this.isLoading) { "Verifying..." } else { "Confirm" })
                                    .width(200)
                                    .height(48)
                                    .borderRadius(24)
                                    .backgroundColor(if (this.verificationCode.size >= 3 && !this.isLoading) { 0x007AFF } else { 0xCCCCCC })
                                    .fontColor(0xFFFFFF)
                                    .fontSize(17)
                                    .fontWeight(FontWeight.Medium)
                                    .margin(top: 32)
                                    .enabled(this.verificationCode.size >= 3 && !this.isLoading)
                                    .onClick({ evt =>
                                        this.confirmChangePhone()
                                    })

                                // 重新发送
                                Text("Didn't receive the code? Resend")
                                    .fontSize(14)
                                    .fontColor(0x317AFF)
                                    .margin(top: 24)
                                    .onClick({ evt =>
                                        this.currentStep = 1
                                        this.verificationCode = ""
                                        this.errorMessage = ""
                                    })
                            }
                            .width(100.percent)
                            .alignItems(HorizontalAlign.Center)
                        }
                    }
                    .width(100.percent)
                }
                .width(100.percent)
                .layoutWeight(1)
                .backgroundColor(0xFFFFFF)
            }
        }
        .hideTitleBar(true)
    }
}

/**
 * Skip auth_SentCodeType during deserialization
 */
func skipSentCodeType(d: TLDeserializer, ctor: UInt32): Unit {
    // auth.sentCodeTypeApp#3dbb5986 length:int
    if (ctor == 0x3dbb5986) {
        let _ = d.readInt32()
        return
    }
    // auth.sentCodeTypeSms#c000bba2 length:int
    if (ctor == 0xc000bba2) {
        let _ = d.readInt32()
        return
    }
    // auth.sentCodeTypeCall#5353e5a7 length:int
    if (ctor == 0x5353e5a7) {
        let _ = d.readInt32()
        return
    }
    // auth.sentCodeTypeFlashCall#ab03c6d9 pattern:string
    if (ctor == 0xab03c6d9) {
        let _ = d.readString()
        return
    }
    // Default: skip 4 bytes (length)
    let _ = d.readInt32()
}

func UInt32ToHexStr(value: UInt32): String {
    let hexArr = ["0", "1", "2", "3", "4", "5", "6", "7",
                  "8", "9", "a", "b", "c", "d", "e", "f"]
    var result = ""
    var v = value
    var i = 0
    while (i < 8) {
        let nibble = Int64((v >> UInt32(28)) & 0xF)
        result = result + hexArr[nibble]
        v = v << 4
        i = i + 1
    }
    return result
}
