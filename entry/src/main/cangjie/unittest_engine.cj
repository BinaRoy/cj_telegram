package ohos_app_cangjie_entry

import std.fs.Path
import std.fs.Directory
import std.collection.filter
import std.fs.FileInfo
import std.collection.first
import std.fs.File
import std.collection.forEach
import std.convert.Parsable
import std.collection.any
import std.collection.HashMap
import std.collection.ArrayList
import std.unittest.*
import std.unittest.common.Configuration
import std.unittest.testmacro.*
import kit.AbilityKit.BundleManager
import kit.AbilityKit.BundleFlag
import kit.AbilityKit.Want
import kit.PerformanceAnalysisKit.Hilog
import kit.TestKit.AbilityDelegatorRegistry
import kit.TestKit.TestRunner
import ohos.ui_test
import ohos.ui_test.*
import std.env.setVariable

@Test
class SplashPageE2EUT {
    prop driver: Driver {
        get() {
            OpenHarmonyTestRunner.driver
        }
    }

    @TestCase
    func verifySplashPageLoads(): Unit {
        let telegramTitle = this.driver.waitForComponent(On().text("Telegram"), 8000).getOrThrow()
        @Expect(telegramTitle.getText(), "Telegram")

        let startBtn = this.driver.findComponent(On().text("Start Messaging")).getOrThrow()
        @Expect(startBtn.getText(), "Start Messaging")
    }

    @TestCase
    func verifyOnboardingSlides(): Unit {
        let fastText = this.driver.waitForComponent(On().text("Fast"), 5000).getOrThrow()
        @Expect(fastText.getText(), "Fast")

        this.driver.swipe(1050, 1000, 210, 1000)
        this.driver.delayMs(1000)

        let secureText = this.driver.waitForComponent(On().text("Secure"), 5000).getOrThrow()
        @Expect(secureText.getText(), "Secure")

        this.driver.swipe(1050, 1000, 210, 1000)
        this.driver.delayMs(1000)

        let freeText = this.driver.waitForComponent(On().text("Free"), 5000).getOrThrow()
        @Expect(freeText.getText(), "Free")
    }
}

@Test
class NotificationSettingsE2EUT {
    prop driver: Driver {
        get() {
            OpenHarmonyTestRunner.driver
        }
    }

    @TestCase
    func verifyNotificationMuteToggles(): Unit {
        let loginCheck = this.driver.waitForComponent(On().text("Start Messaging"), 3000)
        if (loginCheck.isSome()) {
            @Expect(false, true)
        }
        let settingsTab = this.driver.waitForComponent(On().text("Settings"), 5000).getOrThrow()
        settingsTab.click()
        this.driver.delayMs(500)
        let notifSounds = this.driver.waitForComponent(On().text("Notifications and Sounds"), 5000).getOrThrow()
        notifSounds.click()
        this.driver.delayMs(1000)
        let title = this.driver.waitForComponent(On().text("Notifications"), 8000).getOrThrow()
        @Expect(title.getText(), "Notifications")
        let privateChats = this.driver.waitForComponent(On().text("Private Chats"), 10000).getOrThrow()
        @Expect(privateChats.getText(), "Private Chats")
        let groupChats = this.driver.waitForComponent(On().text("Group Chats"), 5000).getOrThrow()
        @Expect(groupChats.getText(), "Group Chats")
        let channels = this.driver.waitForComponent(On().text("Channels"), 5000).getOrThrow()
        @Expect(channels.getText(), "Channels")
    }

    @TestCase
    func verifyPresentationDataSections(): Unit {
        let loginCheck = this.driver.waitForComponent(On().text("Start Messaging"), 3000)
        if (loginCheck.isSome()) {
            @Expect(false, true)
        }
        this.driver.pressBack()
        this.driver.delayMs(500)
        let notifSounds = this.driver.waitForComponent(On().text("Notifications and Sounds"), 5000).getOrThrow()
        notifSounds.click()
        this.driver.delayMs(1000)
        let privateChats = this.driver.waitForComponent(On().text("Private Chats"), 10000).getOrThrow()
        @Expect(privateChats.getText(), "Private Chats")
        this.driver.delayMs(500)
        let preview = this.driver.waitForComponent(On().text("PREVIEW"), 5000).getOrThrow()
        @Expect(preview.getText(), "PREVIEW")
        let msgNotif = this.driver.waitForComponent(On().text("MESSAGE NOTIFICATIONS"), 5000).getOrThrow()
        @Expect(msgNotif.getText(), "MESSAGE NOTIFICATIONS")
        let inApp = this.driver.waitForComponent(On().text("IN-APP NOTIFICATIONS"), 5000).getOrThrow()
        @Expect(inApp.getText(), "IN-APP NOTIFICATIONS")
        let badge = this.driver.waitForComponent(On().text("BADGE COUNTER"), 5000).getOrThrow()
        @Expect(badge.getText(), "BADGE COUNTER")
    }

