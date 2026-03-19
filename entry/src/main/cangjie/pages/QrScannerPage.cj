/*
 * Copyright (c) 2025 Huawei Device Co., Ltd.
 * Licensed under the Apache License, Version 2.0 (the "License");
 */
package ohos_app_cangjie_entry.pages

import kit.ArkUI.*
import ohos.arkui.state_macro_manage.*
import kit.PerformanceAnalysisKit.Hilog
import ohos_app_cangjie_entry.services.*
import ohos_app_cangjie_entry.core.mtproto.*
import ohos_app_cangjie_entry.viewmodels.*

/**
 * QR 码扫描页面
 *
 * 扫描 QR 码（登录转移、t.me 链接等）
 * - 暂用 TextInput 模拟扫描输入（相机 API 在仓颉中待集成）
 * - 解析 tg://login?token=xxx 进行登录转移
 */
@Component
public class QrScannerPage {
    @Prop var pageStack: NavPathStack
    @Consume var isLoggedIn: Bool

    @State var inputUrl: String = ""
    @State var statusMessage: String = ""
    @State var isProcessing: Bool = false

    private func parseAndHandleUrl(url: String): Unit {
        if (url.size == 0) {
            this.statusMessage = "请输入 URL"
            return
        }
        let lower = url.toAsciiLower()
        if (lower.startsWith("tg://login?token=")) {
            let parts = url.split("token=")
            let tokenPart = if (parts.size >= 2) { parts[1] } else { "" }
            if (tokenPart.size > 0) {
                this.isProcessing = true
                this.statusMessage = "正在登录..."
                spawn {
                    let tokenBytes = Base64.decodeBase64Url(tokenPart)
                    if (tokenBytes.size > 0) {
                        let authService = getRealAuthService()
                        authService.setCallback(AuthViewModelCallback(viewModel: getAuthViewModel()))
                        let resp = authService.importLoginToken(tokenBytes)
                        launch {
                            this.isProcessing = false
                            if (resp.kind == "success") {
                                match (resp.authorization) {
                                    case Some(user) =>
                                        authService.completeQrLogin(user)
                                        this.isLoggedIn = true
                                        this.statusMessage = "登录成功"
                                    case None =>
                                        this.statusMessage = "登录失败"
                                }
                            } else if (resp.kind == "migrateTo") {
                                let resp2 = authService.importLoginToken(resp.token)
                                if (resp2.kind == "success") {
                                    match (resp2.authorization) {
                                        case Some(user) =>
                                            authService.completeQrLogin(user)
                                            this.isLoggedIn = true
                                            this.statusMessage = "登录成功"
                                        case None =>
                                            this.statusMessage = "登录失败"
                                    }
                                } else {
                                    this.statusMessage = "登录失败，请重试"
                                }
                            } else {
                                this.statusMessage = "登录失败，请重试"
                            }
                        }
                    } else {
                        launch {
                            this.isProcessing = false
                            this.statusMessage = "Token 格式无效"
                        }
                    }
                }
            } else {
                this.statusMessage = "Token 为空"
            }
        } else if (lower.startsWith("https://t.me/") || lower.startsWith("http://t.me/")) {
            this.statusMessage = "t.me 链接: ${url}（暂不支持打开）"
        } else {
            this.statusMessage = "未知链接类型"
        }
    }

    func build() {
        NavDestination() {
            Column {
                Text("Scan QR Code")
                    .fontSize(24)
                    .fontWeight(FontWeight.Bold)
                    .margin(top: 40, bottom: 16)

                Text("输入或粘贴 URL（模拟扫描）")
                    .fontSize(14)
                    .fontColor(0x666666)
                    .margin(bottom: 24)

                TextInput(placeholder: "tg://login?token=... or https://t.me/...")
                    .width(100.percent)
                    .height(48)
                    .margin(left: 24, right: 24, bottom: 16)
                    .onChange({ value: String =>
                        this.inputUrl = value
                    })

                if (this.isProcessing) {
                    LoadingProgress()
                        .width(24)
                        .height(24)
                        .color(0x317AFF)
                        .margin(bottom: 16)
                }

                if (this.statusMessage.size > 0) {
                    Text(this.statusMessage)
                        .fontSize(14)
                        .fontColor(0x333333)
                        .margin(bottom: 16)
                        .padding(left: 24, right: 24)
                }

                Button("确认")
                    .width(200)
                    .height(44)
                    .margin(top: 16)
                    .borderRadius(22)
                    .backgroundColor(0x317AFF)
                    .fontColor(0xFFFFFF)
                    .fontSize(15)
                    .enabled(!this.isProcessing)
                    .onClick({ evt =>
                        this.parseAndHandleUrl(this.inputUrl)
                    })

                Button("Back")
                    .width(200)
                    .height(44)
                    .margin(top: 16)
                    .borderRadius(22)
                    .backgroundColor(0xF0F0F0)
                    .fontColor(0x333333)
                    .fontSize(15)
                    .onClick({ evt =>
                        this.pageStack.pop()
                    })
            }
            .width(100.percent)
            .height(100.percent)
            .backgroundColor(0xFFFFFF)
            .alignItems(HorizontalAlign.Center)
        }
        .hideTitleBar(true)
    }
}
