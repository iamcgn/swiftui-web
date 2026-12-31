// UserNotifications (decision 0021, pf-usernotifications) against a fake host, in the order
// the Countries app's UserPermissionsInteractor and PushNotificationsHandler use it: the
// settings' status, requestAuthorization(options:), a local request delivered through the
// delegate's willPresent, the click back as didReceive with the request's userInfo. Without a
// host: never authorised, nothing shown.
import Testing
import UserNotifications
import WebFoundation

#if !os(WASI)
@Suite(.serialized) struct UserNotificationsTests {
    final class Handler: NSObject, UNUserNotificationCenterDelegate {
        var presented: [String] = []
        var opened: [[AnyHashable: Any]] = []
        var presentWith: UNNotificationPresentationOptions = [.list, .banner, .sound]
        func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification, withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
            presented.append(notification.request.identifier)
            completionHandler(presentWith)
        }
        func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse, withCompletionHandler completionHandler: @escaping () -> Void) {
            opened.append(response.notification.request.content.userInfo)
            completionHandler()
        }
    }

    /// Delivery is a main-actor task after `add` returns: waits, bounded, until `condition`
    /// holds (a yield per turn, up to a second); the assertion after it decides.
    private func settled(_ condition: @escaping @MainActor () -> Bool) async {
        for _ in 0..<1000 { if await MainActor.run(body: condition) { return }; await Task.yield(); try? await Task.sleep(nanoseconds: 1_000_000) }
    }

    private func withoutHost() {
        _UserNotificationsHost.permission = nil
        _UserNotificationsHost.requestPermission = nil
        _UserNotificationsHost.show = nil
        _UserNotificationsHost.setBadge = nil
        _UserNotificationsHost.showBadge(0)
        UNUserNotificationCenter._resetWithoutHost()
        UNUserNotificationCenter.current().removeAllPendingNotificationRequests()
        UNUserNotificationCenter.current().removeAllDeliveredNotifications()
        UNUserNotificationCenter.current().delegate = nil
    }

    @Test func requestsAndResponsesAreEqualByIdentity() {
        let content = UNMutableNotificationContent()
        let first = UNNotificationRequest(identifier: "same", content: content, trigger: nil)
        let second = UNNotificationRequest(identifier: "same", content: content, trigger: nil)
        #expect(first == first)
        #expect(first != second)
        #expect(Set([first, second, first]).count == 2)
        // An app's state keeps the responses it has yet to handle in a set (Harbour).
        let pending: Set<UNNotificationResponse> = []
        #expect(pending.isEmpty)
    }

    @Test func badgeCountAnswersBothForms() async throws {
        withoutHost()
        let center = UNUserNotificationCenter.current()
        // Without the Badging API the count is kept and the setting is not supported.
        #expect(await center.notificationSettings().badgeSetting == .notSupported)
        nonisolated(unsafe) var told: [Bool] = []
        center.setBadgeCount(3) { error in told.append(error == nil) }
        #expect(_UserNotificationsHost.badgeCount == 3)
        // With it, each count reaches the host, 0 clears it, and it never goes below 0.
        nonisolated(unsafe) var shown: [Int] = []
        _UserNotificationsHost.setBadge = { shown.append($0) }
        center.setBadgeCount(0, withCompletionHandler: nil)
        try await center.setBadgeCount(1)
        try await center.setBadgeCount(-4)
        #expect(told == [true] && shown == [0, 1, 0] && _UserNotificationsHost.badgeCount == 0)
        #expect(await center.notificationSettings().badgeSetting == .disabled)
        withoutHost()
    }

    /// A delivered request with a badge sets the app's badge: always in the background, and in
    /// the foreground when the delegate presents it with `.badge`, which alone shows no banner.
    @MainActor
    @Test func aDeliveredBadgeSetsTheAppsBadge() async throws {
        withoutHost()
        nonisolated(unsafe) var shown: [String] = []
        nonisolated(unsafe) var badges: [Int] = []
        _UserNotificationsHost.permission = { .authorized }
        _UserNotificationsHost.show = { _, _, id, _ in shown.append(id) }
        _UserNotificationsHost.setBadge = { badges.append($0) }
        let center = UNUserNotificationCenter.current()
        #expect(await center.notificationSettings().badgeSetting == .enabled)
        let content = UNMutableNotificationContent()
        content.title = "Inbox"
        content.badge = 4
        try await center.add(UNNotificationRequest(identifier: "mail", content: content, trigger: nil))
        await settled { shown.count == 1 }
        #expect(shown == ["mail"] && badges == [4] && _UserNotificationsHost.badgeCount == 4)
        let handler = Handler()
        handler.presentWith = [.badge]
        center.delegate = handler
        content.badge = 7
        try await center.add(UNNotificationRequest(identifier: "more", content: content, trigger: nil))
        await settled { handler.presented.count == 1 }
        #expect(handler.presented == ["more"] && shown == ["mail"] && badges == [4, 7])
        withoutHost()
    }

    @Test func withoutAHostNothingIsAuthorisedOrShown() async throws {
        withoutHost()
        let center = UNUserNotificationCenter.current()
        #expect(await center.notificationSettings().authorizationStatus == .notDetermined)
        let granted = try await center.requestAuthorization(options: [.alert, .sound])
        #expect(!granted)
        #expect(await center.notificationSettings().authorizationStatus == .denied)
        await #expect(throws: UNError.self) {
            try await center.add(UNNotificationRequest(identifier: "x", content: UNMutableNotificationContent(), trigger: nil))
        }
        withoutHost()
    }

    @MainActor
    @Test func theHostsPermissionDeliveryAndClickReachTheDelegate() async throws {
        withoutHost()
        nonisolated(unsafe) var permission = UNAuthorizationStatus.notDetermined
        nonisolated(unsafe) var prompts = 0
        nonisolated(unsafe) var shown: [(title: String, body: String, id: String, click: @MainActor () -> Void)] = []
        _UserNotificationsHost.permission = { permission }
        _UserNotificationsHost.requestPermission = { answer in prompts += 1; permission = .authorized; answer(.authorized) }
        _UserNotificationsHost.show = { title, body, id, click in shown.append((title, body, id, click)) }
        let center = UNUserNotificationCenter.current()
        let handler = Handler()
        center.delegate = handler
        // The interactor: status, then the request with [.alert, .sound], then the status again.
        #expect(await center.notificationSettings().authorizationStatus == .notDetermined)
        #expect(try await center.requestAuthorization(options: [.alert, .sound]) == true && prompts == 1)
        #expect(await center.notificationSettings().authorizationStatus == .authorized)
        #expect(try await center.requestAuthorization(options: [.alert]) == true && prompts == 1)   // already granted: no second prompt
        // A local request: the delegate's willPresent decides, the host shows it, a click comes back with the userInfo.
        let content = UNMutableNotificationContent()
        content.title = "Countries"; content.body = "Chad updated"
        content.userInfo = ["aps": ["country": "TD"]]
        try await center.add(UNNotificationRequest(identifier: "chad", content: content, trigger: nil))
        await settled { shown.count == 1 }
        #expect(handler.presented == ["chad"] && shown.count == 1 && shown[0].title == "Countries" && shown[0].body == "Chad updated" && shown[0].id == "chad")
        #expect(center.pendingRequests.isEmpty && center.deliveredNotifications.map(\.request.identifier) == ["chad"])
        shown[0].click()
        #expect(handler.opened.count == 1 && ((handler.opened[0]["aps"] as? [AnyHashable: Any])?["country"] as? String) == "TD")
        // A delegate that presents nothing: delivered, not shown.
        handler.presentWith = []
        try await center.add(UNNotificationRequest(identifier: "quiet", content: content, trigger: nil))
        await settled { handler.presented.count == 2 }
        #expect(handler.presented == ["chad", "quiet"] && shown.count == 1)
        // A timed request removed before it fires never shows.
        try await center.add(UNNotificationRequest(identifier: "later", content: content, trigger: UNTimeIntervalNotificationTrigger(timeInterval: 0.05, repeats: false)))
        #expect(center.pendingRequests.map(\.identifier) == ["later"])
        center.removePendingNotificationRequests(withIdentifiers: ["later"])
        try await Task.sleep(nanoseconds: 120_000_000)   // past its 50 ms trigger: it had its chance to fire
        #expect(handler.presented == ["chad", "quiet"] && shown.count == 1 && center.pendingRequests.isEmpty)
        withoutHost()
    }

    /// OldOS's alarms: a calendar trigger fires at the next matching time, and categories
    /// keep their actions.
    @Test func calendarTriggersAndActions() throws {
        let calendar = Calendar.current
        let now = Date()
        let alarm = UNCalendarNotificationTrigger(dateMatching: DateComponents(hour: 7, minute: 30), repeats: true)
        let next = try #require(alarm.nextTriggerDate())
        let parts = calendar.dateComponents([.hour, .minute, .second], from: next)
        #expect(next > now && next.timeIntervalSince(now) <= 86_400 && parts.hour == 7 && parts.minute == 30 && parts.second == 0)
        let monday = try #require(UNCalendarNotificationTrigger(dateMatching: DateComponents(hour: 9, weekday: 2), repeats: false).nextTriggerDate())
        #expect(calendar.component(.weekday, from: monday) == 2 && monday.timeIntervalSince(now) <= 7 * 86_400)
        #expect(UNCalendarNotificationTrigger(dateMatching: DateComponents(month: 2, day: 30), repeats: false).nextTriggerDate() == nil)

        let snooze = UNNotificationAction(identifier: "snooze", title: "Snooze", options: [])
        let category = UNNotificationCategory(identifier: "alarm", actions: [snooze], intentIdentifiers: [], options: [.customDismissAction])
        #expect(category.actions.map(\.identifier) == ["snooze"] && category.options == .customDismissAction)
    }

    /// A delegate written with only the async forms, as newer apps write it.
    final class AsyncHandler: UNUserNotificationCenterDelegate {
        var presented: [String] = []
        var opened: [String] = []
        func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification) async -> UNNotificationPresentationOptions {
            presented.append(notification.request.identifier)
            return [.banner]
        }
        func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse) async {
            opened.append(response.notification.request.identifier)
        }
    }

    @MainActor
    @Test func anAsyncDelegateIsAskedAndHearsTheClick() async throws {
        withoutHost()
        nonisolated(unsafe) var shown: [(id: String, click: @MainActor () -> Void)] = []
        _UserNotificationsHost.permission = { .authorized }
        _UserNotificationsHost.show = { _, _, id, click in shown.append((id, click)) }
        let center = UNUserNotificationCenter.current()
        let handler = AsyncHandler()
        center.delegate = handler
        let content = UNMutableNotificationContent()
        content.title = "Reminder"
        try await center.add(UNNotificationRequest(identifier: "async", content: content, trigger: nil))
        await settled { shown.count == 1 }
        #expect(handler.presented == ["async"] && shown.map(\.id) == ["async"])
        shown[0].click()
        await settled { handler.opened.count == 1 }
        #expect(handler.opened == ["async"])
        withoutHost()
    }

    @Test func notAllowedIsTheErrorsCode() async {
        withoutHost()
        let center = UNUserNotificationCenter.current()
        do {
            try await center.add(UNNotificationRequest(identifier: "x", content: UNMutableNotificationContent(), trigger: nil))
            Issue.record("added without permission")
        } catch UNError.notificationsNotAllowed {
        } catch {
            Issue.record("unexpected error \(error)")
        }
        let error = UNError(.attachmentCorrupt)
        #expect(UNError.errorDomain == UNErrorDomain && UNErrorDomain == "UNErrorDomain")
        #expect(error.errorCode == 105 && error.code == UNError.attachmentCorrupt)
        #expect(UNError.Code(rawValue: 1600) == .badgeInputInvalid && UNError.Code(rawValue: 2) == nil)
        withoutHost()
    }

    @Test func attachmentsTakeAFileOfATypeNotificationsShow() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("attachments-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let jpeg = Data([0xFF, 0xD8, 0xFF, 0xE0, 0, 0x10, 0x4A, 0x46, 0x49, 0x46, 0, 0x01, 0xFF, 0xD9])
        let cat = folder.appendingPathComponent("cat.JPG")
        try jpeg.write(to: cat)
        let clip = folder.appendingPathComponent("clip")
        try Data([0, 0, 0, 0x18, 0x66, 0x74, 0x79, 0x70]).write(to: clip)
        let photo = try UNNotificationAttachment(identifier: "photo", url: cat, options: nil)
        #expect(photo.identifier == "photo" && photo.type == "public.jpeg" && photo.url.lastPathComponent == "cat.JPG")
        // A file that isn't on disk, or a folder, is no attachment (#693).
        do {
            _ = try UNNotificationAttachment(identifier: "missing", url: folder.appendingPathComponent("missing.jpg"))
            Issue.record("a missing file was taken")
        } catch UNError.attachmentInvalidURL {}
        let album = folder.appendingPathComponent("album.jpg")
        try FileManager.default.createDirectory(at: album, withIntermediateDirectories: true)
        do {
            _ = try UNNotificationAttachment(identifier: "album", url: album)
            Issue.record("a folder was taken")
        } catch UNError.attachmentInvalidURL {}
        let hinted = try UNNotificationAttachment(identifier: "", url: clip,
                                                  options: [UNNotificationAttachmentOptionsTypeHintKey: "public.mpeg-4",
                                                            UNNotificationAttachmentOptionsThumbnailHiddenKey: true])
        #expect(hinted.type == "public.mpeg-4" && !hinted.identifier.isEmpty)
        do {
            _ = try UNNotificationAttachment(identifier: "web", url: URL(string: "https://example.com/cat.jpg")!, options: nil)
            Issue.record("a web URL was taken")
        } catch UNError.attachmentInvalidURL {}
        do {
            _ = try UNNotificationAttachment(identifier: "notes", url: URL(fileURLWithPath: "/tmp/notes.txt"))
            Issue.record("a text file was taken")
        } catch UNError.attachmentUnrecognizedType {}

        let content = UNMutableNotificationContent()
        content.attachments = [photo]
        content.launchImageName = "Launch"
        content.filterCriteria = "work"
        let copy = content.mutableCopy()
        #expect(copy.attachments.map(\.identifier) == ["photo"] && copy.launchImageName == "Launch" && copy.filterCriteria == "work")
        struct Intent: UNNotificationContentProviding {}
        #expect(throws: UNError.self) { try content.updating(from: Intent()) }
    }

    @Test func categoriesKeepTheirPreviewsTextAndComeBack() async {
        let reply = UNTextInputNotificationAction(identifier: "reply", title: "Reply", options: [],
                                                  icon: UNNotificationActionIcon(systemImageName: "arrowshape.turn.up.left"),
                                                  textInputButtonTitle: "Send", textInputPlaceholder: "Message")
        #expect(reply.icon?.name == "arrowshape.turn.up.left" && reply.textInputButtonTitle == "Send")
        let messages = UNNotificationCategory(identifier: "message", actions: [reply], intentIdentifiers: [],
                                              hiddenPreviewsBodyPlaceholder: "New message", categorySummaryFormat: "%u more messages",
                                              options: [.hiddenPreviewsShowTitle, .allowInCarPlay])
        let alerts = UNNotificationCategory(identifier: "alert", actions: [], intentIdentifiers: [], hiddenPreviewsBodyPlaceholder: "Alert")
        #expect(messages.hiddenPreviewsBodyPlaceholder == "New message" && messages.categorySummaryFormat == "%u more messages")
        #expect(messages.options.contains(.hiddenPreviewsShowTitle) && !messages.options.contains(.hiddenPreviewsShowSubtitle))
        #expect(alerts.categorySummaryFormat.isEmpty && alerts.options.isEmpty)
        let center = UNUserNotificationCenter.current()
        center.setNotificationCategories([messages, alerts])
        #expect(Set(await center.notificationCategories().map(\.identifier)) == ["message", "alert"])
        center.setNotificationCategories([])
        #expect(await center.notificationCategories().isEmpty)
        #expect(await center.notificationSettings().announcementSetting == .notSupported)
    }

    @Test func soundsTriggersAndLocalizedText() throws {
        _ = UNNotificationSound.defaultRingtone
        _ = UNNotificationSound.ringtoneSoundNamed(UNNotificationSoundName("bell.caf"))
        _ = UNNotificationSound.criticalSoundNamed(UNNotificationSoundName("siren.caf"))
        _ = UNNotificationSound.criticalSoundNamed(UNNotificationSoundName("siren.caf"), withAudioVolume: 0.5)
        _ = UNNotificationSound.defaultCriticalSound(withAudioVolume: 1)
        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: 60, repeats: false)
        let next = try #require(trigger.nextTriggerDate())
        #expect(next.timeIntervalSinceNow > 55 && next.timeIntervalSinceNow <= 60)
        let anyTrigger: UNNotificationTrigger = trigger
        #expect(!(anyTrigger is UNPushNotificationTrigger))
        #expect(NSString.localizedUserNotificationString(forKey: "%@ sent %d photos", arguments: ["Ana", 3]) == "Ana sent 3 photos")
        #expect(NSString.localizedUserNotificationString(forKey: "%2$@ and %1$@, 100%%", arguments: ["Bo", "Cy"]) == "Cy and Bo, 100%")
        #expect(NSString.localizedUserNotificationString(forKey: "Plain", arguments: nil) == "Plain")
    }
}
#endif