    @TestCase
    func verifyNotificationSettingsDataLoads(): Unit {
        let loginCheck = this.driver.waitForComponent(On().text("Start Messaging"), 3000)
        if (loginCheck.isSome()) {
            @Expect(false, true)
        }
        this.driver.pressBack()
        this.driver.delayMs(500)
        let notifSounds = this.driver.waitForComponent(On().text("Notifications and Sounds"), 5000).getOrThrow()
        notifSounds.click()
        this.driver.delayMs(1000)
        let title = this.driver.waitForComponent(On().text("Notifications"), 8000).getOrThrow()
        @Expect(title.getText(), "Notifications")
        let privateChats = this.driver.waitForComponent(On().text("Private Chats"), 10000).getOrThrow()
        @Expect(privateChats.getText(), "Private Chats")
        this.driver.swipe(630, 2000, 630, 800)
        this.driver.delayMs(500)
        let resetBtn = this.driver.waitForComponent(On().text("Reset All Notifications"), 8000).getOrThrow()
        @Expect(resetBtn.getText(), "Reset All Notifications")
    }
}

@Test
class ContactListE2EUT {
    prop driver: Driver {
        get() {
            OpenHarmonyTestRunner.driver
        }
    }

    @TestCase
    func verifyContactListPageLoads(): Unit {
        let loginCheck = this.driver.waitForComponent(On().text("Start Messaging"), 3000)
        if (loginCheck.isSome()) {
            @Expect(false, true)
        }
        let title = this.driver.waitForComponent(On().text("Contacts"), 8000).getOrThrow()
        @Expect(title.getText(), "Contacts")
        let sortBtn = this.driver.findComponent(On().text("Sort")).getOrThrow()
        @Expect(sortBtn.getText(), "Sort")
        let addBtn = this.driver.findComponent(On().text("+")).getOrThrow()
        @Expect(addBtn.getText(), "+")
        let inviteFriends = this.driver.waitForComponent(On().text("Invite Friends"), 5000).getOrThrow()
        @Expect(inviteFriends.getText(), "Invite Friends")
    }

    @TestCase
    func verifySortSheetAppears(): Unit {
        let loginCheck = this.driver.waitForComponent(On().text("Start Messaging"), 3000)
        if (loginCheck.isSome()) {
            @Expect(false, true)
        }
        let _ = this.driver.waitForComponent(On().text("Contacts"), 8000).getOrThrow()
        let sortBtn = this.driver.findComponent(On().text("Sort")).getOrThrow()
        sortBtn.click()
        this.driver.delayMs(1000)
        let sortTitle = this.driver.waitForComponent(On().text("Sort Contacts By"), 5000).getOrThrow()
        @Expect(sortTitle.getText(), "Sort Contacts By")
        let nameOpt = this.driver.findComponent(On().text("Name")).getOrThrow()
        @Expect(nameOpt.getText(), "Name")
        let lastSeenOpt = this.driver.findComponent(On().text("Last Seen")).getOrThrow()
        @Expect(lastSeenOpt.getText(), "Last Seen")
        nameOpt.click()
        this.driver.delayMs(500)
    }

    @TestCase
    func verifyAddButtonNavigatesToAddContactPage(): Unit {
        let loginCheck = this.driver.waitForComponent(On().text("Start Messaging"), 3000)
        if (loginCheck.isSome()) {
            @Expect(false, true)
        }
        let _ = this.driver.waitForComponent(On().text("Contacts"), 8000).getOrThrow()
        let addBtn = this.driver.findComponent(On().text("+")).getOrThrow()
        addBtn.click()
        this.driver.delayMs(1000)
        let phoneLabel = this.driver.waitForComponent(On().text("Phone Number"), 5000).getOrThrow()
        @Expect(phoneLabel.getText(), "Phone Number")
        this.driver.pressBack()
        this.driver.delayMs(500)
    }
}

