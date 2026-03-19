package ohos_app_cangjie_entry_test

import ohos.ui_test.*
import std.unittest.testmacro.Expect
import std.unittest.testmacro.Test
import std.unittest.testmacro.TestCase
import ohos_app_cangjie_entry_test.unittest_support.OpenHarmonyTestRunner

@Test
class ChatListE2EUT {
    prop driver: Driver {
        get() {
            OpenHarmonyTestRunner.driver
        }
    }

    @TestCase
    func openChatListTab(): Unit {
        let chatsTab = this.driver.waitForComponent(On().text("Chats"), 5000).getOrThrow()
        chatsTab.click()
        this.driver.delayMs(600)

        // Perform a real gesture on the chat list area.
        this.driver.swipe(540, 1800, 540, 1200)
        this.driver.delayMs(400)

        let _ = this.driver.waitForComponent(On().text("Edit"), 5000).getOrThrow()
        let editButton = this.driver.findComponent(On().text("Edit")).getOrThrow()
        @Expect(editButton.getText(), "Edit")
    }
}
