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
import std.collection.ArrayList

/**
 * QR 码登录页面
 *
 * 显示 QR 码供另一设备扫描登录（auth.exportLoginToken）
 * - 自动刷新 token（expires_in 前）
 * - 轮询检测扫码成功
 * - 成功后导航到主页面
 */
@Component
public class QrLoginPage {
    @Prop var pageStack: NavPathStack
    @Consume var isLoggedIn: Bool

    @State var qrContent: String = ""
    @State var isLoading: Bool = true
    @State var errorMessage: String = ""

    private var refreshTimerId: Int64 = 0
    private var pollSpawnRunning: Bool = true

    public func aboutToAppear(): Unit {
        this.startQrFlow()
    }

    public func aboutToDisappear(): Unit {
        this.pollSpawnRunning = false
    }

    private func startQrFlow(): Unit {
        this.isLoading = true
        this.errorMessage = ""
        this.qrContent = ""
        this.pollSpawnRunning = true
        getAuthViewModel().ensureCallbackRegistered()
        spawn {
            this.doExportAndPoll()
        }
    }

    private func doExportAndPoll(): Unit {
        let authService = getRealAuthService()
        let exceptIds = ArrayList<Int64>()
        var resp = authService.exportLoginToken(exceptIds)

        while (this.pollSpawnRunning) {
            match (resp.kind) {
                case "token" =>
                    let content = "tg://login?token=" + Base64.encodeBase64Url(resp.token)
                    let expires = resp.expires
                    launch {
                        this.qrContent = content
                        this.isLoading = false
                        this.errorMessage = ""
                    }
                    if (expires > 10) {
                        sleep(Duration.second * Int64(expires - 10))
                        if (!this.pollSpawnRunning) { break }
                        resp = authService.exportLoginToken(exceptIds)
                    } else {
                        sleep(Duration.second * 2)
                        if (!this.pollSpawnRunning) { break }
                        resp = authService.exportLoginToken(exceptIds)
                    }
                case "migrateTo" =>
                    let _ = authService.importLoginToken(resp.token)
                    sleep(Duration.millisecond * 500)
                    if (!this.pollSpawnRunning) { break }
                    resp = authService.exportLoginToken(exceptIds)
                case "success" =>
                    match (resp.authorization) {
                        case Some(user) =>
                            authService.completeQrLogin(user)
                            launch {
                                this.isLoggedIn = true
                            }
                            return
                        case None => ()
                    }
                    sleep(Duration.second * 2)
                    if (!this.pollSpawnRunning) { break }
                    resp = authService.exportLoginToken(exceptIds)
                case _ =>
                    launch {
                        this.errorMessage = "无法获取登录二维码"
                        this.isLoading = false
                    }
                    return
            }
        }
    }

    func build() {
        NavDestination() {
            Column {
                Text("Log in by QR Code")
                    .fontSize(24)
                    .fontWeight(FontWeight.Bold)
                    .margin(top: 40, bottom: 16)

                Text("Open Telegram on your phone → Settings → Devices → Scan QR")
                    .fontSize(14)
                    .fontColor(0x666666)
                    .margin(bottom: 32)
                    .padding(left: 24, right: 24)
                    .textAlign(TextAlign.Center)

                if (this.isLoading) {
                    Column {
                        LoadingProgress()
                            .width(48)
                            .height(48)
                            .color(0x317AFF)
                        Text("Generating QR code...")
                            .fontSize(14)
                            .fontColor(0x999999)
                            .margin(top: 16)
                    }
                    .width(200)
                    .height(120)
                    .justifyContent(FlexAlign.Center)
                    .alignItems(HorizontalAlign.Center)
                    .margin(bottom: 24)
                } else if (this.qrContent.size > 0) {
                    Column {
                        QRCode(this.qrContent)
                            .width(200)
                            .height(200)
                    }
                    .margin(bottom: 24)
                }

                if (this.errorMessage.size > 0) {
                    Text(this.errorMessage)
                        .fontSize(14)
                        .fontColor(0xFF3B30)
                        .margin(bottom: 16)
                        .padding(left: 24, right: 24)
                }

                Button("Back")
                    .width(200)
                    .height(44)
                    .margin(top: 24)
                    .borderRadius(22)
                    .backgroundColor(0xF0F0F0)
                    .fontColor(0x333333)
                    .fontSize(15)
                    .onClick({ evt =>
                        this.pollSpawnRunning = false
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