@Test
class SettingsE2EUT {
    prop driver: Driver {
        get() {
            OpenHarmonyTestRunner.driver
        }
    }

    @TestCase
    func verifySettingsPageLoads(): Unit {
        let loginCheck = this.driver.waitForComponent(On().text("Start Messaging"), 3000)
        if (loginCheck.isSome()) {
            @Expect(false, true)
        }
        let onNotifPage = this.driver.findComponent(On().text("Notifications"))
        if (onNotifPage.isSome()) {
            this.driver.pressBack()
            this.driver.delayMs(1500)
        }
        let settingsTab = this.driver.waitForComponent(On().text("Settings"), 5000).getOrThrow()
        settingsTab.click()
        this.driver.delayMs(1500)
        this.driver.swipe(630, 2000, 630, 800)
        this.driver.delayMs(800)
        let notifSounds = this.driver.waitForComponent(On().text("Notifications and Sounds"), 10000).getOrThrow()
        @Expect(notifSounds.getText(), "Notifications and Sounds")
        let privacy = this.driver.findComponent(On().text("Privacy and Security")).getOrThrow()
        @Expect(privacy.getText(), "Privacy and Security")
        this.driver.swipe(630, 2000, 630, 800)
        this.driver.delayMs(500)
        let lang = this.driver.waitForComponent(On().text("Language"), 5000).getOrThrow()
        @Expect(lang.getText(), "Language")
    }

    @TestCase
    func verifyPrivacySettingsNavigation(): Unit {
        let loginCheck = this.driver.waitForComponent(On().text("Start Messaging"), 3000)
        if (loginCheck.isSome()) {
            @Expect(false, true)
        }
        let onNotifPage = this.driver.findComponent(On().text("Notifications"))
        if (onNotifPage.isSome()) {
            this.driver.pressBack()
            this.driver.delayMs(1500)
        }
        let onDebugPage = this.driver.findComponent(On().text("CONNECTION"))
        if (onDebugPage.isSome()) {
            this.driver.pressBack()
            this.driver.delayMs(1500)
        }
        let _ = this.driver.waitForComponent(On().text("Settings"), 5000).getOrThrow()
        let settingsTab = this.driver.findComponent(On().text("Settings")).getOrThrow()
        settingsTab.click()
        this.driver.delayMs(1500)
        var privacyRow = this.driver.findComponent(On().text("Privacy and Security"))
        var swipeCount: Int32 = 0
        while (privacyRow.isNone() && swipeCount < 8) {
            if (swipeCount % 2 == 0) {
                this.driver.swipe(630, 800, 630, 2000)
            } else {
                this.driver.swipe(630, 2000, 630, 800)
            }
            this.driver.delayMs(600)
            privacyRow = this.driver.findComponent(On().text("Privacy and Security"))
            swipeCount += 1
        }
        let row = privacyRow.getOrThrow()
        row.click()
        this.driver.delayMs(1000)
        let title = this.driver.waitForComponent(On().text("Privacy and Security"), 8000).getOrThrow()
        @Expect(title.getText(), "Privacy and Security")
        this.driver.pressBack()
        this.driver.delayMs(500)
    }

    @TestCase
    func verifyLanguageSettingsNavigation(): Unit {
        let loginCheck = this.driver.waitForComponent(On().text("Start Messaging"), 3000)
        if (loginCheck.isSome()) {
            @Expect(false, true)
        }
        let onNotifPage = this.driver.findComponent(On().text("Notifications"))
        if (onNotifPage.isSome()) {
            this.driver.pressBack()
            this.driver.delayMs(1500)
        }
        let _ = this.driver.waitForComponent(On().text("Settings"), 5000).getOrThrow()
        let settingsTab = this.driver.findComponent(On().text("Settings")).getOrThrow()
        settingsTab.click()
        this.driver.delayMs(1500)
        this.driver.swipe(630, 2000, 630, 800)
        this.driver.delayMs(800)
        this.driver.swipe(630, 2000, 630, 800)
        this.driver.delayMs(800)
        let langRow = this.driver.waitForComponent(On().text("Language"), 8000).getOrThrow()
        langRow.click()
        this.driver.delayMs(1000)
        let title = this.driver.waitForComponent(On().text("Language"), 8000).getOrThrow()
        @Expect(title.getText(), "Language")
        this.driver.pressBack()
        this.driver.delayMs(500)
    }

    @TestCase
    func verifyDebugSettingsNavigation(): Unit {
        let loginCheck = this.driver.waitForComponent(On().text("Start Messaging"), 3000)
        if (loginCheck.isSome()) {
            @Expect(false, true)
        }
        let onNotifPage = this.driver.findComponent(On().text("Notifications"))
        if (onNotifPage.isSome()) {
            this.driver.pressBack()
            this.driver.delayMs(1500)
        }
        let _ = this.driver.waitForComponent(On().text("Settings"), 5000).getOrThrow()
        let settingsTab = this.driver.findComponent(On().text("Settings")).getOrThrow()
        settingsTab.click()
        this.driver.delayMs(1500)
        this.driver.swipe(630, 2000, 630, 800)
        this.driver.delayMs(800)
        this.driver.swipe(630, 2000, 630, 800)
        this.driver.delayMs(800)
        this.driver.swipe(630, 2000, 630, 800)
        this.driver.delayMs(800)
        let debugRow = this.driver.waitForComponent(On().text("Debug Settings"), 8000).getOrThrow()
        debugRow.click()
        this.driver.delayMs(1000)
        let title = this.driver.waitForComponent(On().text("Debug Settings"), 8000).getOrThrow()
        @Expect(title.getText(), "Debug Settings")
        this.driver.pressBack()
        this.driver.delayMs(500)
    }

    @TestCase
    func verifyNotificationsSettingsNavigation(): Unit {
        let loginCheck = this.driver.waitForComponent(On().text("Start Messaging"), 3000)
        if (loginCheck.isSome()) {
            @Expect(false, true)
        }
        let onNotifPage = this.driver.findComponent(On().text("Notifications"))
        if (onNotifPage.isSome()) {
            this.driver.pressBack()
            this.driver.delayMs(1500)
        }
        let onDebugPage = this.driver.findComponent(On().text("CONNECTION"))
        if (onDebugPage.isSome()) {
            this.driver.pressBack()
            this.driver.delayMs(1500)
        }
        let onPrivacyPage = this.driver.findComponent(On().text("PRIVACY"))
        if (onPrivacyPage.isSome()) {
            this.driver.pressBack()
            this.driver.delayMs(1500)
        }
        let _ = this.driver.waitForComponent(On().text("Settings"), 5000).getOrThrow()
        let settingsTab = this.driver.findComponent(On().text("Settings")).getOrThrow()
        settingsTab.click()
        this.driver.delayMs(1500)
        var notifRow = this.driver.findComponent(On().text("Notifications and Sounds"))
        var notifSwipeCount: Int32 = 0
        while (notifRow.isNone() && notifSwipeCount < 8) {
            if (notifSwipeCount % 2 == 0) {
                this.driver.swipe(630, 800, 630, 2000)
            } else {
                this.driver.swipe(630, 2000, 630, 800)
            }
            this.driver.delayMs(600)
            notifRow = this.driver.findComponent(On().text("Notifications and Sounds"))
            notifSwipeCount += 1
        }
        let notifElem = notifRow.getOrThrow()
        notifElem.click()
        this.driver.delayMs(1000)
        let title = this.driver.waitForComponent(On().text("Notifications"), 8000).getOrThrow()
        @Expect(title.getText(), "Notifications")
        this.driver.pressBack()
        this.driver.delayMs(500)
    }
}

@Test
class CallHistoryE2EUT {
    prop driver: Driver {
        get() {
            OpenHarmonyTestRunner.driver
        }
    }

    @TestCase
    func verifyCallHistoryPageLoads(): Unit {
        let loginCheck = this.driver.waitForComponent(On().text("Start Messaging"), 3000)
        if (loginCheck.isSome()) {
            @Expect(false, true)
        }
        let _ = this.driver.waitForComponent(On().text("Contacts"), 8000).getOrThrow()
        let callsTab = this.driver.findComponent(On().text("Calls")).getOrThrow()
        callsTab.click()
        this.driver.delayMs(1000)
        let title = this.driver.waitForComponent(On().text("Calls"), 8000).getOrThrow()
        @Expect(title.getText(), "Calls")
        let allBtn = this.driver.findComponent(On().text("All")).getOrThrow()
        @Expect(allBtn.getText(), "All")
        let missedBtn = this.driver.findComponent(On().text("Missed")).getOrThrow()
        @Expect(missedBtn.getText(), "Missed")
    }

    @TestCase
    func verifyAllMissedFilterToggle(): Unit {
        let loginCheck = this.driver.waitForComponent(On().text("Start Messaging"), 3000)
        if (loginCheck.isSome()) {
            @Expect(false, true)
        }
        let _ = this.driver.waitForComponent(On().text("Contacts"), 8000).getOrThrow()
        let callsTab = this.driver.findComponent(On().text("Calls")).getOrThrow()
        callsTab.click()
        this.driver.delayMs(1500)
        let allTab = this.driver.waitForComponent(On().text("All"), 5000).getOrThrow()
        @Expect(allTab.getText(), "All")
        let missedTab = this.driver.findComponent(On().text("Missed")).getOrThrow()
        missedTab.click()
        this.driver.delayMs(1000)
        let missedAfter = this.driver.waitForComponent(On().text("Missed"), 5000).getOrThrow()
        @Expect(missedAfter.getText(), "Missed")
        let allBack = this.driver.findComponent(On().text("All")).getOrThrow()
        allBack.click()
        this.driver.delayMs(500)
        let allFinal = this.driver.waitForComponent(On().text("All"), 5000).getOrThrow()
        @Expect(allFinal.getText(), "All")
    }

    @TestCase
    func verifyCallHistoryEmptyOrListState(): Unit {
        let loginCheck = this.driver.waitForComponent(On().text("Start Messaging"), 3000)
        if (loginCheck.isSome()) {
            @Expect(false, true)
        }
        let _ = this.driver.waitForComponent(On().text("Contacts"), 8000).getOrThrow()
        let callsTab = this.driver.findComponent(On().text("Calls")).getOrThrow()
        callsTab.click()
        this.driver.delayMs(3000)
        let title = this.driver.waitForComponent(On().text("Calls"), 8000).getOrThrow()
        @Expect(title.getText(), "Calls")
        this.driver.delayMs(500)
    }
}

@Test
class ChatListE2EUT {
    prop driver: Driver {
        get() {
            OpenHarmonyTestRunner.driver
        }
    }

    @TestCase
    func verifyChatListPageLoads(): Unit {
        let loginCheck = this.driver.waitForComponent(On().text("Start Messaging"), 3000)
        if (loginCheck.isSome()) {
            @Expect(false, true)
        }
        let chatsTab = this.driver.findComponent(On().text("Chats")).getOrThrow()
        chatsTab.click()
        this.driver.delayMs(1000)
        let editBtn = this.driver.waitForComponent(On().text("Edit"), 8000).getOrThrow()
        @Expect(editBtn.getText(), "Edit")
        let chatsTitle = this.driver.findComponent(On().text("Chats")).getOrThrow()
        @Expect(chatsTitle.getText(), "Chats")
        let allTab = this.driver.waitForComponent(On().text("All"), 5000).getOrThrow()
        @Expect(allTab.getText(), "All")
        let archiveTab = this.driver.waitForComponent(On().text("Archive"), 5000).getOrThrow()
        @Expect(archiveTab.getText(), "Archive")
    }

    @TestCase
    func verifyAllArchiveFolderSwitch(): Unit {
        let loginCheck = this.driver.waitForComponent(On().text("Start Messaging"), 3000)
        if (loginCheck.isSome()) {
            @Expect(false, true)
        }
        let _ = this.driver.waitForComponent(On().text("Chats"), 5000).getOrThrow()
        let chatsTab = this.driver.findComponent(On().text("Chats")).getOrThrow()
        chatsTab.click()
        this.driver.delayMs(1000)
        let allTab = this.driver.waitForComponent(On().text("All"), 5000).getOrThrow()
        allTab.click()
        this.driver.delayMs(500)
        let archiveTab = this.driver.waitForComponent(On().text("Archive"), 5000).getOrThrow()
        archiveTab.click()
        this.driver.delayMs(500)
        let allBack = this.driver.waitForComponent(On().text("All"), 5000).getOrThrow()
        @Expect(allBack.getText(), "All")
    }

    @TestCase
    func verifySearchToggleShowsSearchBox(): Unit {
        let loginCheck = this.driver.waitForComponent(On().text("Start Messaging"), 3000)
        if (loginCheck.isSome()) {
            @Expect(false, true)
        }
        let _ = this.driver.waitForComponent(On().text("Chats"), 5000).getOrThrow()
        let chatsTab = this.driver.findComponent(On().text("Chats")).getOrThrow()
        chatsTab.click()
        this.driver.delayMs(1000)
        let searchBtn = this.driver.waitForComponent(On().text("🔍"), 5000).getOrThrow()
        searchBtn.click()
        this.driver.delayMs(1000)
        let cancelBtn = this.driver.waitForComponent(On().text("取消"), 5000).getOrThrow()
        @Expect(cancelBtn.getText(), "取消")
        cancelBtn.click()
        this.driver.delayMs(500)
    }

    @TestCase
    func verifyEditNavigatesToChatFolders(): Unit {
        let loginCheck = this.driver.waitForComponent(On().text("Start Messaging"), 3000)
        if (loginCheck.isSome()) {
            @Expect(false, true)
        }
        let _ = this.driver.waitForComponent(On().text("Chats"), 5000).getOrThrow()
        let chatsTab = this.driver.findComponent(On().text("Chats")).getOrThrow()
        chatsTab.click()
        this.driver.delayMs(1000)
        let editBtn = this.driver.waitForComponent(On().text("Edit"), 8000).getOrThrow()
        editBtn.click()
        this.driver.delayMs(1500)
        let title = this.driver.waitForComponent(On().text("聊天文件夹"), 8000).getOrThrow()
        @Expect(title.getText(), "聊天文件夹")
        this.driver.pressBack()
        this.driver.delayMs(500)
    }

    @TestCase
    func verifyEmptyOrListState(): Unit {
        let loginCheck = this.driver.waitForComponent(On().text("Start Messaging"), 3000)
        if (loginCheck.isSome()) {
            @Expect(false, true)
        }
        let _ = this.driver.waitForComponent(On().text("Chats"), 5000).getOrThrow()
        let chatsTab = this.driver.findComponent(On().text("Chats")).getOrThrow()
        chatsTab.click()
        this.driver.delayMs(3000)
        let editBtn = this.driver.waitForComponent(On().text("Edit"), 8000).getOrThrow()
        @Expect(editBtn.getText(), "Edit")
    }
}

class OpenHarmonyTestRunner <: TestRunner {
    private static var _driver: ?ui_test.Driver = None
    public static prop driver: ui_test.Driver {
        get() {
            match (OpenHarmonyTestRunner._driver) {
                case None =>
                    let newDriver = ui_test.Driver.create()
                    OpenHarmonyTestRunner._driver = newDriver
                    newDriver
                case Some(driver) => driver
            }
        }
    }
    static let testSuiteMap = HashMap<String, TestSuite>()
    static let testClassInstanceGenerators = ArrayList<() -> TestClass>()
    private static func getDetailedInfoOf(e: Exception): String {
        let sb = StringBuilder("exception: ${e.toString()}\n")
        e.getStackTrace() |>
            forEach {
            s => sb.append("         at ${s.declaringClass}.${s.methodName}(${s.fileName}:${s.lineNumber})\n")
        }
        sb.toString()
    }

    private func executeTestClass(testClassName: String): Unit {
        let abilityDelegator = AbilityDelegatorRegistry.getAbilityDelegator()
        Hilog.info(0, "Cangjie-Test", "EXECUTE_CLASS_START: \"${testClassName}\"")
        abilityDelegator.print("EXECUTE_CLASS_START: \"${testClassName}\"")
        let testSuite = match (OpenHarmonyTestRunner
            .testSuiteMap
            .get(testClassName)) {
            case None =>
                Hilog.info(0, "Cangjie-Test", "TestSuite not found: ${testClassName}")
                return
            case Some(ts) => ts
        }

        testSuite
            .runTests()
            .reportTo(XmlReporter(Path("/data/storage/el1/base")))

        let testReportXmlFileName = "test-default.${testClassName}.xml"
        match (Directory.readFrom("/data/storage/el1/base/tests") |>
            filter {fileInfo => fileInfo.name == testReportXmlFileName} |> first) {
            case None => Hilog.info(0, "Cangjie-Test", "${testReportXmlFileName} not found.")
            case Some(testReportXmlFileInfo) =>
                let testReportXmlFilePath = testReportXmlFileInfo.path
                let testReportXmlFileContent = File.readFrom(testReportXmlFilePath)
                let xmlReport = String.fromUtf8(testReportXmlFileContent)
                Hilog.info(0, "Cangjie-Test", "XML_REPORT_CONTENT_LENGTH: ${xmlReport.size}")
                Hilog.info(0, "Cangjie-Test", xmlReport)
                abilityDelegator.print("XML_REPORT_CONTENT_LENGTH: ${xmlReport.size}")
                abilityDelegator.print(xmlReport)
                Hilog.info(0, "Cangjie-Test", "EXECUTE_CLASS_END: \"${testClassName}\"")
                abilityDelegator.print("EXECUTE_CLASS_END: \"${testClassName}\"")
                reportTestReport("test-default.${testClassName}.xml")
        }
    }
    private func executeAllTestClasses(): Unit {
        for (testClassName in OpenHarmonyTestRunner
                .testSuiteMap
                .keys()) {
            executeTestClass(testClassName)
        }
    }
    private func executeTestCase(testClassName: String, testCaseName: String): Unit {
        let abilityDelegator = AbilityDelegatorRegistry.getAbilityDelegator()
        abilityDelegator.print("EXECUTE_CLASS_START: \"${testClassName}\"")
        Hilog.info(0, "Cangjie-Test", "EXECUTE_METHOD_START: \"${testClassName}#${testCaseName}\"")
        let testSuite = match (OpenHarmonyTestRunner
            .testSuiteMap
            .get(testClassName)) {
            case None => return
            case Some(ts) => ts
        }
        let configuration = Configuration()
        configuration.setByName("filter", "${testClassName}.${testCaseName}")
        testSuite
            .runTests(configuration)
            .reportTo(XmlReporter(Path("/data/storage/el1/base")))

        let testReportXmlFileName = "test-default.${testClassName}.xml"
        match (Directory.readFrom("/data/storage/el1/base/tests") |>
            filter {fileInfo => fileInfo.name == testReportXmlFileName} |> first) {
            case None => Hilog.info(0, "Cangjie-Test", "${testReportXmlFileName} not found.")
            case Some(testReportXmlFileInfo) =>
                let testReportXmlFilePath = testReportXmlFileInfo.path
                let testReportXmlFileContent = File.readFrom(testReportXmlFilePath)
                let xmlReport = String.fromUtf8(testReportXmlFileContent)
                Hilog.info(0, "Cangjie-Test", "XML_REPORT_CONTENT_LENGTH: ${xmlReport.size}")
                Hilog.info(0, "Cangjie-Test", xmlReport)
                abilityDelegator.print("XML_REPORT_CONTENT_LENGTH: ${xmlReport.size}")
                abilityDelegator.print(xmlReport)
                Hilog.info(0, "Cangjie-Test", "EXECUTE_METHOD_END: \"${testClassName}#${testCaseName}\"")
                abilityDelegator.print("EXECUTE_CLASS_END: \"${testClassName}\"")
                reportTestReport("test-default.${testClassName}.xml")
        }
    }
    private func reportTestReport(testReportName: String): Unit {
        let abilityDelegator = AbilityDelegatorRegistry.getAbilityDelegator()
        let abilityDelegatorArguments = AbilityDelegatorRegistry.getArguments()
        let bundleName = abilityDelegatorArguments.bundleName
        abilityDelegator.print("REPORT_TEST_RESULT: /data/app/el1/100/base/${bundleName}/tests/${testReportName}")
    }
    public override func onPrepare(): Unit {
        OpenHarmonyTestRunner.testClassInstanceGenerators.add({ => SplashPageE2EUT() })
        OpenHarmonyTestRunner.testClassInstanceGenerators.add({ => NotificationSettingsE2EUT() })
        OpenHarmonyTestRunner.testClassInstanceGenerators.add({ => ContactListE2EUT() })
        OpenHarmonyTestRunner.testClassInstanceGenerators.add({ => ChatListE2EUT() })
        OpenHarmonyTestRunner.testClassInstanceGenerators.add({ => CallHistoryE2EUT() })
        OpenHarmonyTestRunner.testClassInstanceGenerators.add({ => SettingsE2EUT() })

        Hilog.info(0, "Cangjie-Test", "OpenHarmonyTestRunner onPrepare, generators count = ${OpenHarmonyTestRunner.testClassInstanceGenerators.size}")
        for (testClassInstanceGenerator in OpenHarmonyTestRunner.testClassInstanceGenerators) {
            let testClassInstance = try {
                testClassInstanceGenerator()
            } catch (e: Exception) {
                Hilog.info(0, "Cangjie-Test", "exception during testsuite generation: ${e.toString()}")
                continue
            }
            let testSuite = testClassInstance.asTestSuite()
            let testSuiteName = testSuite.name
            Hilog.info(0, "Cangjie-Test", "Registering TestSuite ${testSuiteName}")
            OpenHarmonyTestRunner
                .testSuiteMap
                .add(testSuiteName, testSuite)
        }
    }
    public override func onRun(): Unit {
        Hilog.info(0, "Cangjie-Test", "OpenHarmonyTestRunner onRun")
        let abilityDelegatorArguments = AbilityDelegatorRegistry.getArguments()
        let abilityDelegator = AbilityDelegatorRegistry.getAbilityDelegator()
        Hilog.info(0, "Cangjie-Test", "bundleName = ${abilityDelegatorArguments.bundleName}")
        Hilog.info(0, "Cangjie-Test", "Started running tests.")
        abilityDelegator.print("OpenHarmonyTestRunner onRun")
        let parameters = abilityDelegatorArguments.parameters
        let bundleName = abilityDelegatorArguments.bundleName
        let bundleInfo = BundleManager.getBundleInfoForSelf(
            BundleFlag.GET_BUNDLE_INFO_WITH_HAP_MODULE | BundleFlag.GET_BUNDLE_INFO_WITH_APPLICATION)
        let moduleName = match (parameters.get("-m")) {
            case None =>
                abilityDelegator.finishTest("Module name was not specified.", -1)
                return
            case Some(moduleName) =>
                if (bundleInfo.hapModulesInfo |> any {hapModuleInfo => hapModuleInfo.name == moduleName}) {
                    moduleName
                } else {
                    abilityDelegator.finishTest(
                        "No module with name \"${moduleName}\" was found in bundle ${bundleName}.", -1)
                    return
                }
        }
        let abilityName = match (bundleInfo.hapModulesInfo |> filter {hapModuleInfo => hapModuleInfo.name == moduleName} |>
            first) {
            case None =>
                abilityDelegator.finishTest("No module with name \"${moduleName}\" was found in bundle ${bundleName}.",
                    -1)
                return
            case Some(hapModuleInfo) =>
                let mainElementName = hapModuleInfo.mainElementName
                Hilog.info(0, "Cangjie-Test", "mainElementName = ${mainElementName}")
                mainElementName
        }
        let want = Want(bundleName: bundleName, moduleName: moduleName, abilityName: abilityName)
        abilityDelegator.startAbility(want)
        spawn {
            try {
                match (parameters.get("-s class")) {
                    case None => executeAllTestClasses()
                    case Some(text) => text.split(",", removeEmpty: true) |>
                        forEach {
                        t: String =>
                        let pair = t.split("#", removeEmpty: true)
                        let testClassName = match (pair.get(0)) {
                            case None => return
                            case Some(text) => text.trimAscii()
                        }
                        match (pair.get(1)) {
                            case None => executeTestClass(testClassName)
                            case Some(testCaseName) => executeTestCase(testClassName, testCaseName)
                        }
                    }
                }
            } catch (e: Exception) {
                Hilog.info(0, "Cangjie-Test", "an exception occurred: ${e.toString()}")
            }
            abilityDelegator.finishTest("Test finished.", 0)
        }
    }
}

let _ = TestRunner.registerCreator("OpenHarmonyTestRunner") {OpenHarmonyTestRunner()}
